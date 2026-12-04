"""Move items to the Trash and empty it.

Nothing is ever deleted outright except by "Empty Trash". Against the real
home folder we use macOS's own `trash` command (so Finder's "Put Back"
works), falling back to asking Finder. Against a substitute home
(MAC_CLEANER_HOME) items are renamed into <home>/.Trash, so tests and demos
can never touch the real Trash.
"""

from __future__ import annotations

import logging
import os
import re
import shutil
import subprocess
import time
from dataclasses import dataclass
from pathlib import Path
from typing import Optional

from backend.utils import tree_stats

logger = logging.getLogger(__name__)

TRASH_CLI = "/usr/bin/trash"


class TrashError(Exception):
    pass


@dataclass
class TrashInfo:
    accessible: bool
    size: Optional[int]
    items: Optional[int]


def _applescript_string(text: str) -> str:
    return '"' + text.replace("\\", "\\\\").replace('"', '\\"') + '"'


class TrashService:
    def __init__(self, home: Path, sandboxed: bool) -> None:
        self.home = home
        self.sandboxed = sandboxed
        self.trash_dir = home / ".Trash"
        self.bytes_moved_this_session = 0

    @property
    def put_back_available(self) -> bool:
        return not self.sandboxed

    def move(self, path: str) -> None:
        if self.sandboxed:
            self._rename_into_trash(path)
        elif os.path.exists(TRASH_CLI):
            proc = subprocess.run([TRASH_CLI, path], capture_output=True, text=True, timeout=120)
            if proc.returncode != 0 or os.path.lexists(path):
                raise TrashError(_clean_error(proc.stderr) or "macOS refused to move it")
        else:
            script = f"tell application \"Finder\" to delete (POSIX file {_applescript_string(path)})"
            proc = subprocess.run(["osascript", "-e", script], capture_output=True, text=True,
                                  timeout=120)
            if proc.returncode != 0:
                raise TrashError(_clean_error(proc.stderr) or "Finder refused to move it")

    def _rename_into_trash(self, path: str) -> None:
        self.trash_dir.mkdir(exist_ok=True)
        name = os.path.basename(path.rstrip("/"))
        target = self.trash_dir / name
        if target.exists():
            stem, ext = os.path.splitext(name)
            target = self.trash_dir / f"{stem} {time.strftime('%H.%M.%S')}-{time.time_ns() % 10**6}{ext}"
        try:
            os.rename(path, target)
        except OSError as exc:
            raise TrashError(exc.strerror or str(exc)) from exc

    def info(self) -> TrashInfo:
        try:
            names = os.listdir(self.trash_dir)
        except FileNotFoundError:
            return TrashInfo(accessible=True, size=0, items=0)
        except OSError:
            # Reading ~/.Trash needs Full Disk Access on recent macOS.
            return TrashInfo(accessible=False, size=None, items=None)
        names = [n for n in names if n != ".DS_Store"]
        size = sum(tree_stats(str(self.trash_dir / n)).size for n in names)
        return TrashInfo(accessible=True, size=size, items=len(names))

    def empty(self) -> None:
        info = self.info()
        if info.accessible:
            for name in os.listdir(self.trash_dir) if self.trash_dir.exists() else []:
                target = self.trash_dir / name
                try:
                    if target.is_dir() and not target.is_symlink():
                        shutil.rmtree(target)
                    else:
                        target.unlink()
                except OSError as exc:
                    logger.warning("Could not remove %s from Trash: %s", target, exc)
        elif self.sandboxed:
            raise TrashError("Trash folder is not readable")
        else:
            proc = subprocess.run(
                ["osascript", "-e", 'tell application "Finder" to empty trash'],
                capture_output=True, text=True, timeout=600,
            )
            if proc.returncode != 0:
                raise TrashError(
                    _clean_error(proc.stderr)
                    or "Finder couldn't empty the Trash. Allow Mac Cleaner to control "
                       "Finder in System Settings › Privacy & Security › Automation."
                )
        self.bytes_moved_this_session = 0


def _clean_error(stderr: str) -> str:
    """Pull the readable sentence out of macOS tool output, e.g.
    '2026-01-01 trash[1:2] # Error ... Code=4 "The file “x” doesn’t exist." ...'."""
    text = " ".join(stderr.strip().split())
    quoted = re.search(r'"([^"]{8,})"', text)
    return (quoted.group(1) if quoted else text)[:300]
