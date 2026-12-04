"""Filesystem helpers shared by scanners and services."""

from __future__ import annotations

import os
import stat
import subprocess
import time
from dataclasses import dataclass
from typing import Callable, Optional


def human_size(nbytes: int) -> str:
    """Format bytes using decimal units, matching Finder (1 GB = 10^9 bytes)."""
    if nbytes <= 0:
        return "0 B"
    for label, unit in (("TB", 10**12), ("GB", 10**9), ("MB", 10**6), ("KB", 10**3)):
        if nbytes >= unit:
            value = nbytes / unit
            return f"{value:.1f} {label}" if value < 100 else f"{value:.0f} {label}"
    return f"{nbytes} B"


def disk_usage_of(st: os.stat_result) -> int:
    """Bytes actually allocated on disk (sparse/evicted files count as ~0)."""
    blocks = getattr(st, "st_blocks", None)
    return blocks * 512 if blocks is not None else st.st_size


def age_days(timestamp: float) -> float:
    return max(0.0, (time.time() - timestamp) / 86400)


@dataclass
class TreeStats:
    size: int = 0
    files: int = 0
    newest_mtime: float = 0.0


def tree_stats(
    path: str,
    should_stop: Optional[Callable[[], bool]] = None,
    on_file: Optional[Callable[[], None]] = None,
) -> TreeStats:
    """Total allocated size, file count and newest mtime under `path`.

    Never follows symlinks, never crosses onto another volume, and counts
    hard-linked files once. Unreadable subtrees are skipped silently.
    """
    stats = TreeStats()
    try:
        root = os.lstat(path)
    except OSError:
        return stats
    stats.newest_mtime = root.st_mtime
    if not stat.S_ISDIR(root.st_mode):
        stats.size = disk_usage_of(root)
        stats.files = 1
        return stats

    seen_inodes: set[int] = set()
    stack = [path]
    while stack:
        if should_stop and should_stop():
            break
        current = stack.pop()
        try:
            with os.scandir(current) as it:
                for entry in it:
                    try:
                        st = entry.stat(follow_symlinks=False)
                    except OSError:
                        continue
                    if st.st_mtime > stats.newest_mtime:
                        stats.newest_mtime = st.st_mtime
                    if stat.S_ISDIR(st.st_mode):
                        if st.st_dev == root.st_dev:
                            stack.append(entry.path)
                        continue
                    if st.st_nlink > 1:
                        if st.st_ino in seen_inodes:
                            continue
                        seen_inodes.add(st.st_ino)
                    stats.size += disk_usage_of(st)
                    stats.files += 1
                    if on_file:
                        on_file()
        except OSError:
            continue
    return stats


def is_within(path: str, root: str) -> bool:
    """True if `path` is `root` or lies inside it (both should be real paths)."""
    root = root.rstrip("/") or "/"
    return path == root or path.startswith(root + "/") or root == "/"


def du_listing(
    path: str, on_child: Optional[Callable[[str], None]] = None
) -> tuple[list[tuple[str, int]], int]:
    """([(child path, bytes)], total bytes) for everything directly inside
    `path`, files included, measured with `du -s` (much faster than Python).

    `du` exits non-zero whenever anything is unreadable (common on macOS
    because of privacy protections), so its output is used regardless.
    """
    try:
        names = sorted(os.listdir(path))
    except OSError:
        return [], 0
    children: list[tuple[str, int]] = []
    paths = [os.path.join(path, n) for n in names]
    for start in range(0, len(paths), 400):  # stay well under ARG_MAX
        proc = subprocess.Popen(
            ["du", "-x", "-k", "-s", "--", *paths[start:start + 400]],
            stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True,
        )
        assert proc.stdout is not None
        try:
            for line in proc.stdout:
                size_kb, _, child = line.rstrip("\n").partition("\t")
                try:
                    size = int(size_kb) * 1024
                except ValueError:
                    continue
                if on_child:
                    on_child(child)
                children.append((child, size))
        finally:
            if proc.poll() is None:
                proc.kill()
            proc.wait()
    return children, sum(size for _, size in children)


def needs_admin_to_move(path: str) -> bool:
    """True if this user can't move `path`: renaming needs write access to the
    parent folder, and to a folder itself when it changes parent."""
    parent = os.path.dirname(path.rstrip("/")) or "/"
    if not os.access(parent, os.W_OK):
        return True
    return os.path.isdir(path) and not os.path.islink(path) and not os.access(path, os.W_OK)
