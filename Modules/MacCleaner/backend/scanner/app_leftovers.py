"""Find data left behind in ~/Library by apps that are no longer installed.

How it works:
1. Build a catalog of installed apps (bundle IDs, names, vendors) by reading
   every Info.plist under the standard app folders, including Apple's.
2. Walk the per-app folders in ~/Library (caches and logs are left to the
   caches scan, which handles them more safely) and keep only entries that match
   nothing in the catalog.

Matching is deliberately generous: anything that *might* belong to an
installed app, to macOS, or that was modified in the last week is left out.
A missed leftover costs some disk space; a false positive costs someone's data.
"""

from __future__ import annotations

import os
import plistlib
import re
from dataclasses import dataclass, field
from pathlib import Path

from backend import config
from backend.models import FileEntry, Safety, ScanType
from backend.scanner.base import BaseScanner
from backend.utils import age_days, tree_stats

MIN_SIZE = 500_000
RECENT_DAYS = 7

LOCATIONS = [
    ("Application Support", "Application Support"),
    ("Containers", "Containers"),
    ("Group Containers", "Group Containers"),
    ("Preferences", "Preferences"),
    ("Saved Application State", "Saved state"),
    ("HTTPStorages", "Web storage"),
    ("WebKit", "Web storage"),
    ("Cookies", "Cookies"),
]

SUFFIXES = (".plist", ".savedstate", ".binarycookies")
TEAM_ID_PREFIX = re.compile(r"^[A-Z0-9]{10}\.")
DAEMON_NAME = re.compile(r"^[a-z]{3,}d$")
BUNDLE_ID_LIKE = re.compile(r"^[a-z0-9_-]+(\.[a-z0-9_-]+)+$")

# Vendor prefixes shared by unrelated developers.
GENERIC_VENDORS = {"com.github", "io.github", "com.electron", "org.electron", "com.example"}
# Bundle-ID components too generic to identify an app.
GENERIC_TOKENS = {
    "com", "org", "net", "app", "apps", "mac", "macos", "osx", "desktop", "client",
    "helper", "agent", "launcher", "service", "plugin", "extension", "widget",
    "main", "beta", "free", "pro", "lite", "shared", "group", "the", "electron",
}
# Non-bundle-ID folders that belong to macOS itself.
SYSTEM_NAMES = {
    "accounts", "accountsd", "addressbook", "animoji", "apple", "applemediaservices",
    "appstore", "applicationscripts", "assistants", "audio", "books", "byhost",
    "callhistorydb", "callhistorytransactions", "calendars", "cloudkit", "clouddocs",
    "colorpickers", "colors", "compositions", "connectedaccounts", "contacts",
    "controlcenter", "coreparsec", "crashreporter", "differentialprivacy", "diskimages",
    "dock", "facetime", "favorites", "fileprovider", "fontcollections", "fonts",
    "freeform", "home", "icdd", "icloud", "identityservicesd", "ilifemediabrowser",
    "inputmethods", "journal", "keyboardlayouts", "keychains", "knowledge", "mail",
    "maildownloads", "maps", "messages", "metadata", "mobiledocuments", "mobilesync",
    "music", "networkserviceproxy", "news", "notes", "passwords", "photos", "podcasts",
    "preferencepanes", "preview", "printers", "pubsub", "quicklook", "reminders",
    "safari", "screensavers", "screentime", "services", "shortcuts", "siri", "siritts",
    "sounds", "spelling", "spotlight", "stickies", "stocks", "suggestions",
    "syncservices", "textedit", "tips", "tv", "ubiquity", "voices", "wallpaper",
    "weather", "homeenergyd", "familycircle", "loginwindow", "pbs", "sharedfilelist",
    "applicationsupport", "caches", "containers", "logs", "diagnosticreports",
}


def _norm(text: str) -> str:
    return re.sub(r"[^a-z0-9]", "", text.lower())


def entry_key(name: str, location: str) -> str:
    """Turn a Library entry name into the identifier we match on."""
    key = name
    lower = key.lower()
    for suffix in SUFFIXES:
        if lower.endswith(suffix):
            key = key[: -len(suffix)]
            break
    if location == "Group Containers":
        key = TEAM_ID_PREFIX.sub("", key)
        if key.lower().startswith("group."):
            key = key[len("group."):]
        key = TEAM_ID_PREFIX.sub("", key)
    return key.lower()


@dataclass
class AppCatalog:
    bundle_ids: set[str] = field(default_factory=set)
    vendors: set[str] = field(default_factory=set)
    names: set[str] = field(default_factory=set)  # normalised app/bundle names
    tokens: set[str] = field(default_factory=set)  # normalised bundle-ID parts

    def add(self, bundle_id: str | None, names: list[str]) -> None:
        for n in names:
            normalised = _norm(n)
            if len(normalised) >= 2:
                self.names.add(normalised)
        if not bundle_id:
            return
        bid = bundle_id.lower()
        self.bundle_ids.add(bid)
        parts = bid.split(".")
        if len(parts) >= 2:
            vendor = ".".join(parts[:2])
            if vendor not in GENERIC_VENDORS:
                self.vendors.add(vendor)
        for part in parts[_first_specific_part(parts):]:
            normalised = _norm(part)
            if len(normalised) >= 4 and normalised not in GENERIC_TOKENS:
                self.tokens.add(normalised)

    def owns(self, key: str) -> bool:
        """True if `key` plausibly belongs to an installed app or to macOS."""
        if key.startswith("com.apple") or key.startswith("apple.") or key.startswith("."):
            return True
        if BUNDLE_ID_LIKE.match(key):
            parts = key.split(".")
            if "apple" in parts[:2]:
                return True
            for bid in self.bundle_ids:
                if key == bid or key.startswith(bid + ".") or bid.startswith(key + "."):
                    return True
            if ".".join(parts[:2]) in self.vendors:
                return True
            for part in parts[_first_specific_part(parts):]:
                normalised = _norm(part)
                if len(normalised) >= 4 and normalised not in GENERIC_TOKENS and (
                    normalised in self.names or normalised in self.tokens
                ):
                    return True
            return False

        normalised = _norm(key)
        if len(normalised) < 3 or normalised in SYSTEM_NAMES:
            return True
        if DAEMON_NAME.match(key):  # e.g. "askpermissiond": a macOS background service
            return True
        if normalised in self.names or normalised in self.tokens:
            return True
        for name in self.names | self.tokens:
            if len(name) >= 4 and (name in normalised or normalised in name):
                return True
        return False


def _first_specific_part(parts: list[str]) -> int:
    """Index of the first bundle-ID component that can identify an app:
    skips the TLD, and the host too for shared hosts like com.github."""
    return 2 if ".".join(parts[:2]) in GENERIC_VENDORS else 1


def read_app_info(app_path: Path) -> tuple[str | None, list[str]]:
    names = [app_path.stem]
    try:
        with open(app_path / "Contents" / "Info.plist", "rb") as f:
            info = plistlib.load(f)
    except Exception:
        return None, names
    for key in ("CFBundleName", "CFBundleDisplayName", "CFBundleExecutable"):
        value = info.get(key)
        if isinstance(value, str):
            names.append(value)
    bundle_id = info.get("CFBundleIdentifier")
    return (bundle_id if isinstance(bundle_id, str) else None), names


def find_apps(roots: list[Path], max_depth: int = 3) -> list[Path]:
    """All .app bundles under `roots`, looking into plain folders and inside
    bundles (helper apps and login items share their parent's identity)."""
    found: list[Path] = []

    def visit(directory: Path, depth: int) -> None:
        try:
            children = list(os.scandir(directory))
        except OSError:
            return
        for child in children:
            if not child.is_dir(follow_symlinks=False) and not child.name.endswith(".app"):
                continue
            path = Path(child.path)
            if child.name.endswith(".app"):
                found.append(path)
                if depth < max_depth:
                    for sub in ("Contents/Applications", "Contents/Library/LoginItems",
                                "Contents/Helpers", "Contents/Frameworks"):
                        visit(path / sub, depth + 1)
            elif depth < max_depth and not child.name.startswith("."):
                visit(path, depth + 1)

    for root in roots:
        visit(root, 0)
    return found


def build_catalog(roots: list[Path]) -> AppCatalog:
    catalog = AppCatalog()
    for app in find_apps(roots):
        bundle_id, names = read_app_info(app)
        catalog.add(bundle_id, names)
    return catalog


class AppLeftoversScanner(BaseScanner):
    scan_type = ScanType.APP_LEFTOVERS
    start_message = "Reading installed apps…"

    def __init__(self, home: Path, threshold_mb: int | None = None,
                 app_roots: list[Path] | None = None) -> None:
        super().__init__(home, threshold_mb)
        self.app_roots = app_roots if app_roots is not None else config.app_dirs()

    def scan(self) -> list[FileEntry]:
        catalog = build_catalog(self.app_roots)
        self.check_cancelled()
        library = self.home / "Library"
        entries: list[FileEntry] = []

        for folder, group in LOCATIONS:
            base = library / folder
            self.report(f"~/Library/{folder}")
            try:
                names = sorted(os.listdir(base))
            except OSError:
                continue
            for name in names:
                self.check_cancelled()
                self.tick()
                if name.startswith("."):
                    continue
                key = entry_key(name, folder)
                if catalog.owns(key):
                    continue
                path = base / name
                if path.is_symlink():
                    continue
                stats = tree_stats(str(path), should_stop=self.cancelled)
                if stats.size < MIN_SIZE:
                    continue
                age = age_days(stats.newest_mtime)
                if age < RECENT_DAYS:
                    continue  # still being written to: something uses it
                entries.append(
                    FileEntry(
                        path=str(path),
                        name=name,
                        size=stats.size,
                        is_dir=path.is_dir(),
                        group=group,
                        kind=_kind(key),
                        safety=Safety.REVIEW,
                        note="No installed app matches this",
                        age_days=age,
                    )
                )
        return entries


def _kind(key: str) -> str:
    """Best-guess owner label, e.g. 'com.spotify.client' -> 'Spotify'."""
    if BUNDLE_ID_LIKE.match(key):
        parts = [p for p in key.split(".")[1:] if _norm(p) not in GENERIC_TOKENS]
        if parts:
            return parts[0].replace("-", " ").replace("_", " ").title()
    return ""
