from __future__ import annotations

from pathlib import Path

import pytest
from fastapi.testclient import TestClient

from backend.demo import build

CSRF = {"X-Mac-Cleaner": "1"}


@pytest.fixture()
def demo_home(tmp_path: Path) -> Path:
    """A fresh sample home folder (see backend/demo.py)."""
    return build(tmp_path / "home")


@pytest.fixture()
def client(demo_home: Path, monkeypatch: pytest.MonkeyPatch):
    monkeypatch.setenv("MAC_CLEANER_HOME", str(demo_home))
    monkeypatch.setenv("MAC_CLEANER_APP_DIRS", str(demo_home / "Applications"))
    from backend.main import app

    with TestClient(app, base_url="http://localhost") as c:
        yield c
