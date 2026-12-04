"""Disk capacity and basic system details."""

from __future__ import annotations

import getpass
import os
import platform
import socket
import subprocess
from dataclasses import dataclass
from functools import lru_cache
from pathlib import Path
from typing import Optional


@dataclass
class DiskInfo:
    total: int
    #: What macOS reports as available (Finder, System Settings), which
    #: includes purgeable space it can reclaim on its own.
    free: int
    #: Free this instant (statvfs / df). Use this to measure space you freed.
    free_now: int

    @property
    def used(self) -> int:
        return self.total - self.free

    @property
    def purgeable(self) -> int:
        return max(0, self.free - self.free_now)

    @property
    def use_percent(self) -> float:
        return round(self.used / self.total * 100, 1) if self.total else 0.0


# Asks Foundation for the figure Finder shows. JavaScript for Automation is
# used so no Objective-C bridge package is needed.
_AVAILABLE_JXA = """
ObjC.import("Foundation");
function run(argv) {
  const key = "NSURLVolumeAvailableCapacityForImportantUsageKey";
  const values = $.NSURL.fileURLWithPath(argv[0]).resourceValuesForKeysError($([key]), null);
  return String(ObjC.unwrap(values.objectForKey(key)));
}
"""


def macos_available(path: Path) -> Optional[int]:
    """Available bytes as Finder reports them, or None if unavailable."""
    try:
        out = subprocess.run(
            ["osascript", "-l", "JavaScript", "-e", _AVAILABLE_JXA, str(path)],
            capture_output=True, text=True, timeout=5,
        ).stdout.strip()
        value = int(float(out))
        return value if value > 0 else None
    except (OSError, ValueError, subprocess.SubprocessError):
        return None


def disk_info(path: Path) -> DiskInfo:
    """Capacity of the volume holding `path` (the Data volume on APFS)."""
    st = os.statvfs(path)
    total = st.f_blocks * st.f_frsize
    free_now = st.f_bavail * st.f_frsize
    available = macos_available(path)
    free = min(total, max(free_now, available)) if available else free_now
    return DiskInfo(total=total, free=free, free_now=free_now)


@lru_cache(maxsize=1)
def system_info() -> dict:
    return {
        "hostname": socket.gethostname().removesuffix(".local"),
        "username": getpass.getuser(),
        "macos_version": platform.mac_ver()[0] or "unknown",
        "machine": platform.machine(),
    }
