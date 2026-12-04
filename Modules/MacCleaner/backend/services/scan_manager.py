"""Runs scans on background threads and keeps their results in memory."""

from __future__ import annotations

import logging
import threading
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timezone
from pathlib import Path
from typing import Callable, Optional

from backend.models import ScanResult, ScanStatus, ScanType
from backend.scanner import SCANNERS, BaseScanner, ScanCancelled

logger = logging.getLogger(__name__)

MAX_KEPT = 30

ScannerFactory = Callable[[ScanType, Path, Optional[int]], BaseScanner]


def default_factory(scan_type: ScanType, home: Path, threshold_mb: Optional[int]) -> BaseScanner:
    return SCANNERS[scan_type](home, threshold_mb)


class ScanManager:
    def __init__(self, home: Path, factory: ScannerFactory = default_factory) -> None:
        self.home = home
        self.factory = factory
        self._executor = ThreadPoolExecutor(max_workers=3, thread_name_prefix="scan")
        self._lock = threading.Lock()
        self._scans: dict[str, ScanResult] = {}
        self._scanners: dict[str, BaseScanner] = {}

    def start(self, scan_type: ScanType, threshold_mb: Optional[int] = None) -> ScanResult:
        scanner = self.factory(scan_type, self.home, threshold_mb)
        result = ScanResult(scan_type=scan_type)
        with self._lock:
            # A new scan of the same type supersedes one still running.
            for sid, other in self._scans.items():
                if other.scan_type == scan_type and other.status == ScanStatus.RUNNING:
                    self._scanners[sid].cancel()
            self._scans[result.scan_id] = result
            self._scanners[result.scan_id] = scanner
            self._prune()
        self._executor.submit(self._run, scanner, result)
        return result

    def _run(self, scanner: BaseScanner, result: ScanResult) -> None:
        try:
            entries = scanner.run(result)
            result.results = entries
            result.status = ScanStatus.COMPLETED
            result.progress = "Done"
        except ScanCancelled:
            result.status = ScanStatus.CANCELLED
            result.progress = "Cancelled"
        except Exception as exc:  # report, don't crash the worker
            logger.exception("Scan %s failed", result.scan_type.value)
            result.status = ScanStatus.FAILED
            result.error = f"{type(exc).__name__}: {exc}"
        finally:
            result.completed_at = datetime.now(timezone.utc)
            logger.info(
                "Scan %s %s: %d items in %.1fs", result.scan_type.value,
                result.status.value, len(result.results), result.duration_seconds or 0,
            )

    def get(self, scan_id: str) -> Optional[ScanResult]:
        with self._lock:
            return self._scans.get(scan_id)

    def cancel(self, scan_id: str) -> bool:
        with self._lock:
            scanner = self._scanners.get(scan_id)
            result = self._scans.get(scan_id)
        if not scanner or not result or result.status != ScanStatus.RUNNING:
            return False
        scanner.cancel()
        return True

    def all(self) -> list[ScanResult]:
        with self._lock:
            return list(self._scans.values())

    def latest_by_type(self) -> dict[ScanType, ScanResult]:
        latest: dict[ScanType, ScanResult] = {}
        for scan in self.all():  # insertion order == start order
            latest[scan.scan_type] = scan
        return latest

    def remove_entries(self, scan_id: str, paths: set[str]) -> None:
        with self._lock:
            scan = self._scans.get(scan_id)
            if scan:
                scan.results = [e for e in scan.results if e.path not in paths]

    def shutdown(self) -> None:
        for scanner in list(self._scanners.values()):
            scanner.cancel()
        self._executor.shutdown(wait=False, cancel_futures=True)

    def _prune(self) -> None:
        finished = [s for s in self._scans.values() if s.status != ScanStatus.RUNNING]
        excess = len(self._scans) - MAX_KEPT
        for scan in finished[: max(0, excess)]:
            self._scans.pop(scan.scan_id, None)
            self._scanners.pop(scan.scan_id, None)
