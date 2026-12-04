"""List installed apps with their size and when they were last opened."""

from __future__ import annotations

import subprocess
from datetime import datetime, timezone
from pathlib import Path
from typing import Optional

from backend import config
from backend.models import FileEntry, Safety, ScanType
from backend.scanner.app_leftovers import find_apps, read_app_info
from backend.scanner.base import BaseScanner
from backend.utils import age_days, needs_admin_to_move, tree_stats

USAGE_GROUPS = [
    (30, "Opened in the last month"),
    (180, "Not opened in 1–6 months"),
    (365, "Not opened in 6–12 months"),
]
STALE_GROUP = "Not opened in over a year"
NEVER_GROUP = "No record of being opened"


def last_used(app: Path) -> Optional[datetime]:
    """Spotlight's kMDItemLastUsedDate for an app, if it has one."""
    try:
        out = subprocess.run(
            ["mdls", "-name", "kMDItemLastUsedDate", "-raw", str(app)],
            capture_output=True, text=True, timeout=5,
        ).stdout.strip()
        return datetime.strptime(out, "%Y-%m-%d %H:%M:%S %z")
    except (OSError, ValueError, subprocess.SubprocessError):
        return None


def running_executables() -> list[str]:
    """Paths of every running process's executable."""
    try:
        out = subprocess.run(["ps", "-axo", "comm="], capture_output=True, text=True, timeout=5).stdout
    except (OSError, subprocess.SubprocessError):
        return []
    return [line.strip() for line in out.splitlines() if line.strip()]


def usage_group(days: Optional[float]) -> str:
    if days is None:
        return NEVER_GROUP
    for limit, label in USAGE_GROUPS:
        if days < limit:
            return label
    return STALE_GROUP


class ApplicationsScanner(BaseScanner):
    scan_type = ScanType.APPLICATIONS
    start_message = "Finding apps…"

    def __init__(self, home: Path, threshold_mb: int | None = None,
                 app_roots: list[Path] | None = None) -> None:
        super().__init__(home, threshold_mb)
        if app_roots is None:
            # Only folders people install into; Apple's own apps can't be removed.
            app_roots = [d for d in config.app_dirs() if not str(d).startswith("/System")]
        self.app_roots = app_roots

    def scan(self) -> list[FileEntry]:
        apps = find_apps(self.app_roots, max_depth=1)
        apps = [a for a in apps if a.parent.suffix != ".app" and ".app/" not in str(a.parent)]
        entries: list[FileEntry] = []
        now = datetime.now(timezone.utc)
        running = running_executables()
        for app in apps:
            self.check_cancelled()
            self.report(app.name)
            self.tick()
            bundle_id, _ = read_app_info(app)
            stats = tree_stats(str(app), should_stop=self.cancelled)
            used = last_used(app)
            days = (now - used).total_seconds() / 86400 if used else None

            if app.is_symlink() or stats.size == 0:
                continue  # e.g. Safari, which lives in the system volume
            safety, note = Safety.REVIEW, "Its settings stay in ~/Library — run App leftovers after"
            from_store = (app / "Contents" / "_MASReceipt").exists()
            admin = needs_admin_to_move(str(app))
            if any(exe.startswith(f"{app}/Contents/") for exe in running):
                safety, note = Safety.LOCKED, "Open right now — quit it, then scan again"
            elif admin:
                note = "Needs your admin password — you'll get a Terminal command to run"
            elif from_store:
                note = "From the App Store — you can reinstall it from your purchases"

            entries.append(
                FileEntry(
                    path=str(app),
                    name=app.stem,
                    size=stats.size,
                    is_dir=True,
                    group=usage_group(days),
                    kind=bundle_id or "",
                    safety=safety,
                    note=note,
                    needs_admin=admin,
                    age_days=days if days is not None else age_days(stats.newest_mtime),
                )
            )
        return entries
