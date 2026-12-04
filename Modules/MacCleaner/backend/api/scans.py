"""Start, poll and cancel scans."""

from __future__ import annotations

from fastapi import APIRouter, Depends, HTTPException, Query

from backend.models import ScanRequest, ScanResult
from backend.state import AppState, get_state

router = APIRouter(prefix="/api/scans", tags=["scans"])


def _summary(scan: ScanResult) -> dict:
    return scan.model_dump(mode="json", exclude={"results"})


@router.post("")
def start_scan(body: ScanRequest, state: AppState = Depends(get_state)) -> dict:
    scan = state.scans.start(body.scan_type, body.threshold_mb)
    return _summary(scan)


@router.get("")
def list_scans(state: AppState = Depends(get_state)) -> list[dict]:
    """The latest scan of each type (without their result lists)."""
    return [_summary(s) for s in state.scans.latest_by_type().values()]


@router.get("/{scan_id}")
def get_scan(
    scan_id: str,
    include_results: bool = Query(True, description="Set false while polling"),
    state: AppState = Depends(get_state),
) -> dict:
    scan = state.scans.get(scan_id)
    if not scan:
        raise HTTPException(404, "Scan not found — it may have expired. Run it again.")
    return scan.model_dump(mode="json") if include_results else _summary(scan)


@router.post("/{scan_id}/cancel")
def cancel_scan(scan_id: str, state: AppState = Depends(get_state)) -> dict:
    if not state.scans.get(scan_id):
        raise HTTPException(404, "Scan not found")
    return {"cancelled": state.scans.cancel(scan_id)}
