"""Mac Cleaner — FastAPI application.

Run with `./run.sh`, or `mac-cleaner` once installed. Serves the built
frontend from frontend/dist alongside the API on http://127.0.0.1:8000.
"""

from __future__ import annotations

import logging
import sys
import threading
import webbrowser
from contextlib import asynccontextmanager
from pathlib import Path

import uvicorn
from fastapi import FastAPI, Request
from fastapi.responses import FileResponse, JSONResponse
from fastapi.staticfiles import StaticFiles

from backend import config
from backend.api.files import router as files_router
from backend.api.scans import router as scans_router
from backend.api.system import router as system_router
from backend.security import LocalOnlyMiddleware
from backend.state import AppState

logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s %(levelname)s %(name)s: %(message)s",
    handlers=[logging.StreamHandler(sys.stdout)],
)
logger = logging.getLogger("mac_cleaner")

FRONTEND_DIST = Path(__file__).resolve().parent.parent / "frontend" / "dist"


@asynccontextmanager
async def lifespan(app: FastAPI):
    app.state.services = AppState.create()
    logger.info("Home folder: %s", app.state.services.home)
    if app.state.services.trash.sandboxed:
        logger.info("Sandboxed home: items go to %s/.Trash", app.state.services.home)
    yield
    app.state.services.scans.shutdown()


app = FastAPI(title="Mac Cleaner", version="1.0.0", lifespan=lifespan)
app.add_middleware(LocalOnlyMiddleware)
app.include_router(scans_router)
app.include_router(files_router)
app.include_router(system_router)


@app.get("/api/health", tags=["system"])
def health() -> dict:
    return {"ok": True}


if (FRONTEND_DIST / "index.html").exists():
    app.mount("/assets", StaticFiles(directory=FRONTEND_DIST / "assets"), name="assets")

    # The page must never be served from cache: a stale copy (or another app
    # that once ran on this port) would otherwise keep loading.
    NO_CACHE = {"Cache-Control": "no-cache"}

    @app.get("/{full_path:path}", include_in_schema=False)
    def spa(full_path: str, request: Request):
        candidate = (FRONTEND_DIST / full_path).resolve()
        if full_path and candidate.is_file() and FRONTEND_DIST in candidate.parents:
            return FileResponse(candidate, headers=NO_CACHE)
        # Only page navigations get the app; anything else (API calls, missing
        # assets) gets a real 404 rather than HTML that can't be parsed.
        is_page = "." not in full_path.rsplit("/", 1)[-1] and "text/html" in request.headers.get("accept", "")
        if full_path.startswith("api/") or not is_page:
            return JSONResponse({"detail": "Not found"}, status_code=404)
        return FileResponse(FRONTEND_DIST / "index.html", headers=NO_CACHE)
else:

    @app.get("/", include_in_schema=False)
    def no_frontend() -> JSONResponse:
        return JSONResponse(
            {"detail": "Frontend not built. Run ./run.sh, or `npm run build` in frontend/."},
            status_code=503,
        )


def main() -> None:
    url = f"http://{'localhost' if config.host() == '127.0.0.1' else config.host()}:{config.port()}"
    if "--no-browser" not in sys.argv:
        threading.Timer(1.2, lambda: webbrowser.open(url)).start()
    logger.info("Mac Cleaner running at %s — press Ctrl+C to stop", url)
    uvicorn.run(app, host=config.host(), port=config.port(), log_level="warning")


if __name__ == "__main__":
    main()
