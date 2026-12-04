"""Request guard for a server that can move files to the Trash.

The server only listens on 127.0.0.1, but any web page open in your browser
can still send requests to localhost. This middleware closes that hole:

* Host must be a loopback name — defeats DNS-rebinding attacks.
* Requests that change anything (non-GET) must carry the X-Mac-Cleaner
  header. Browsers won't send a custom header cross-origin without a CORS
  preflight, which this server never approves.
* If an Origin header is present on such a request, it must be loopback too.
"""

from __future__ import annotations

import logging
from urllib.parse import urlsplit

from starlette.middleware.base import BaseHTTPMiddleware
from starlette.requests import Request
from starlette.responses import JSONResponse, Response

LOOPBACK_HOSTS = {"localhost", "127.0.0.1", "::1", "[::1]"}
SAFE_METHODS = {"GET", "HEAD", "OPTIONS"}
CSRF_HEADER = "x-mac-cleaner"

logger = logging.getLogger("mac_cleaner.security")


def _hostname(host_header: str) -> str:
    if host_header.startswith("["):  # [::1]:8000
        return host_header.split("]")[0] + "]"
    return host_header.rsplit(":", 1)[0] if host_header.count(":") == 1 else host_header


class LocalOnlyMiddleware(BaseHTTPMiddleware):
    async def dispatch(self, request: Request, call_next) -> Response:
        host = _hostname(request.headers.get("host", "")).lower()
        if host not in LOOPBACK_HOSTS:
            return _refuse(request, "Unknown host")

        if request.method not in SAFE_METHODS:
            if request.headers.get(CSRF_HEADER) != "1":
                return _refuse(request, "Missing X-Mac-Cleaner header")
            origin = request.headers.get("origin")
            if origin and (urlsplit(origin).hostname or "").lower() not in LOOPBACK_HOSTS:
                return _refuse(request, "Cross-origin request refused")

        response = await call_next(request)
        if request.method not in SAFE_METHODS:
            logger.info("%s %s -> %d", request.method, request.url.path, response.status_code)
        return response


def _refuse(request: Request, reason: str) -> Response:
    logger.warning(
        "Refused %s %s: %s (host=%r, origin=%r)", request.method, request.url.path, reason,
        request.headers.get("host"), request.headers.get("origin"),
    )
    return JSONResponse({"detail": reason}, status_code=403)
