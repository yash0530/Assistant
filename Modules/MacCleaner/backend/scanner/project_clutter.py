"""Find rebuildable folders inside code projects: node_modules, virtualenvs,
build output. Source code is never touched — only folders a single command
(npm install, pip install, cargo build...) recreates.
"""

from __future__ import annotations

import os
from dataclasses import dataclass
from typing import Callable

from backend.models import FileEntry, Safety, ScanType
from backend.scanner.base import BaseScanner
from backend.utils import age_days, tree_stats

MIN_SIZE = 5_000_000
MAX_DEPTH = 8
SKIP_DIRS = {"Library", ".Trash", ".git", ".hg", ".svn"}


@dataclass(frozen=True)
class Rule:
    kind: str
    recreate: str
    matches: Callable[[str, str], bool]  # (folder name, parent path) -> bool


def _sibling(*names: str) -> Callable[[str, str], bool]:
    return lambda _name, parent: any(os.path.exists(os.path.join(parent, n)) for n in names)


RULES: dict[str, Rule] = {
    "node_modules": Rule("Node packages", "npm install", lambda n, p: True),
    ".venv": Rule("Python virtualenv", "python -m venv", lambda n, p: True),
    "venv": Rule("Python virtualenv", "python -m venv",
                 lambda n, p: os.path.exists(os.path.join(p, n, "pyvenv.cfg"))),
    ".next": Rule("Next.js build", "next build / next dev", lambda n, p: True),
    ".nuxt": Rule("Nuxt build", "nuxt build", lambda n, p: True),
    ".turbo": Rule("Turborepo cache", "turbo run", lambda n, p: True),
    ".parcel-cache": Rule("Parcel cache", "parcel build", lambda n, p: True),
    ".svelte-kit": Rule("SvelteKit build", "vite build", lambda n, p: True),
    "target": Rule("Rust build", "cargo build", _sibling("Cargo.toml")),
    ".gradle": Rule("Gradle build cache", "gradle build",
                    _sibling("build.gradle", "build.gradle.kts", "settings.gradle")),
    "Pods": Rule("CocoaPods", "pod install", _sibling("Podfile")),
    ".build": Rule("Swift build", "swift build", _sibling("Package.swift")),
    ".tox": Rule("tox environments", "tox", lambda n, p: True),
    ".mypy_cache": Rule("mypy cache", "mypy", lambda n, p: True),
    ".pytest_cache": Rule("pytest cache", "pytest", lambda n, p: True),
}


class ProjectClutterScanner(BaseScanner):
    scan_type = ScanType.PROJECT_CLUTTER
    start_message = "Looking for code projects…"

    def scan(self) -> list[FileEntry]:
        home = str(self.home)
        entries: list[FileEntry] = []
        stack = [(home, 0)]
        while stack:
            self.check_cancelled()
            current, depth = stack.pop()
            try:
                with os.scandir(current) as it:
                    children = [c for c in it if c.is_dir(follow_symlinks=False)]
            except OSError:
                continue
            for child in children:
                self.tick()
                name = child.name
                if name in SKIP_DIRS or (current == home and name.startswith(".")):
                    continue
                rule = RULES.get(name)
                if rule and rule.matches(name, current):
                    self._add(entries, child.path, rule)
                    continue  # never look inside a match
                if depth < MAX_DEPTH and not name.endswith((".app", ".photoslibrary")):
                    stack.append((child.path, depth + 1))
        return entries

    def _add(self, entries: list[FileEntry], path: str, rule: Rule) -> None:
        project = os.path.dirname(path)
        self.report(project.replace(str(self.home), "~", 1))
        stats = tree_stats(path, should_stop=self.cancelled)
        if stats.size < MIN_SIZE:
            return
        # How long since anyone worked on the project, judged by its top level.
        try:
            project_mtime = max(
                (e.stat(follow_symlinks=False).st_mtime for e in os.scandir(project)
                 if e.path != path),
                default=os.stat(project).st_mtime,
            )
        except OSError:
            project_mtime = stats.newest_mtime
        idle = age_days(project_mtime)
        entries.append(
            FileEntry(
                path=path,
                name=f"{os.path.basename(project)}/{os.path.basename(path)}",
                size=stats.size,
                is_dir=True,
                group=_idle_group(idle),
                kind=rule.kind,
                safety=Safety.SAFE if idle >= 30 else Safety.REVIEW,
                note=f"Recreate with {rule.recreate}",
                age_days=idle,
            )
        )


def _idle_group(days: float) -> str:
    if days < 30:
        return "Projects you're working on"
    if days < 180:
        return "Projects idle for 1–6 months"
    return "Projects idle for 6+ months"
