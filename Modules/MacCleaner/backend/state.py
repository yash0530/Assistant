"""Process-wide services, created once at startup."""

from __future__ import annotations

from dataclasses import dataclass
from pathlib import Path

from fastapi import Request

from backend import config
from backend.services.scan_manager import ScanManager
from backend.services.trash_service import TrashService


@dataclass
class AppState:
    home: Path
    scans: ScanManager
    trash: TrashService
    app_roots: list[Path]

    @classmethod
    def create(cls) -> AppState:
        home = config.home()
        return cls(
            home=home,
            scans=ScanManager(home),
            trash=TrashService(home, sandboxed=config.is_sandboxed_home()),
            app_roots=config.app_dirs(),
        )


def get_state(request: Request) -> AppState:
    return request.app.state.services
