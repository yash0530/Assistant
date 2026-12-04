"""Build a throwaway home folder full of realistic clutter.

Used by `./run.sh --demo` and the tests, so the app can be tried and tested
without touching real files. Files are APFS clones of shared blobs: they
report their full size (scanners measure allocated blocks) but cost almost
no disk space, so building many sample homes is cheap:

    python -m backend.demo /tmp/mac-cleaner-demo
"""

from __future__ import annotations

import os
import plistlib
import subprocess
import sys
import tempfile
import time
from pathlib import Path

MB = 1_000_000
DAY = 86400


BLOB_DIR = Path(tempfile.gettempdir()) / "mac-cleaner-demo-blobs"
CLONE_MIN = 64_000


def _write(path: Path, size: int) -> None:
    with open(path, "wb") as f:
        chunk = b"\x5a" * min(size, MB)
        remaining = size
        while remaining > 0:
            f.write(chunk[: min(len(chunk), remaining)])
            remaining -= len(chunk)


def _blob(size: int) -> Path:
    BLOB_DIR.mkdir(exist_ok=True)
    blob = BLOB_DIR / f"{size}.bin"
    if not blob.exists() or blob.stat().st_size != size:
        tmp = blob.with_name(f"{size}.{os.getpid()}.tmp")
        _write(tmp, size)
        os.replace(tmp, blob)
    return blob


def _file(path: Path, size: int, age_days: float = 0) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    cloned = False
    if size >= CLONE_MIN:
        # `cp -c` makes an APFS clone; it fails on other filesystems.
        cloned = subprocess.run(["cp", "-c", str(_blob(size)), str(path)],
                                capture_output=True).returncode == 0
    if not cloned:
        _write(path, size)
    stamp = time.time() - age_days * DAY
    os.utime(path, (stamp, stamp))


def _age_tree(root: Path, age_days: float) -> None:
    stamp = time.time() - age_days * DAY
    for dirpath, dirnames, filenames in os.walk(root, topdown=False):
        for name in filenames + dirnames:
            os.utime(os.path.join(dirpath, name), (stamp, stamp), follow_symlinks=False)
    os.utime(root, (stamp, stamp))


def _app(apps: Path, name: str, bundle_id: str, size: int) -> None:
    contents = apps / f"{name}.app" / "Contents"
    contents.mkdir(parents=True, exist_ok=True)
    with open(contents / "Info.plist", "wb") as f:
        plistlib.dump({"CFBundleIdentifier": bundle_id, "CFBundleName": name}, f, fmt=plistlib.FMT_BINARY)
    _file(contents / "MacOS" / name, size)


def build(home: Path) -> Path:
    home = home.resolve()
    lib = home / "Library"
    apps = home / "Applications"

    # Installed apps (the demo's whole app catalog)
    _app(apps, "Slack", "com.tinyspeck.slackmacgap", 24 * MB)
    _app(apps, "Spotify", "com.spotify.client", 18 * MB)
    _app(apps, "Figma", "com.figma.Desktop", 12 * MB)

    # Caches
    _file(lib / "Caches/com.spotify.client/Data/cache.bin", 38 * MB, 3)
    _file(lib / "Caches/com.tinyspeck.slackmacgap/Cache/data_1", 21 * MB, 1)
    _file(lib / "Caches/Homebrew/downloads/node--22.tar.gz", 31 * MB, 40)
    _file(lib / "Caches/pip/http/wheels.bin", 17 * MB, 12)
    _file(lib / "Caches/com.apple.Safari/WebKitCache/blob", 9 * MB, 2)
    _file(lib / "Caches/com.apple.bird/session.db", 6 * MB, 0)  # iCloud: never offered
    _file(lib / "Logs/DiagnosticReports/old.ips", 3 * MB, 90)
    _file(lib / "Developer/Xcode/DerivedData/MyApp-abc/Build/Intermediates.bin", 44 * MB, 20)
    _file(home / ".npm/_cacache/content-v2/sha512/aa.bin", 26 * MB, 30)
    for folder, age in (("Caches/com.spotify.client", 3), ("Caches/com.tinyspeck.slackmacgap", 1),
                        ("Caches/Homebrew", 40), ("Caches/pip", 12), ("Caches/com.apple.Safari", 2),
                        ("Logs/DiagnosticReports", 90), ("Developer/Xcode/DerivedData", 20)):
        _age_tree(lib / folder, age)
    _age_tree(home / ".npm/_cacache", 30)

    # Leftovers from apps that are gone
    _file(lib / "Application Support/Zoom/data/zoom.db", 14 * MB)
    _age_tree(lib / "Application Support/Zoom", 200)
    _file(lib / "Containers/com.evernote.Evernote/Data/notes.db", 22 * MB)
    _age_tree(lib / "Containers/com.evernote.Evernote", 400)
    _file(lib / "Preferences/com.evernote.Evernote.plist", 600_000, 400)
    _file(lib / "Saved Application State/com.zoom.us.savedState/window.data", 800_000, 200)
    _age_tree(lib / "Saved Application State/com.zoom.us.savedState", 200)
    # ...and data that belongs to installed apps (must not appear)
    _file(lib / "Application Support/Slack/storage.db", 19 * MB, 30)
    _file(lib / "Application Support/Spotify/PersistentCache/x.bin", 11 * MB, 30)

    # Projects
    for project, idle in (("website", 2), ("old-thesis", 300), ("api-server", 60)):
        root = home / "Projects" / project
        _file(root / "package.json", 2_000, idle)
        _file(root / "node_modules/react/index.js", 28 * MB if project != "api-server" else 9 * MB, idle)
        _file(root / "src/index.ts", 4_000, idle)
        if project == "old-thesis":
            _file(root / ".venv/pyvenv.cfg", 100, idle)
            _file(root / ".venv/lib/torch.dylib", 33 * MB, idle)
        _age_tree(root, idle)

    # Large files and downloads
    _file(home / "Movies/Screen Recording 2024-03-02.mov", 140 * MB, 500)
    _file(home / "Documents/Ubuntu-24.04-desktop.iso", 120 * MB, 220)
    _file(home / "Downloads/Docker.dmg", 64 * MB, 400)
    _file(home / "Downloads/Figma-Installer.dmg", 18 * MB, 95)
    _file(home / "Downloads/dataset.zip", 52 * MB, 45)
    _file(home / "Downloads/Tax return 2025.pdf", 2 * MB, 10)
    _file(home / "Downloads/photos-export/IMG_0001.heic", 7 * MB, 200)
    _age_tree(home / "Downloads/photos-export", 200)

    (home / ".Trash").mkdir(exist_ok=True)
    return home


if __name__ == "__main__":
    target = Path(sys.argv[1] if len(sys.argv) > 1 else "/tmp/mac-cleaner-demo")
    print(build(target))
