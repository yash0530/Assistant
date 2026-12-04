"""Find caches, logs and developer build data that can be regenerated.

Each cache *folder* is one result (e.g. ~/Library/Caches/com.spotify.client),
which keeps the list readable and makes removal atomic per app.
"""

from __future__ import annotations

import os
from dataclasses import dataclass
from typing import Optional

from backend.models import FileEntry, Safety, ScanType
from backend.scanner.base import BaseScanner
from backend.utils import age_days, tree_stats

MIN_SIZE = 1_000_000  # ignore anything under 1 MB

# Children of ~/Library/Caches that macOS or iCloud rely on while running.
PROTECTED_CACHE_NAMES = {
    "com.apple.bird",  # iCloud Drive
    "CloudKit",
    "com.apple.cloudkit",
    "com.apple.containermanagerd",
    "com.apple.akd",
    "FamilyCircle",
    "com.apple.HomeKit",
    "com.apple.homed",
    "com.apple.ap.adprivacyd",
    "com.apple.nsurlsessiond",
}


@dataclass(frozen=True)
class Location:
    relpath: str
    group: str
    kind: str
    safety: Safety
    note: Optional[str] = None
    children: bool = False  # list each child as its own item


LOCATIONS = [
    Location("Library/Caches", "App caches", "Cache", Safety.SAFE,
             "Apps rebuild this when needed", children=True),
    Location("Library/Logs", "Logs", "Logs", Safety.SAFE,
             "Diagnostic logs", children=True),
    # Developer tools
    Location("Library/Developer/Xcode/DerivedData", "Developer", "Xcode build data",
             Safety.SAFE, "Xcode rebuilds this on the next build"),
    Location("Library/Developer/Xcode/iOS DeviceSupport", "Developer", "Device symbols",
             Safety.SAFE, "Re-downloaded when you connect a device"),
    Location("Library/Developer/Xcode/watchOS DeviceSupport", "Developer", "Device symbols",
             Safety.SAFE, "Re-downloaded when you connect a device"),
    Location("Library/Developer/Xcode/Archives", "Developer", "Xcode archives",
             Safety.REVIEW, "Needed to symbolicate crash reports for shipped builds"),
    Location("Library/Developer/CoreSimulator/Caches", "Developer", "Simulator cache",
             Safety.SAFE),
    Location("Library/pnpm/store", "Developer", "pnpm store", Safety.SAFE,
             "Packages are re-downloaded on install"),
    Location(".npm/_cacache", "Developer", "npm cache", Safety.SAFE,
             "Packages are re-downloaded on install"),
    Location(".yarn/berry/cache", "Developer", "Yarn cache", Safety.SAFE),
    Location(".bun/install/cache", "Developer", "Bun cache", Safety.SAFE),
    Location(".gradle/caches", "Developer", "Gradle cache", Safety.SAFE),
    Location(".m2/repository", "Developer", "Maven repository", Safety.REVIEW,
             "Re-downloaded on the next build; offline builds will fail until then"),
    Location(".cargo/registry", "Developer", "Cargo registry", Safety.SAFE),
    Location(".cache/pip", "Developer", "pip cache", Safety.SAFE),
    Location(".cache/uv", "Developer", "uv cache", Safety.SAFE),
    Location(".cache/huggingface", "Developer", "Hugging Face models", Safety.REVIEW,
             "Downloaded models — large to fetch again"),
    Location(".cache/pre-commit", "Developer", "pre-commit cache", Safety.SAFE),
    Location(".cocoapods/repos", "Developer", "CocoaPods specs", Safety.SAFE),
]


class CachesScanner(BaseScanner):
    scan_type = ScanType.CACHES
    start_message = "Measuring cache folders…"

    def scan(self) -> list[FileEntry]:
        entries: list[FileEntry] = []
        for loc in LOCATIONS:
            self.check_cancelled()
            base = os.path.join(self.home, loc.relpath)
            if not os.path.isdir(base) or os.path.islink(base):
                continue
            self.report(f"~/{loc.relpath}")
            if loc.children:
                try:
                    names = sorted(os.listdir(base))
                except OSError:
                    continue
                for name in names:
                    if name.startswith(".") or name in PROTECTED_CACHE_NAMES:
                        continue
                    self.check_cancelled()
                    self._add(entries, os.path.join(base, name), name, loc)
            else:
                self._add(entries, base, os.path.basename(base), loc)
        return entries

    def _add(self, entries: list[FileEntry], path: str, name: str, loc: Location) -> None:
        if os.path.islink(path):
            return
        stats = tree_stats(path, should_stop=self.cancelled, on_file=self.tick)
        if stats.size < MIN_SIZE:
            return
        note = loc.note
        if name.startswith("com.apple.") and loc.children:
            note = "macOS cache — rebuilt automatically"
        entries.append(
            FileEntry(
                path=path,
                name=name,
                size=stats.size,
                is_dir=os.path.isdir(path),
                group=loc.group,
                kind=loc.kind,
                safety=loc.safety,
                note=note,
                age_days=age_days(stats.newest_mtime),
            )
        )
