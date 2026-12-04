"""List what is sitting in ~/Downloads, grouped by how long it has been there.

Each top-level item is one result; folders are measured as a whole.
"""

from __future__ import annotations

import os

from backend.models import FileEntry, Safety, ScanType
from backend.scanner.base import BaseScanner
from backend.scanner.large_files import kind_for
from backend.utils import age_days, tree_stats

MIN_SIZE = 1_000_000

AGE_GROUPS = [  # (upper bound in days, label) — checked in order
    (30, "Added in the last month"),
    (90, "1–3 months old"),
    (180, "3–6 months old"),
    (365, "6–12 months old"),
]
OLDEST_GROUP = "Over a year old"

INSTALLER_KINDS = {"Disk image", "Installer"}


def age_group(days: float) -> str:
    for limit, label in AGE_GROUPS:
        if days < limit:
            return label
    return OLDEST_GROUP


class DownloadsScanner(BaseScanner):
    scan_type = ScanType.DOWNLOADS
    start_message = "Measuring Downloads…"

    def scan(self) -> list[FileEntry]:
        downloads = self.home / "Downloads"
        try:
            children = list(os.scandir(downloads))
        except OSError:
            return []

        entries: list[FileEntry] = []
        for child in children:
            self.check_cancelled()
            if child.name.startswith(".") or child.is_symlink():
                continue
            self.report(f"~/Downloads/{child.name}")
            self.tick()
            try:
                st = child.stat(follow_symlinks=False)
            except OSError:
                continue
            stats = tree_stats(child.path, should_stop=self.cancelled)
            if stats.size < MIN_SIZE:
                continue
            # When it arrived on this Mac: birth time, unless modified since.
            arrived = max(getattr(st, "st_birthtime", st.st_mtime), st.st_mtime)
            age = age_days(arrived)
            is_dir = child.is_dir(follow_symlinks=False)
            kind = "Folder" if is_dir and not child.name.endswith(".app") else kind_for(child.name)
            note = None
            if kind in INSTALLER_KINDS:
                note = "Installer — usually safe to remove once the app is installed"
            entries.append(
                FileEntry(
                    path=child.path,
                    name=child.name,
                    size=stats.size,
                    is_dir=is_dir,
                    group=age_group(age),
                    kind=kind,
                    safety=Safety.REVIEW,
                    note=note,
                    age_days=age,
                )
            )
        return entries
