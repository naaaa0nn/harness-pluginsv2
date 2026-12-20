#!/usr/bin/env python3
"""答えを伏せる script の正例と反例。"""

from __future__ import annotations

import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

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
