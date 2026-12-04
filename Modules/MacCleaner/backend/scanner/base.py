"""Base class for scanners.

A scanner walks part of the filesystem and returns FileEntry objects. It
reports progress by mutating the shared ScanResult (read concurrently by the
API thread, which only ever reads simple attributes) and stops early when
cancel() is called.
"""

from __future__ import annotations

import threading
from abc import ABC, abstractmethod
from datetime import datetime, timezone
from pathlib import Path

from backend.models import FileEntry, ScanResult, ScanType

MAX_RESULTS = 3000


class ScanCancelled(Exception):
    pass


class BaseScanner(ABC):
    scan_type: ScanType
    #: Message shown while the scan is starting.
    start_message = "Starting…"

    def __init__(self, home: Path, threshold_mb: int | None = None) -> None:
        self.home = home
        self.threshold_mb = threshold_mb
        self._cancel = threading.Event()
        self._result: ScanResult | None = None

    def cancel(self) -> None:
        self._cancel.set()

    def cancelled(self) -> bool:
        return self._cancel.is_set()

    def check_cancelled(self) -> None:
        if self._cancel.is_set():
            raise ScanCancelled()

    def report(self, message: str) -> None:
        if self._result is not None:
            self._result.progress = message

    def tick(self, n: int = 1) -> None:
        if self._result is not None:
            self._result.items_examined += n

    def run(self, result: ScanResult) -> list[FileEntry]:
        """Run the scan, returning entries sorted largest first (capped)."""
        self._result = result
        result.started_at = datetime.now(timezone.utc)  # it may have been queued
        result.progress = self.start_message
        entries = self.scan()
        self.check_cancelled()
        entries.sort(key=lambda e: e.size, reverse=True)
        if len(entries) > MAX_RESULTS:
            result.truncated = True
            entries = entries[:MAX_RESULTS]
        return entries

    @abstractmethod
    def scan(self) -> list[FileEntry]: ...
