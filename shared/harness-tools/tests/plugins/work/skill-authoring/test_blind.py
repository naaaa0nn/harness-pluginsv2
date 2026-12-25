#!/usr/bin/env python3
"""答えを伏せる script の正例と反例。"""

from __future__ import annotations

import json
import os
import runpy
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from shutil import copyfile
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
        (self.source / "new-1" / "report.md").write_text("直した version の答え", encoding="utf-8")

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
                self.assertEqual((target / label / "report.md").read_text(encoding="utf-8"), "直した version の答え")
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

    def test_existing_mapping_is_preserved(self) -> None:
        target, mapping = self.root / "grade", self.root / "map.json"
        mapping.write_text("previous")
        self.assertNotEqual(self.run_blind(target, mapping).returncode, 0)
        self.assertEqual(mapping.read_text(), "previous")
        self.assertFalse(target.exists())

    def test_mapping_appears_only_after_every_answer_is_copied(self) -> None:
        target, mapping = self.root / "grade", self.root / "map.json"
        blind = runpy.run_path(str(BLIND))["blind"]
        with patch("shutil.copyfile", side_effect=OSError("disk full")):
            with self.assertRaisesRegex(OSError, "disk full"):
                blind(self.source, target, mapping)
        self.assertFalse(mapping.exists())

        self.assertNotEqual(self.run_blind(target, mapping).returncode, 0)
        result = self.run_blind(self.root / "grade-2", mapping)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(len(json.loads(mapping.read_text())), 2)

    def test_second_copy_fails_before_mapping_is_written(self) -> None:
        source = self.root / "files"
        source.mkdir()
        (source / "a.md").write_text("A")
        (source / "b.md").write_text("B")
        target, mapping = self.root / "grade", self.root / "map.json"
        blind = runpy.run_path(str(BLIND))["blind"]

        def fail_second_copy(src: Path, dst: Path) -> Path:
            if copy.call_count == 1:
                return copyfile(src, dst)
            self.assertTrue((target / "R01.md").is_file())
            self.assertFalse(mapping.exists())
            raise OSError("disk full")

        with patch("shutil.copyfile", side_effect=fail_second_copy) as copy:
            with self.assertRaisesRegex(OSError, "disk full"):
                blind(source, target, mapping)
        self.assertFalse(mapping.exists())

    def test_copied_answers_do_not_show_when_they_were_written(self) -> None:
        written = self.source / "none-1.md"
        os.utime(written, (1000000000, 1000000000))
        os.utime(self.source / "new-1", (1100000000, 1100000000))
        target = self.root / "grade"
        result = self.run_blind(target, self.root / "map.json")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(len({path.stat().st_mtime_ns for path in target.rglob("*")}), 1)
        self.assertEqual(written.stat().st_mtime, 1000000000)

    def test_empty_answers_are_rejected(self) -> None:
        for path in (self.source / "none-1.md", self.source / "new-1" / "report.md"):
            path.unlink()
        (self.source / "new-1").rmdir()
        self.assertNotEqual(self.run_blind(self.root / "grade", self.root / "map.json").returncode, 0)


if __name__ == "__main__":
    unittest.main()
