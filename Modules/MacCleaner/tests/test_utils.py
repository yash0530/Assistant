from __future__ import annotations

import os
from pathlib import Path

from backend.utils import human_size, is_within, tree_stats


def test_human_size_uses_decimal_units_like_finder():
    assert human_size(0) == "0 B"
    assert human_size(-5) == "0 B"
    assert human_size(999) == "999 B"
    assert human_size(1_500) == "1.5 KB"
    assert human_size(38_000_000) == "38.0 MB"
    assert human_size(244_000_000_000) == "244 GB"
    assert human_size(2_000_000_000_000) == "2.0 TB"


def test_tree_stats_counts_allocated_bytes(tmp_path: Path):
    (tmp_path / "a").write_bytes(b"x" * 100_000)
    (tmp_path / "sub").mkdir()
    (tmp_path / "sub" / "b").write_bytes(b"x" * 50_000)
    stats = tree_stats(str(tmp_path))
    assert stats.files == 2
    assert 150_000 <= stats.size < 170_000  # rounded up to filesystem blocks


def test_tree_stats_ignores_sparse_holes(tmp_path: Path):
    sparse = tmp_path / "disk.raw"
    with open(sparse, "wb") as f:
        f.seek(500_000_000)
        f.write(b"x")
    assert tree_stats(str(sparse)).size < 1_000_000


def test_tree_stats_does_not_follow_symlinks(tmp_path: Path):
    outside = tmp_path / "outside"
    outside.mkdir()
    (outside / "big").write_bytes(b"x" * 1_000_000)
    inside = tmp_path / "inside"
    inside.mkdir()
    os.symlink(outside, inside / "link")
    assert tree_stats(str(inside)).size < 10_000


def test_tree_stats_counts_hard_links_once(tmp_path: Path):
    (tmp_path / "a").write_bytes(b"x" * 1_000_000)
    os.link(tmp_path / "a", tmp_path / "b")
    stats = tree_stats(str(tmp_path))
    assert stats.files == 1
    assert stats.size < 1_100_000


def test_tree_stats_on_missing_path():
    assert tree_stats("/definitely/not/here").size == 0


def test_is_within():
    assert is_within("/Users/a/x", "/Users/a")
    assert is_within("/Users/a", "/Users/a")
    assert not is_within("/Users/ab", "/Users/a")
    assert not is_within("/Users", "/Users/a")
