"""Find large files (and large opaque bundles) in the home folder.

Skips ~/Library (covered by the caches / leftovers scans), the Trash, other
volumes, tool-managed hidden folders (~/.npm, ~/.cargo, ...) and project
build folders like node_modules or virtualenvs (see the project clutter scan)
— removing a single file from inside any of those breaks the whole thing.
Downloaded AI models are listed one model folder at a time for the same reason. macOS packages such as .app or
.photoslibrary are treated as single items rather than walked into, so we
never suggest deleting a file from inside an app or a Photos library.
"""

from __future__ import annotations

import os
import stat

from backend.models import FileEntry, Safety, ScanType
from backend.scanner.base import BaseScanner
from backend.utils import age_days, disk_usage_of, tree_stats

DEFAULT_THRESHOLD_MB = 100

SKIP_TOP_LEVEL = {"Library", ".Trash"}
SKIP_ANYWHERE = {
    ".git", ".hg", ".svn", "node_modules", ".venv", "venv", ".next", ".nuxt", ".turbo",
    "__pycache__", ".gradle", ".tox", ".mypy_cache", ".pytest_cache", "Pods", ".build",
    "DerivedData",
}
# Hidden home folders that hold downloaded models: (relative path, depth of one model).
MODEL_STORES = [
    (".lmstudio/models", 2, "LM Studio model"),
    (".ollama/models", 0, "Ollama models"),
]

# Packages: listed as a whole, never walked into.
BUNDLE_EXTENSIONS = {
    ".app", ".bundle", ".framework", ".plugin", ".kext", ".xcarchive",
    ".photoslibrary", ".musiclibrary", ".tvlibrary", ".photolibrary",
    ".fcpbundle", ".imovielibrary", ".logicx", ".band", ".aplibrary",
    ".pvm", ".vmwarevm", ".utm", ".sparsebundle", ".xcodeproj", ".xcworkspace",
}
# Libraries that apps manage themselves: shown, but never removable here.
LOCKED_BUNDLES = {
    ".photoslibrary": "Managed by Photos — remove items from inside the app",
    ".photolibrary": "Managed by Photos — remove items from inside the app",
    ".musiclibrary": "Managed by Music — remove items from inside the app",
    ".tvlibrary": "Managed by TV — remove items from inside the app",
    ".aplibrary": "Managed by Aperture/Photos",
}

KINDS = {
    "Disk image": {".dmg", ".iso", ".img", ".sparseimage", ".sparsebundle"},
    "Installer": {".pkg", ".mpkg", ".xip"},
    "Archive": {".zip", ".tar", ".gz", ".tgz", ".bz2", ".xz", ".7z", ".rar", ".zst"},
    "Video": {".mp4", ".mov", ".mkv", ".avi", ".m4v", ".webm", ".wmv", ".mts"},
    "Audio": {".mp3", ".wav", ".aiff", ".flac", ".m4a", ".aac"},
    "Image": {".jpg", ".jpeg", ".png", ".heic", ".tiff", ".psd", ".raw", ".cr2", ".nef", ".dng"},
    "Document": {".pdf", ".key", ".pages", ".numbers", ".docx", ".pptx", ".xlsx"},
    "Virtual machine": {".pvm", ".vmwarevm", ".utm", ".vdi", ".vmdk", ".qcow2"},
    "Database": {".sqlite", ".db", ".sql"},
    "Log": {".log"},
    "Model weights": {".gguf", ".safetensors", ".ckpt", ".pt", ".pth", ".onnx", ".bin"},
    "App": {".app"},
    "Xcode archive": {".xcarchive"},
    "Media library": {".photoslibrary", ".musiclibrary", ".tvlibrary", ".fcpbundle",
                      ".imovielibrary", ".logicx", ".band"},
}
_EXT_TO_KIND = {ext: kind for kind, exts in KINDS.items() for ext in exts}


def kind_for(name: str) -> str:
    return _EXT_TO_KIND.get(os.path.splitext(name)[1].lower(), "File")


class LargeFilesScanner(BaseScanner):
    scan_type = ScanType.LARGE_FILES
    start_message = "Looking through your home folder…"

    def scan(self) -> list[FileEntry]:
        threshold = (self.threshold_mb or DEFAULT_THRESHOLD_MB) * 1_000_000
        home = str(self.home)
        try:
            home_dev = os.lstat(home).st_dev
        except OSError:
            return []

        entries: list[FileEntry] = []
        stack = [home]
        while stack:
            self.check_cancelled()
            current = stack.pop()
            rel = os.path.relpath(current, home)
            self.report(f"~/{rel}" if rel != "." else "~")
            try:
                with os.scandir(current) as it:
                    children = list(it)
            except OSError:
                continue

            for entry in children:
                if current == home and (entry.name in SKIP_TOP_LEVEL or entry.name.startswith(".")):
                    continue
                if entry.name in SKIP_ANYWHERE:
                    continue
                try:
                    st = entry.stat(follow_symlinks=False)
                except OSError:
                    continue
                self.tick()
                ext = os.path.splitext(entry.name)[1].lower()

                if stat.S_ISDIR(st.st_mode):
                    if st.st_dev != home_dev:
                        continue
                    if ext in BUNDLE_EXTENSIONS:
                        self._add_bundle(entries, entry.path, entry.name, ext, threshold)
                    elif not os.path.exists(os.path.join(entry.path, "pyvenv.cfg")):
                        stack.append(entry.path)
                    continue

                if not stat.S_ISREG(st.st_mode):
                    continue
                size = disk_usage_of(st)
                if size < threshold:
                    continue
                entries.append(
                    FileEntry(
                        path=entry.path,
                        name=entry.name,
                        size=size,
                        group=self._group_for(entry.path),
                        kind=kind_for(entry.name),
                        safety=Safety.REVIEW,
                        age_days=age_days(max(st.st_mtime, st.st_atime)),
                    )
                )
        self._add_models(entries, threshold)
        return entries

    def _add_models(self, entries: list[FileEntry], threshold: int) -> None:
        for relpath, depth, kind in MODEL_STORES:
            base = os.path.join(self.home, relpath)
            if not os.path.isdir(base) or os.path.islink(base):
                continue
            self.report(f"~/{relpath}")
            units = [base]
            for _ in range(depth):
                units = [
                    os.path.join(u, n) for u in units if os.path.isdir(u)
                    for n in sorted(os.listdir(u)) if not n.startswith(".")
                ]
            for unit in units:
                self.check_cancelled()
                stats = tree_stats(unit, should_stop=self.cancelled)
                if stats.size < threshold:
                    continue
                name = os.path.relpath(unit, base) if depth else os.path.basename(unit)
                entries.append(
                    FileEntry(
                        path=unit,
                        name=name,
                        size=stats.size,
                        is_dir=os.path.isdir(unit),
                        group="AI models",
                        kind=kind,
                        safety=Safety.REVIEW,
                        note="Downloaded model — you can download it again later",
                        age_days=age_days(stats.newest_mtime),
                    )
                )

    def _add_bundle(
        self, entries: list[FileEntry], path: str, name: str, ext: str, threshold: int
    ) -> None:
        stats = tree_stats(path, should_stop=self.cancelled)
        if stats.size < threshold:
            return
        locked_note = LOCKED_BUNDLES.get(ext)
        entries.append(
            FileEntry(
                path=path,
                name=name,
                size=stats.size,
                is_dir=True,
                group=self._group_for(path),
                kind=kind_for(name) if kind_for(name) != "File" else "Package",
                safety=Safety.LOCKED if locked_note else Safety.REVIEW,
                note=locked_note,
                age_days=age_days(stats.newest_mtime),
            )
        )

    def _group_for(self, path: str) -> str:
        rel = os.path.relpath(path, self.home)
        top = rel.split(os.sep, 1)[0]
        return "Home folder" if top == rel else top
