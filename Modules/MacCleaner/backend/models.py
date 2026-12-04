"""API data models."""

from __future__ import annotations

import uuid
from datetime import datetime, timezone
from enum import Enum
from typing import Optional

from pydantic import BaseModel, Field, computed_field

from backend.utils import human_size


class ScanType(str, Enum):
    LARGE_FILES = "large_files"
    CACHES = "caches"
    APP_LEFTOVERS = "app_leftovers"
    DOWNLOADS = "downloads"
    APPLICATIONS = "applications"
    PROJECT_CLUTTER = "project_clutter"
    HOME_BREAKDOWN = "home_breakdown"


class ScanStatus(str, Enum):
    RUNNING = "running"
    COMPLETED = "completed"
    FAILED = "failed"
    CANCELLED = "cancelled"


class Safety(str, Enum):
    """How confident we are that removing an item is harmless."""

    SAFE = "safe"  # regenerated automatically (caches, build output)
    REVIEW = "review"  # probably unneeded, but only the user can tell
    LOCKED = "locked"  # shown for information; cannot be removed from here


class FileEntry(BaseModel):
    path: str
    name: str
    size: int = Field(ge=0, description="Bytes allocated on disk")
    is_dir: bool = False
    group: str = Field(description="Heading the item is listed under")
    kind: str = Field(default="", description="Short type label, e.g. 'Disk image'")
    safety: Safety = Safety.REVIEW
    note: Optional[str] = None
    age_days: Optional[float] = Field(
        default=None, description="Days since the item was last modified or used"
    )
    needs_admin: bool = Field(
        default=False, description="Owned by another user (e.g. root): removed via a sudo command"
    )

    @computed_field  # type: ignore[prop-decorator]
    @property
    def size_human(self) -> str:
        return human_size(self.size)

    @computed_field  # type: ignore[prop-decorator]
    @property
    def removable(self) -> bool:
        return self.safety != Safety.LOCKED


def _now() -> datetime:
    return datetime.now(timezone.utc)


class ScanResult(BaseModel):
    scan_id: str = Field(default_factory=lambda: uuid.uuid4().hex[:12])
    scan_type: ScanType
    status: ScanStatus = ScanStatus.RUNNING
    results: list[FileEntry] = Field(default_factory=list)
    started_at: datetime = Field(default_factory=_now)
    completed_at: Optional[datetime] = None
    error: Optional[str] = None
    progress: str = "Waiting for another scan to finish…"
    items_examined: int = 0
    truncated: bool = False

    @computed_field  # type: ignore[prop-decorator]
    @property
    def total_size(self) -> int:
        return sum(f.size for f in self.results)

    @computed_field  # type: ignore[prop-decorator]
    @property
    def total_size_human(self) -> str:
        return human_size(self.total_size)

    @computed_field  # type: ignore[prop-decorator]
    @property
    def file_count(self) -> int:
        return len(self.results)

    @computed_field  # type: ignore[prop-decorator]
    @property
    def duration_seconds(self) -> Optional[float]:
        end = self.completed_at or _now()
        return round((end - self.started_at).total_seconds(), 2)


class ScanRequest(BaseModel):
    scan_type: ScanType
    threshold_mb: Optional[int] = Field(
        default=None, ge=1, le=100_000, description="Minimum size (large files scan)"
    )


class TrashRequest(BaseModel):
    scan_id: str
    paths: list[str] = Field(min_length=1, max_length=10_000)


class TrashItemResult(BaseModel):
    path: str
    success: bool
    size: int = 0
    error: Optional[str] = None
    needs_admin: bool = False


class TrashResponse(BaseModel):
    moved: int
    failed: int
    bytes_moved: int
    put_back_available: bool
    details: list[TrashItemResult]
    #: Items Mac Cleaner can't move without an admin password, and the
    #: Terminal command that moves them to the Trash.
    needs_admin: int = 0
    admin_bytes: int = 0
    admin_command: Optional[str] = None

    @computed_field  # type: ignore[prop-decorator]
    @property
    def bytes_moved_human(self) -> str:
        return human_size(self.bytes_moved)

    @computed_field  # type: ignore[prop-decorator]
    @property
    def admin_bytes_human(self) -> str:
        return human_size(self.admin_bytes)


class RevealRequest(BaseModel):
    path: str
