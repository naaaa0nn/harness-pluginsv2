#!/usr/bin/env python3
"""答えを伏せる script の正例と反例。"""

from __future__ import annotations

import json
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

    def test_empty_answers_are_rejected(self) -> None:
        for path in (self.source / "none-1.md", self.source / "new-1" / "report.md"):
            path.unlink()
        (self.source / "new-1").rmdir()
        self.assertNotEqual(self.run_blind(self.root / "grade", self.root / "map.json").returncode, 0)


if __name__ == "__main__":
    unittest.main()
