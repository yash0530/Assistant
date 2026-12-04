"""Move scan results to the Trash, and reveal items in Finder.

Only paths that appear, as removable, in a scan this server produced can be
trashed — the API cannot be used to remove arbitrary files. Each path is
re-checked against a list of folders that must never be removed.
"""

from __future__ import annotations

import logging
import os
import shlex
import subprocess

from fastapi import APIRouter, Depends, HTTPException

from backend.models import (
    FileEntry,
    RevealRequest,
    ScanResult,
    ScanStatus,
    ScanType,
    TrashItemResult,
    TrashRequest,
    TrashResponse,
)
from backend.scanner.app_leftovers import LOCATIONS as LEFTOVER_LOCATIONS
from backend.scanner.applications import running_executables
from backend.services.trash_service import TrashError
from backend.state import AppState, get_state
from backend.utils import is_within, needs_admin_to_move

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/api/files", tags=["files"])

HOME_FOLDERS_NEVER_REMOVED = [
    "", "Desktop", "Documents", "Downloads", "Movies", "Music", "Pictures", "Public",
    "Applications", "Library", ".Trash", "Library/Caches", "Library/Logs",
    "Library/Developer", "Library/Developer/Xcode", "Library/Mobile Documents",
    "Library/CloudStorage", "Library/Keychains",
] + [f"Library/{folder}" for folder, _ in LEFTOVER_LOCATIONS]


def check_removable(path: str, scan: ScanResult, state: AppState,
                    entries: dict[str, FileEntry] | None = None) -> str | None:
    """Return why `path` must not be trashed, or None if it is fine."""
    if entries is None:
        entries = {e.path: e for e in scan.results}
    entry = entries.get(path)
    if entry is None:
        return "Not part of this scan"
    if not entry.removable:
        return entry.note or "This item can't be removed from Mac Cleaner"
    if not os.path.isabs(path) or os.path.normpath(path) != path:
        return "Invalid path"

    # Resolve the parent (not the item itself, which may legitimately be a link)
    # so a symlinked folder can't redirect us outside the allowed area.
    real = os.path.join(os.path.realpath(os.path.dirname(path)), os.path.basename(path))
    home = os.path.realpath(state.home)
    roots = [home]
    if scan.scan_type == ScanType.APPLICATIONS:
        roots += [os.path.realpath(r) for r in state.app_roots if not str(r).startswith("/System")]
    if not any(is_within(real, r) and real != r for r in roots):
        return "Outside the folders Mac Cleaner manages"
    never = {os.path.join(home, p).rstrip("/") for p in HOME_FOLDERS_NEVER_REMOVED}
    never |= {os.path.realpath(r) for r in state.app_roots}
    if real in never:
        return "This folder is protected"
    if not os.path.lexists(path):
        return "No longer exists — it may already be gone"
    if os.path.ismount(path):
        return "This is a mounted volume"
    if scan.scan_type == ScanType.APPLICATIONS and any(
        exe.startswith(f"{path}/Contents/") for exe in running_executables()
    ):
        return "Open right now — quit it first"
    return None


def admin_trash_command(paths: list[str], trash_dir) -> str:
    """One Terminal command that moves `paths` into the user's Trash as root.

    It moves rather than deletes, so it stays reversible until the Trash is
    emptied (Finder asks for the password again for root-owned items then).
    """
    quoted = " ".join(shlex.quote(p) for p in paths)
    return f"sudo mv {quoted} {shlex.quote(str(trash_dir))}/"


@router.post("/trash")
def move_to_trash(body: TrashRequest, state: AppState = Depends(get_state)) -> dict:
    scan = state.scans.get(body.scan_id)
    if not scan:
        raise HTTPException(404, "Scan not found — run it again before removing items.")
    if scan.status != ScanStatus.COMPLETED:
        raise HTTPException(409, "Wait for the scan to finish first.")

    entries = {e.path: e for e in scan.results}
    details: list[TrashItemResult] = []
    moved: set[str] = set()
    admin: list[str] = []  # passed every check, but only root can move them
    for path in dict.fromkeys(body.paths):  # de-duplicate, keep order
        problem = check_removable(path, scan, state, entries)
        if problem:
            details.append(TrashItemResult(path=path, success=False, error=problem))
            continue
        if entries[path].needs_admin or needs_admin_to_move(path):
            admin.append(path)
            continue
        try:
            state.trash.move(path)
        except (TrashError, OSError, subprocess.SubprocessError) as exc:
            if needs_admin_to_move(path) or "permission" in str(exc).lower():
                admin.append(path)
                continue
            logger.warning("Could not trash %s: %s", path, exc)
            details.append(TrashItemResult(path=path, success=False, error=str(exc)))
            continue
        moved.add(path)
        details.append(TrashItemResult(path=path, success=True, size=entries[path].size))
        logger.info("Moved to Trash: %s", path)

    for path in admin:
        details.append(TrashItemResult(
            path=path, success=False, size=entries[path].size, needs_admin=True,
            error="Needs your admin password — run the Terminal command",
        ))
    for d in details:
        if not d.success and not d.needs_admin:
            logger.warning("Not moved: %s (%s)", d.path, d.error)
    logger.info("Trash request: %d moved, %d need admin, %d not moved", len(moved), len(admin),
                len(details) - len(moved) - len(admin))
    state.scans.remove_entries(scan.scan_id, moved)
    bytes_moved = sum(d.size for d in details if d.success)
    state.trash.bytes_moved_this_session += bytes_moved
    return TrashResponse(
        moved=len(moved),
        failed=len(details) - len(moved) - len(admin),
        bytes_moved=bytes_moved,
        put_back_available=state.trash.put_back_available,
        details=details,
        needs_admin=len(admin),
        admin_bytes=sum(entries[p].size for p in admin),
        admin_command=admin_trash_command(admin, state.trash.trash_dir) if admin else None,
    ).model_dump(mode="json")


@router.post("/reveal")
def reveal_in_finder(body: RevealRequest, state: AppState = Depends(get_state)) -> dict:
    path = body.path
    if not os.path.isabs(path) or not os.path.lexists(path):
        raise HTTPException(404, "That item no longer exists.")
    subprocess.run(["open", "-R", path], check=False, timeout=10)
    return {"revealed": True}
