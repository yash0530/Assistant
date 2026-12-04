"""Disk capacity, system details and the Trash."""

from __future__ import annotations

import os
import subprocess

from fastapi import APIRouter, Depends, HTTPException, Query

from backend.services.disk_service import disk_info, system_info
from backend.services.trash_service import TrashError
from backend.state import AppState, get_state
from backend.utils import du_listing, human_size, is_within

SPACE_MAX_CHILDREN = 300

router = APIRouter(prefix="/api", tags=["system"])


@router.get("/disk")
def get_disk(state: AppState = Depends(get_state)) -> dict:
    info = disk_info(state.home)
    return {
        "total": info.total,
        "used": info.used,
        "free": info.free,
        "use_percent": info.use_percent,
        "total_human": human_size(info.total),
        "used_human": human_size(info.used),
        "free_human": human_size(info.free),
        "purgeable": info.purgeable,
        "purgeable_human": human_size(info.purgeable),
    }


@router.get("/system")
def get_system(state: AppState = Depends(get_state)) -> dict:
    return {**system_info(), "home": str(state.home), "sandboxed": state.trash.sandboxed}


def _trash_payload(state: AppState) -> dict:
    info = state.trash.info()
    return {
        "accessible": info.accessible,
        "size": info.size,
        "size_human": human_size(info.size) if info.size is not None else None,
        "items": info.items,
        "moved_this_session": state.trash.bytes_moved_this_session,
        "moved_this_session_human": human_size(state.trash.bytes_moved_this_session),
        "put_back_available": state.trash.put_back_available,
    }


@router.get("/trash")
def get_trash(state: AppState = Depends(get_state)) -> dict:
    return _trash_payload(state)


@router.post("/trash/empty")
def empty_trash(state: AppState = Depends(get_state)) -> dict:
    before = disk_info(state.home).free_now
    try:
        state.trash.empty()
    except (TrashError, subprocess.SubprocessError) as exc:
        raise HTTPException(500, str(exc)) from exc
    freed = max(0, disk_info(state.home).free_now - before)
    return {**_trash_payload(state), "freed": freed, "freed_human": human_size(freed)}


@router.get("/space")
def get_space(
    path: str = Query(description="Folder inside your home folder"),
    state: AppState = Depends(get_state),
) -> dict:
    """Sizes of everything directly inside `path` (Space map drill-down)."""
    real = os.path.realpath(path)
    if not is_within(real, os.path.realpath(state.home)):
        raise HTTPException(403, "Space map only looks inside your home folder.")
    if not os.path.isdir(real):
        raise HTTPException(404, "That folder no longer exists.")
    children, total = du_listing(real)
    children.sort(key=lambda c: c[1], reverse=True)
    return {
        "path": real,
        "total": total,
        "total_human": human_size(total),
        "truncated": len(children) > SPACE_MAX_CHILDREN,
        "children": [
            {
                "path": child,
                "name": os.path.basename(child),
                "size": size,
                "size_human": human_size(size),
                "is_dir": os.path.isdir(child) and not os.path.islink(child),
            }
            for child, size in children[:SPACE_MAX_CHILDREN]
        ],
    }
