"""HTTP API, including every guard on the path to the Trash."""

from __future__ import annotations

import os
import shlex
import time
from pathlib import Path

import pytest

from backend.models import FileEntry, Safety
from tests.conftest import CSRF


def scan(client, scan_type: str, **body) -> dict:
    r = client.post("/api/scans", json={"scan_type": scan_type, **body}, headers=CSRF)
    assert r.status_code == 200, r.text
    scan_id = r.json()["scan_id"]
    for _ in range(300):
        summary = client.get(f"/api/scans/{scan_id}?include_results=false").json()
        if summary["status"] != "running":
            break
        time.sleep(0.05)
    assert "results" not in summary
    full = client.get(f"/api/scans/{scan_id}").json()
    assert full["status"] == "completed", full
    return full


def trash(client, scan_id: str, paths: list[str]) -> dict:
    r = client.post("/api/files/trash", json={"scan_id": scan_id, "paths": paths}, headers=CSRF)
    assert r.status_code == 200, r.text
    return r.json()


def entry(result: dict, suffix: str) -> dict:
    return next(e for e in result["results"] if e["path"].endswith(suffix))


# --- the happy path ---------------------------------------------------------

def test_scan_trash_and_empty_round_trip(client, demo_home: Path):
    result = scan(client, "caches")
    spotify = entry(result, "Caches/com.spotify.client")
    assert spotify["removable"] and spotify["size_human"].endswith("MB")

    res = trash(client, result["scan_id"], [spotify["path"]])
    assert res["moved"] == 1 and res["failed"] == 0
    assert res["bytes_moved"] == spotify["size"]
    assert res["put_back_available"] is False  # sandboxed home: never the real Trash
    assert not Path(spotify["path"]).exists()
    assert (demo_home / ".Trash" / "com.spotify.client").is_dir()

    # The scan no longer lists it; trying again is refused.
    again = client.get(f"/api/scans/{result['scan_id']}").json()
    assert all(e["path"] != spotify["path"] for e in again["results"])
    assert trash(client, result["scan_id"], [spotify["path"]])["details"][0]["error"] == "Not part of this scan"

    info = client.get("/api/trash").json()
    assert info["accessible"] and info["items"] == 1 and info["size"] >= spotify["size"]
    assert info["moved_this_session"] == spotify["size"]

    emptied = client.post("/api/trash/empty", headers=CSRF).json()
    assert emptied["items"] == 0
    assert list((demo_home / ".Trash").iterdir()) == []


def test_name_collisions_in_trash_keep_both(client, demo_home: Path):
    (demo_home / ".Trash" / "Docker.dmg").write_bytes(b"older")
    result = scan(client, "downloads")
    trash(client, result["scan_id"], [entry(result, "Docker.dmg")["path"]])
    names = {p.name for p in (demo_home / ".Trash").iterdir()}
    assert len(names) == 2 and "Docker.dmg" in names
    assert (demo_home / ".Trash" / "Docker.dmg").read_bytes() == b"older"


def test_every_scan_type_completes(client):
    for scan_type in ("large_files", "caches", "project_clutter", "app_leftovers",
                      "applications", "downloads", "home_breakdown"):
        assert scan(client, scan_type)["file_count"] > 0, scan_type
    latest = client.get("/api/scans").json()
    assert len(latest) == 7 and all("results" not in s for s in latest)


def test_large_files_threshold(client):
    assert scan(client, "large_files", threshold_mb=1000)["file_count"] == 0
    assert scan(client, "large_files", threshold_mb=20)["file_count"] >= 5


# --- what can never be trashed ----------------------------------------------

def test_paths_outside_the_scan_are_refused(client, demo_home: Path):
    result = scan(client, "downloads")
    for path in (str(demo_home / "Documents"), str(demo_home), "/", "/Applications",
                 str(demo_home / "Movies/Screen Recording 2024-03-02.mov")):
        res = trash(client, result["scan_id"], [path])
        assert res["moved"] == 0 and res["details"][0]["error"] == "Not part of this scan"
    assert (demo_home / "Documents").exists()


def test_locked_entries_are_refused(client, demo_home: Path):
    result = scan(client, "home_breakdown")
    movies = entry(result, "/Movies")
    res = trash(client, result["scan_id"], [movies["path"]])
    assert res["moved"] == 0 and "Overview only" in res["details"][0]["error"]
    assert (demo_home / "Movies").exists()


def _inject(client, scan_id: str, path: str) -> None:
    """Plant an entry in a stored scan, as if a scanner had a bug."""
    scan_obj = client.app.state.services.scans.get(scan_id)
    scan_obj.results.append(FileEntry(path=path, name=os.path.basename(path), size=1,
                                      group="x", safety=Safety.SAFE))


@pytest.mark.parametrize("relpath", ["", "Documents", "Library", "Library/Caches",
                                     "Library/Application Support", ".Trash", "Downloads"])
def test_protected_folders_are_refused_even_if_a_scanner_lists_them(client, demo_home: Path, relpath: str):
    (demo_home / relpath).mkdir(parents=True, exist_ok=True)
    path = str(demo_home / relpath).rstrip("/")
    result = scan(client, "caches")
    _inject(client, result["scan_id"], path)
    res = trash(client, result["scan_id"], [path])
    assert res["moved"] == 0, res
    assert Path(path).exists()


def test_paths_outside_home_are_refused_even_if_listed(client, tmp_path: Path):
    outside = tmp_path / "not-home" / "file.bin"
    outside.parent.mkdir()
    outside.write_bytes(b"x")
    result = scan(client, "caches")
    _inject(client, result["scan_id"], str(outside))
    res = trash(client, result["scan_id"], [str(outside)])
    assert res["details"][0]["error"] == "Outside the folders Mac Cleaner manages"
    assert outside.exists()


def test_symlinked_parent_cannot_redirect_outside_home(client, demo_home: Path, tmp_path: Path):
    victim = tmp_path / "victim"
    (victim / "precious").mkdir(parents=True)
    os.symlink(victim, demo_home / "Library/Caches/sneaky")
    path = str(demo_home / "Library/Caches/sneaky/precious")
    result = scan(client, "caches")
    _inject(client, result["scan_id"], path)
    res = trash(client, result["scan_id"], [path])
    assert res["moved"] == 0
    assert (victim / "precious").exists()


def test_relative_and_dotted_paths_are_refused(client, demo_home: Path):
    result = scan(client, "caches")
    sneaky = str(demo_home / "Library/Caches/pip/../../../Documents")
    _inject(client, result["scan_id"], sneaky)
    assert trash(client, result["scan_id"], [sneaky])["moved"] == 0


def test_already_deleted_items_report_clearly(client, demo_home: Path):
    result = scan(client, "downloads")
    dmg = entry(result, "Docker.dmg")["path"]
    os.remove(dmg)
    assert "No longer exists" in trash(client, result["scan_id"], [dmg])["details"][0]["error"]


def test_apps_opened_after_the_scan_are_refused(client, demo_home: Path, monkeypatch):
    result = scan(client, "applications")
    slack = entry(result, "Slack.app")["path"]
    monkeypatch.setattr("backend.api.files.running_executables",
                        lambda: [f"{slack}/Contents/MacOS/Slack"])
    assert "quit it first" in trash(client, result["scan_id"], [slack])["details"][0]["error"]
    assert Path(slack).exists()


def test_trash_needs_a_finished_scan(client):
    assert client.post("/api/files/trash", json={"scan_id": "nope", "paths": ["/x"]},
                       headers=CSRF).status_code == 404


# --- browser-origin protection ---------------------------------------------

def test_state_changing_requests_need_the_csrf_header(client):
    assert client.post("/api/scans", json={"scan_type": "caches"}).status_code == 403
    assert client.post("/api/trash/empty").status_code == 403


def test_cross_origin_requests_are_refused(client):
    headers = {**CSRF, "Origin": "https://evil.example"}
    assert client.post("/api/trash/empty", headers=headers).status_code == 403
    ok = {**CSRF, "Origin": "http://localhost:5173"}
    assert client.post("/api/scans", json={"scan_type": "downloads"}, headers=ok).status_code == 200


def test_dns_rebinding_is_refused(client):
    assert client.get("/api/disk", headers={"Host": "testserver"}).status_code == 403
    assert client.get("/api/disk", headers={"Host": "evil.example:8000"}).status_code == 403
    assert client.get("/api/disk", headers={"Host": "127.0.0.1:8000"}).status_code == 200
    assert client.get("/api/disk", headers={"Host": "localhost"}).status_code == 200


# --- misc endpoints ---------------------------------------------------------

def test_system_endpoints(client, demo_home: Path):
    disk = client.get("/api/disk").json()
    assert disk["total"] > disk["free"] > 0 and disk["free_human"].endswith("B")
    system = client.get("/api/system").json()
    assert system["sandboxed"] is True and system["home"] == str(demo_home)
    assert client.get("/api/health").json() == {"ok": True}


def test_unknown_scan_and_cancel(client):
    assert client.get("/api/scans/doesnotexist").status_code == 404
    assert client.post("/api/scans/doesnotexist/cancel", headers=CSRF).status_code == 404
    done = scan(client, "downloads")
    assert client.post(f"/api/scans/{done['scan_id']}/cancel", headers=CSRF).json() == {"cancelled": False}


def test_invalid_requests_are_rejected(client):
    assert client.post("/api/scans", json={"scan_type": "rm_rf"}, headers=CSRF).status_code == 422
    assert client.post("/api/scans", json={"scan_type": "large_files", "threshold_mb": 0},
                       headers=CSRF).status_code == 422
    assert client.post("/api/files/trash", json={"scan_id": "x", "paths": []}, headers=CSRF).status_code == 422


def test_space_map_drill_down(client, demo_home: Path):
    listing = client.get("/api/space", params={"path": str(demo_home / "Library")}).json()
    names = [c["name"] for c in listing["children"]]
    assert names[0] == "Caches" and "Application Support" in names
    assert listing["total"] == sum(c["size"] for c in listing["children"])
    downloads = client.get("/api/space", params={"path": str(demo_home / "Downloads")}).json()
    docker = next(c for c in downloads["children"] if c["name"] == "Docker.dmg")
    assert docker["is_dir"] is False and docker["size"] >= 64_000_000  # files are listed too


def test_space_map_stays_inside_home(client, demo_home: Path):
    assert client.get("/api/space", params={"path": "/"}).status_code == 403
    assert client.get("/api/space", params={"path": str(demo_home / "..")}).status_code == 403
    assert client.get("/api/space", params={"path": str(demo_home / "nope")}).status_code == 404


def test_reveal_requires_an_existing_path(client):
    assert client.post("/api/files/reveal", json={"path": "/no/such/thing"}, headers=CSRF).status_code == 404


def test_unknown_api_routes_are_json_404s(client):
    r = client.get("/api/nope")
    assert r.status_code == 404


def test_headless_root_returns_503_when_frontend_not_built(client):
    from backend.main import FRONTEND_DIST

    if (FRONTEND_DIST / "index.html").exists():
        html = {"Accept": "text/html,application/xhtml+xml"}
        page = client.get("/", headers=html)
        assert page.status_code == 200 and page.text.lower().startswith("<!doctype html>")
    else:
        r = client.get("/")
        assert r.status_code == 503
        assert "detail" in r.json()


def test_free_space_matches_finder_and_falls_back_to_statvfs(monkeypatch, tmp_path: Path):
    from backend.services import disk_service

    monkeypatch.setattr(disk_service, "macos_available", lambda p: None)
    plain = disk_service.disk_info(tmp_path)
    assert plain.free == plain.free_now and plain.purgeable == 0

    monkeypatch.setattr(disk_service, "macos_available", lambda p: plain.free_now + 20_000_000_000)
    finder = disk_service.disk_info(tmp_path)
    assert finder.free == plain.free_now + 20_000_000_000
    assert finder.purgeable == 20_000_000_000
    assert finder.used == finder.total - finder.free


def test_macos_available_reads_a_real_number(tmp_path: Path):
    from backend.services.disk_service import macos_available

    value = macos_available(tmp_path)
    assert value is None or value > 0


def test_admin_owned_items_come_back_as_a_sudo_command(client, demo_home: Path):
    apps = demo_home / "Applications"
    figma = apps / "Figma.app"
    # Slack and Spotify become "root-owned": this user can't move them.
    for name in ("Slack.app", "Spotify.app"):
        os.chmod(apps / name, 0o555)
    try:
        result = scan(client, "applications")
        slack, spotify = entry(result, "Slack.app"), entry(result, "Spotify.app")
        assert slack["needs_admin"] and slack["removable"]
        assert not entry(result, "Figma.app")["needs_admin"]
        res = trash(client, result["scan_id"], [slack["path"], str(figma), spotify["path"]])
    finally:
        for name in ("Slack.app", "Spotify.app"):
            if (apps / name).exists():
                os.chmod(apps / name, 0o755)

    assert res["moved"] == 1 and res["failed"] == 0 and res["needs_admin"] == 2
    assert not figma.exists()  # the one it could move, it moved
    assert (apps / "Slack.app").exists() and (apps / "Spotify.app").exists()
    assert res["admin_bytes"] == slack["size"] + spotify["size"]
    cmd = res["admin_command"]
    assert cmd.startswith("sudo mv ") and cmd.endswith(f"{demo_home / '.Trash'}/")
    assert shlex.split(cmd)[2:4] == [slack["path"], spotify["path"]]
    admin_rows = [d for d in res["details"] if d["needs_admin"]]
    assert {d["path"] for d in admin_rows} == {slack["path"], spotify["path"]}


def test_admin_command_quotes_awkward_paths():
    from backend.api.files import admin_trash_command

    cmd = admin_trash_command(["/Applications/Final Cut Pro.app", "/Applications/It's $HOME.app"],
                              Path("/Users/me/.Trash"))
    assert shlex.split(cmd) == ["sudo", "mv", "/Applications/Final Cut Pro.app",
                                "/Applications/It's $HOME.app", "/Users/me/.Trash/"]
    assert "'/Applications/It'\"'\"'s $HOME.app'" in cmd  # $HOME stays literal


def test_protected_paths_never_end_up_in_an_admin_command(client, demo_home: Path):
    result = scan(client, "applications")
    _inject(client, result["scan_id"], str(demo_home / "Applications"))
    entry_obj = client.app.state.services.scans.get(result["scan_id"]).results[-1]
    entry_obj.needs_admin = True
    res = trash(client, result["scan_id"], [str(demo_home / "Applications")])
    assert res["admin_command"] is None and res["moved"] == 0
