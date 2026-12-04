"""Each scanner against the sample home built by backend/demo.py."""

from __future__ import annotations

import os
import plistlib
import time
from pathlib import Path

import pytest

from backend.demo import MB, _app, _file
from backend.models import Safety, ScanResult, ScanType
from backend.scanner import SCANNERS, ScanCancelled
from backend.scanner.app_leftovers import AppCatalog, AppLeftoversScanner, build_catalog, entry_key
from backend.scanner.applications import ApplicationsScanner


def run(scan_type: ScanType, home: Path, **kwargs):
    if scan_type in (ScanType.APP_LEFTOVERS, ScanType.APPLICATIONS):
        kwargs.setdefault("app_roots", [home / "Applications"])
    scanner = SCANNERS[scan_type](home, **kwargs)
    entries = scanner.run(ScanResult(scan_type=scan_type))
    return {os.path.relpath(e.path, home): e for e in entries}


# --- caches ---------------------------------------------------------------

def test_caches_lists_each_cache_folder(demo_home: Path):
    found = run(ScanType.CACHES, demo_home)
    assert {
        "Library/Caches/com.spotify.client",
        "Library/Caches/com.tinyspeck.slackmacgap",
        "Library/Caches/Homebrew",
        "Library/Caches/pip",
        "Library/Caches/com.apple.Safari",
        "Library/Logs/DiagnosticReports",
        "Library/Developer/Xcode/DerivedData",
        ".npm/_cacache",
    } == set(found)
    assert all(e.safety == Safety.SAFE for e in found.values())
    assert found["Library/Caches/com.spotify.client"].size >= 38 * MB


def test_caches_never_offers_icloud(demo_home: Path):
    assert "Library/Caches/com.apple.bird" not in run(ScanType.CACHES, demo_home)


def test_caches_skips_symlinks(demo_home: Path, tmp_path: Path):
    target = tmp_path / "elsewhere"
    _file(target / "big.bin", 5 * MB)
    os.symlink(target, demo_home / "Library/Caches/linked")
    assert "Library/Caches/linked" not in run(ScanType.CACHES, demo_home)


# --- app leftovers ----------------------------------------------------------

def test_leftovers_finds_data_from_removed_apps_only(demo_home: Path):
    found = run(ScanType.APP_LEFTOVERS, demo_home)
    assert set(found) == {
        "Library/Application Support/Zoom",
        "Library/Containers/com.evernote.Evernote",
        "Library/Preferences/com.evernote.Evernote.plist",
        "Library/Saved Application State/com.zoom.us.savedState",
    }
    assert all(e.safety == Safety.REVIEW for e in found.values())


def test_leftovers_ignores_recently_modified_data(demo_home: Path):
    _file(demo_home / "Library/Application Support/SomeCliTool/state.db", 2 * MB)  # mtime: now
    assert "Library/Application Support/SomeCliTool" not in run(ScanType.APP_LEFTOVERS, demo_home)


def test_leftovers_ignores_apple_and_system_folders(demo_home: Path):
    for name in ("com.apple.mail", "CloudDocs", "MobileSync", "askpermissiond"):
        path = demo_home / "Library/Application Support" / name
        _file(path / "data", 2 * MB, age_days=400)
        os.utime(path, (time.time() - 400 * 86400,) * 2)
    found = run(ScanType.APP_LEFTOVERS, demo_home)
    assert not any(k.startswith("Library/Application Support/") and "Zoom" not in k for k in found)


def test_catalog_reads_binary_plists(tmp_path: Path):
    _app(tmp_path, "Visual Studio Code", "com.microsoft.VSCode", 1000)
    catalog = build_catalog([tmp_path])
    assert "com.microsoft.vscode" in catalog.bundle_ids
    assert "visualstudiocode" in catalog.names


@pytest.mark.parametrize(
    "key, owned",
    [
        ("com.tinyspeck.slackmacgap", True),        # exact bundle id
        ("com.tinyspeck.slackmacgap.helper", True),  # helper of an installed app
        ("com.tinyspeck", True),                     # vendor prefix of an installed app
        ("com.google.keystone", True),               # same vendor as Chrome
        ("google", True),                            # vendor token
        ("slack", True),                             # app name
        ("chrome crashpad", True),                   # contains an app name
        ("com.apple.anything", True),                # Apple
        ("askpermissiond", True),                    # macOS daemon naming
        ("ab", True),                                # too short to judge
        ("com.evernote.evernote", False),
        ("zoom", False),
        ("com.github.someone.tool", False),          # shared vendor prefix doesn't count
    ],
)
def test_catalog_ownership(key: str, owned: bool):
    catalog = AppCatalog()
    catalog.add("com.tinyspeck.slackmacgap", ["Slack"])
    catalog.add("com.google.Chrome", ["Google Chrome", "Chrome"])
    catalog.add("com.github.GitHubClient", ["GitHub Desktop"])
    assert catalog.owns(key) is owned


def test_entry_key_normalises_names():
    assert entry_key("com.foo.Bar.plist", "Preferences") == "com.foo.bar"
    assert entry_key("com.foo.Bar.savedState", "Saved Application State") == "com.foo.bar"
    assert entry_key("UBF8T346G9.com.microsoft.teams", "Group Containers") == "com.microsoft.teams"
    assert entry_key("group.com.foo.shared", "Group Containers") == "com.foo.shared"


def test_leftovers_respects_apps_in_nested_folders(demo_home: Path):
    _app(demo_home / "Applications/Zoom Folder", "zoom.us", "us.zoom.xos", 1000)
    found = run(ScanType.APP_LEFTOVERS, demo_home)
    assert "Library/Application Support/Zoom" not in found


# --- project clutter --------------------------------------------------------

def test_project_clutter_finds_rebuildable_folders(demo_home: Path):
    found = run(ScanType.PROJECT_CLUTTER, demo_home)
    assert set(found) == {
        "Projects/website/node_modules",
        "Projects/old-thesis/node_modules",
        "Projects/old-thesis/.venv",
        "Projects/api-server/node_modules",
    }
    assert found["Projects/old-thesis/.venv"].safety == Safety.SAFE  # idle 300 days
    assert found["Projects/website/node_modules"].safety == Safety.REVIEW  # touched 2 days ago
    assert found["Projects/old-thesis/.venv"].group == "Projects idle for 6+ months"


def test_project_clutter_requires_marker_files(demo_home: Path):
    _file(demo_home / "Projects/notes/target/report.pdf", 10 * MB)  # no Cargo.toml: not Rust
    _file(demo_home / "Projects/notes/venv/data.bin", 10 * MB)  # no pyvenv.cfg
    found = run(ScanType.PROJECT_CLUTTER, demo_home)
    assert "Projects/notes/target" not in found
    assert "Projects/notes/venv" not in found


# --- large files ------------------------------------------------------------

def test_large_files_default_threshold(demo_home: Path):
    found = run(ScanType.LARGE_FILES, demo_home)
    assert set(found) == {"Movies/Screen Recording 2024-03-02.mov", "Documents/Ubuntu-24.04-desktop.iso"}
    assert found["Documents/Ubuntu-24.04-desktop.iso"].kind == "Disk image"


def test_large_files_lower_threshold_skips_project_and_library_internals(demo_home: Path):
    found = run(ScanType.LARGE_FILES, demo_home, threshold_mb=20)
    assert "Downloads/Docker.dmg" in found
    assert not any("node_modules" in k or ".venv" in k or k.startswith("Library") for k in found)


def test_large_files_treats_bundles_as_one_item(demo_home: Path):
    _file(demo_home / "Pictures/Photos Library.photoslibrary/originals/a.heic", 120 * MB)
    _file(demo_home / "VMs/Windows.utm/Data/disk.img", 150 * MB)
    found = run(ScanType.LARGE_FILES, demo_home)
    photos = found["Pictures/Photos Library.photoslibrary"]
    assert photos.safety == Safety.LOCKED and photos.is_dir
    assert found["VMs/Windows.utm"].safety == Safety.REVIEW
    assert not any("originals" in k or "disk.img" in k for k in found)


def test_large_files_lists_models_per_model(demo_home: Path):
    _file(demo_home / ".lmstudio/models/acme/tiny-7b/layer-1.bin", 60 * MB)
    _file(demo_home / ".lmstudio/models/acme/tiny-7b/layer-2.bin", 60 * MB)
    found = run(ScanType.LARGE_FILES, demo_home)
    assert found[".lmstudio/models/acme/tiny-7b"].group == "AI models"
    assert not any(k.endswith(".bin") for k in found)


# --- downloads --------------------------------------------------------------

def test_downloads_groups_by_age(demo_home: Path):
    found = run(ScanType.DOWNLOADS, demo_home)
    assert found["Downloads/Docker.dmg"].group == "Over a year old"
    assert found["Downloads/Docker.dmg"].note.startswith("Installer")
    assert found["Downloads/dataset.zip"].group == "1–3 months old"
    assert found["Downloads/photos-export"].is_dir
    assert found["Downloads/Tax return 2025.pdf"].group == "Added in the last month"


# --- applications -----------------------------------------------------------

def test_applications_lists_apps(demo_home: Path):
    found = run(ScanType.APPLICATIONS, demo_home)
    assert set(found) == {"Applications/Slack.app", "Applications/Spotify.app", "Applications/Figma.app"}
    assert found["Applications/Slack.app"].kind == "com.tinyspeck.slackmacgap"


def test_applications_flags_apps_that_need_an_admin_password(demo_home: Path):
    apps = demo_home / "Applications"
    os.chmod(apps, 0o555)
    try:
        found = run(ScanType.APPLICATIONS, demo_home)
    finally:
        os.chmod(apps, 0o755)
    # Still selectable: removing them produces a sudo command instead.
    assert all(e.needs_admin and e.removable for e in found.values())
    assert all("admin password" in e.note for e in found.values())


def test_applications_locks_running_apps(demo_home: Path, monkeypatch: pytest.MonkeyPatch):
    slack = demo_home / "Applications/Slack.app"
    monkeypatch.setattr("backend.scanner.applications.running_executables",
                        lambda: [f"{slack}/Contents/MacOS/Slack", "/usr/sbin/cfprefsd"])
    found = run(ScanType.APPLICATIONS, demo_home)
    assert found["Applications/Slack.app"].safety == Safety.LOCKED
    assert "quit it" in found["Applications/Slack.app"].note
    assert found["Applications/Spotify.app"].safety == Safety.REVIEW


def test_applications_ignores_apps_nested_in_bundles(demo_home: Path):
    _app(demo_home / "Applications/Slack.app/Contents/Library/LoginItems", "Helper", "com.x.helper", 10)
    assert "Applications/Slack.app/Contents/Library/LoginItems/Helper.app" not in run(
        ScanType.APPLICATIONS, demo_home
    )


# --- home breakdown ---------------------------------------------------------

def test_home_breakdown_is_read_only(demo_home: Path):
    found = run(ScanType.HOME_BREAKDOWN, demo_home)
    assert {"Movies", "Library", "Library/Caches"} <= set(found)
    assert all(e.safety == Safety.LOCKED for e in found.values())


# --- cancellation -----------------------------------------------------------

@pytest.mark.parametrize("scan_type", list(ScanType))
def test_every_scanner_can_be_cancelled(scan_type: ScanType, demo_home: Path):
    kwargs = {"app_roots": [demo_home / "Applications"]} if scan_type in (
        ScanType.APP_LEFTOVERS, ScanType.APPLICATIONS) else {}
    scanner = SCANNERS[scan_type](demo_home, **kwargs)
    scanner.cancel()
    with pytest.raises(ScanCancelled):
        scanner.run(ScanResult(scan_type=scan_type))


def test_scanners_handle_a_missing_home(tmp_path: Path):
    for scan_type, cls in SCANNERS.items():
        kwargs = {"app_roots": []} if cls in (AppLeftoversScanner, ApplicationsScanner) else {}
        assert cls(tmp_path / "nope", **kwargs).run(ScanResult(scan_type=scan_type)) == []


def test_info_plist_fixture_is_binary(demo_home: Path):
    with open(demo_home / "Applications/Slack.app/Contents/Info.plist", "rb") as f:
        assert f.read(6) == b"bplist"
        f.seek(0)
        assert plistlib.load(f)["CFBundleIdentifier"] == "com.tinyspeck.slackmacgap"
