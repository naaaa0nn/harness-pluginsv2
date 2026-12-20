#!/usr/bin/env python3
"""答えを伏せる script の正例と反例。"""

from __future__ import annotations

import errno
import json
import os
import runpy
import signal
import subprocess
import sys
import tempfile
import unittest
from contextlib import contextmanager
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[6]
BLIND = ROOT / "plugins/work/skill-authoring/skills/evaluate-skill/scripts/blind.py"


class BlindTest(unittest.TestCase):
    def setUp(self) -> None:
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        self.source = self.root / "answers"
        self.source.mkdir()
        (self.source / "none-1.md").write_text("対象なしの答え", encoding="utf-8")
        (self.source / "new-1").mkdir()
        (self.source / "new-1" / "report.md").write_text("直した版の答え", encoding="utf-8")

    def run_blind(self, target: Path, mapping: Path) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            [sys.executable, str(BLIND), str(self.source), str(target), str(mapping)],
            capture_output=True, text=True, check=False,
        )

    def test_answers_keep_their_contents_and_lose_their_names(self) -> None:
        target, mapping = self.root / "grade", self.root / "map.json"
        result = self.run_blind(target, mapping)
        self.assertEqual(result.returncode, 0, result.stderr)
        names = json.loads(mapping.read_text(encoding="utf-8"))
        self.assertEqual(sorted(names.values()), ["new-1", "none-1.md"])
        for label, name in names.items():
            if name == "new-1":
                self.assertEqual((target / label / "report.md").read_text(encoding="utf-8"), "直した版の答え")
            else:
                self.assertEqual((target / f"{label}.md").read_text(encoding="utf-8"), "対象なしの答え")
        shown = " ".join(str(path.relative_to(target)) for path in target.rglob("*"))
        self.assertNotIn("new-1", shown)
        self.assertNotIn("none-1", shown)

    def test_mapping_inside_the_graded_folder_is_rejected(self) -> None:
        target = self.root / "grade"
        result = self.run_blind(target, target / "map.json")
        self.assertNotEqual(result.returncode, 0)
        self.assertFalse(target.exists())

    def test_existing_grading_folder_is_not_mixed(self) -> None:
        target = self.root / "grade"
        target.mkdir()
        (target / "R01.md").write_text("前の答え", encoding="utf-8")
        result = self.run_blind(target, self.root / "map.json")
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual((target / "R01.md").read_text(encoding="utf-8"), "前の答え")

    def test_mapping_cannot_become_an_answer_on_retry(self) -> None:
        target = self.root / "grade"
        for parent in (self.source, self.source / "new-1"):
            with self.subTest(parent=parent):
                mapping = parent / "map.json"
                rejected = self.root / ("grade-" + parent.name)
                result = self.run_blind(rejected, mapping)
                self.assertNotEqual(result.returncode, 0)
                self.assertFalse(rejected.exists())
                self.assertFalse(mapping.exists())

        mapping = self.root / "map.json"
        result = self.run_blind(target, mapping)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(len(list(target.iterdir())), 2)
        self.assertEqual(sorted(json.loads(mapping.read_text()).values()), ["new-1", "none-1.md"])

    def long_parent(self) -> Path:
        parent = self.root
        limit = os.pathconf(parent, "PC_PATH_MAX")
        remaining = limit - 15 - len(os.fsencode(parent))
        while remaining > 0:
            size = min(200, remaining - 1)
            if remaining == size + 2:
                size -= 1
            parent /= "p" * size
            remaining -= size + 1
        parent.mkdir(parents=True)
        return parent

    def test_long_parent_rejects_unopenable_answers(self) -> None:
        parent = self.long_parent()
        for nested in (False, True):
            with self.subTest(nested=nested):
                target = parent / ("g" if nested else "h")
                mapping = self.root / f"{target.name}.json"
                self.source = self.root / target.name
                folder = self.source / "new-1" if nested else self.source
                folder.mkdir(parents=True)
                answer = folder / ("answer." + "長" * 12)
                answer.write_text("one")
                result = self.run_blind(target, mapping)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn("短い", result.stderr)
                self.assertFalse(target.exists())
                self.assertFalse(mapping.exists())

    def test_long_parent_allows_outputs_that_fit(self) -> None:
        parent = self.long_parent()
        source = self.root / "single"
        source.mkdir()
        (source / "answer").write_text("one")
        target, mapping = parent / "g", self.root / "map.json"
        target.mkdir()
        (target / "R01").write_text("one")
        (target / "R01").unlink()
        target.rmdir()

        result = subprocess.run(
            [sys.executable, str(BLIND), str(source), str(target), str(mapping)],
            capture_output=True, text=True, check=False,
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual((target / "R01").read_text(), "one")
        self.assertEqual(json.loads(mapping.read_text()), {"R01": "answer"})

    def run_with_hook(self, hook: str, target: Path, mapping: Path, cwd: Path) -> subprocess.CompletedProcess[str]:
        script = """
import os
import runpy
import signal
import sys
from pathlib import Path

sys.argv = sys.argv[1:]
""" + hook + """
runpy.run_path(sys.argv[0], run_name="__main__")
"""
        return subprocess.run(
            [sys.executable, "-c", script, str(BLIND), str(self.source), str(target), str(mapping)],
            cwd=cwd, capture_output=True, text=True, check=False,
        )

    def test_moved_launch_directory_does_not_fail_publication(self) -> None:
        launch = self.root / "launch"
        launch.mkdir()
        target, mapping = self.root / "grade", self.root / "map.json"
        result = self.run_with_hook("""
launch = Path.cwd()
original_rename = Path.rename
def move_before_publish(path, destination):
    os.rename(launch, launch.with_name("moved"))
    return original_rename(path, destination)
Path.rename = move_before_publish
""", target, mapping, launch)
        self.assertTrue((self.root / "moved").is_dir())
        self.assertEqual(result.returncode, 0, result.stderr)
        names = json.loads(mapping.read_text())
        self.assertEqual(sorted(names.values()), ["new-1", "none-1.md"])
        for label, name in names.items():
            source = self.source / name
            if source.is_dir():
                self.assertEqual((target / label / "report.md").read_bytes(), (source / "report.md").read_bytes())
            else:
                self.assertEqual((target / (label + source.suffix)).read_bytes(), source.read_bytes())

    def test_termination_before_mapping_write_allows_retry(self) -> None:
        target, mapping = self.root / "grade", self.root / "map.json"
        result = self.run_with_hook("""
original_open = Path.open
def stop_on_create(path, mode="r", *args, **kwargs):
    stream = original_open(path, mode, *args, **kwargs)
    if "x" in mode:
        os.kill(os.getpid(), signal.SIGTERM)
    return stream
Path.open = stop_on_create
""", target, mapping, self.root)
        self.assertEqual(result.returncode, -signal.SIGTERM, result.stderr)
        self.assertFalse(target.exists())
        self.assertFalse(mapping.exists())
        retry = self.run_blind(target, mapping)
        self.assertEqual(retry.returncode, 0, retry.stderr)
        self.assertEqual(sorted(json.loads(mapping.read_text()).values()), ["new-1", "none-1.md"])

    def test_mapping_without_hard_links(self) -> None:
        target, mapping = self.root / "grade", self.root / "map.json"
        blind = runpy.run_path(str(BLIND))["blind"]
        with patch("os.link", side_effect=OSError(errno.ENOTSUP, "no hard links")):
            blind(self.source, target, mapping)
        self.assertEqual(len(list(target.iterdir())), 2)
        self.assertEqual(sorted(json.loads(mapping.read_text()).values()), ["new-1", "none-1.md"])

    def test_existing_mapping_is_preserved(self) -> None:
        target, mapping = self.root / "grade", self.root / "map.json"
        mapping.write_text("previous")
        self.assertNotEqual(self.run_blind(target, mapping).returncode, 0)
        self.assertEqual(mapping.read_text(), "previous")
        self.assertFalse(target.exists())

    def test_partial_mapping_is_removed_before_retry(self) -> None:
        target, mapping = self.root / "grade", self.root / "map.json"
        blind = runpy.run_path(str(BLIND))["blind"]

        original_open = Path.open

        @contextmanager
        def interrupt_write(path, *args, **kwargs):
            with original_open(path, *args, **kwargs) as stream:
                yield stream
                if stream.writable():
                    raise OSError(errno.ENOSPC, "disk full")

        with patch.object(Path, "open", interrupt_write):
            with self.assertRaisesRegex(OSError, "disk full"):
                blind(self.source, target, mapping)
        self.assertEqual(set(self.root.iterdir()), {self.source})
        self.assertEqual(self.run_blind(target, mapping).returncode, 0)

    def test_mapping_failure_leaves_no_output_and_allows_retry(self) -> None:
        target = self.root / "grade"
        parent = self.root / "private"
        parent.write_text("existing")
        mapping = parent / "map.json"
        result = self.run_blind(target, mapping)
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(parent.read_text(), "existing")
        self.assertEqual(set(self.root.iterdir()), {self.source, parent})

        parent.unlink()
        result = self.run_blind(target, mapping)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(len(list(target.iterdir())), 2)
        self.assertEqual(len(json.loads(mapping.read_text())), 2)

    def test_copied_directories_share_one_timestamp_without_changing_source(self) -> None:
        answer = self.source / "new-1"
        nested = answer / "details"
        nested.mkdir()
        os.utime(answer, (1000000000, 1000000000))
        os.utime(nested, (1100000000, 1100000000))
        target = self.root / "grade"
        result = self.run_blind(target, self.root / "map.json")
        self.assertEqual(result.returncode, 0, result.stderr)
        copied = next(path for path in target.iterdir() if path.is_dir())
        self.assertEqual(copied.stat().st_mtime_ns, (copied / "details").stat().st_mtime_ns)
        self.assertEqual(answer.stat().st_mtime, 1000000000)
        self.assertEqual(nested.stat().st_mtime, 1100000000)

    def test_empty_answers_are_rejected(self) -> None:
        for path in (self.source / "none-1.md", self.source / "new-1" / "report.md"):
            path.unlink()
        (self.source / "new-1").rmdir()
        self.assertNotEqual(self.run_blind(self.root / "grade", self.root / "map.json").returncode, 0)


if __name__ == "__main__":
    unittest.main()
