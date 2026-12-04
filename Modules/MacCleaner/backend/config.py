"""Runtime configuration, read from environment variables.

MAC_CLEANER_HOME      Treat this directory as the user's home (tests / demos).
                      When set, Trash operations stay inside <home>/.Trash and
                      never touch the real Trash.
MAC_CLEANER_APP_DIRS  Colon-separated list of directories holding .app bundles
                      (defaults to the standard macOS locations).
MAC_CLEANER_HOST      Bind address (default 127.0.0.1).
MAC_CLEANER_PORT      Port (default 8000).
"""

from __future__ import annotations

import os
from pathlib import Path

DEFAULT_APP_DIRS = [
    "/Applications",
    "~/Applications",
    "/System/Applications",
    "/System/Library/CoreServices",
    "/System/Cryptexes/App/System/Applications",
]


def home() -> Path:
    override = os.environ.get("MAC_CLEANER_HOME")
    return Path(override).expanduser().resolve() if override else Path.home()


def is_sandboxed_home() -> bool:
    """True when running against a substitute home (never the real Trash)."""
    return bool(os.environ.get("MAC_CLEANER_HOME"))


def app_dirs() -> list[Path]:
    raw = os.environ.get("MAC_CLEANER_APP_DIRS")
    dirs = raw.split(":") if raw else DEFAULT_APP_DIRS
    result = []
    for d in dirs:
        if d.startswith("~"):
            d = str(home()) + d[1:]
        result.append(Path(d))
    return result


def host() -> str:
    return os.environ.get("MAC_CLEANER_HOST", "127.0.0.1")


def port() -> int:
    return int(os.environ.get("MAC_CLEANER_PORT", "8000"))
