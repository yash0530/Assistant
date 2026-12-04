"""Break down where space goes in the home folder (read-only overview)."""

from __future__ import annotations

import os

from backend.models import FileEntry, Safety, ScanType
from backend.scanner.base import BaseScanner, ScanCancelled
from backend.utils import du_listing

MIN_SIZE = 10_000_000


def du_children(path: str, scanner: BaseScanner) -> list[tuple[str, int]]:
    def on_child(child: str) -> None:
        if scanner.cancelled():
            raise ScanCancelled()
        scanner.tick()
        scanner.report(child.replace(str(scanner.home), "~", 1))

    return du_listing(path, on_child=on_child)[0]


class HomeBreakdownScanner(BaseScanner):
    scan_type = ScanType.HOME_BREAKDOWN
    start_message = "Measuring your home folder…"

    def scan(self) -> list[FileEntry]:
        home = str(self.home)
        entries: list[FileEntry] = []
        for path, size in du_children(home, self):
            if size >= MIN_SIZE:
                entries.append(self._entry(path, size, "Home folder"))
        library = os.path.join(home, "Library")
        if os.path.isdir(library):
            for path, size in du_children(library, self):
                if size >= MIN_SIZE:
                    entries.append(self._entry(path, size, "Inside Library"))
        return entries

    @staticmethod
    def _entry(path: str, size: int, group: str) -> FileEntry:
        return FileEntry(
            path=path,
            name=os.path.basename(path),
            size=size,
            is_dir=os.path.isdir(path),
            group=group,
            kind="Folder" if os.path.isdir(path) else "File",
            safety=Safety.LOCKED,
            note="Overview only — open it in Finder to decide what to keep",
        )
