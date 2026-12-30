#!/usr/bin/env python3
"""検証用の題材が事業ごとにそろい、配布物から参照されず、ほかの plugin を名前で指していないことを確かめる。"""

import importlib.util
import json
import re
import sys
import unittest
from pathlib import Path

from validation_cases import CASES

ROOT = Path(__file__).resolve().parents[3]
PLUGINS = {"product-core", "business-core", "user-experience", "technical-design"}
sys.path.insert(0, str(ROOT / "shared/harness-tools/tools"))
SPEC = importlib.util.spec_from_file_location("repository_check", ROOT / "shared/harness-tools/tools/validate-plugin-repository.py")
CHECK = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(CHECK)


def case_names():
    return {path.name for path in CASES.iterdir() if path.is_dir()}


def mentions(root, words):
    pattern = re.compile("|".join(map(re.escape, sorted(words))))
    for path in sorted(root.rglob("*")):
        if pattern.search(str(path.relative_to(root))):
            yield str(path)
        if path.is_file():
            text = path.read_bytes().decode("utf-8", errors="ignore")
            yield from (f"{path}:{number}" for number, line in enumerate(text.splitlines(), 1) if pattern.search(line))


class ValidationCasesTest(unittest.TestCase):
    def test_every_case_has_the_four_sets_and_is_listed(self):
        self.assertEqual({path.name for path in CASES.iterdir()} - case_names(), {"README.md"})
        for case in case_names():
            self.assertEqual({path.name for path in (CASES / case).iterdir()}, PLUGINS, case)
        listed = re.findall(r"^\| \[([^\]]+)\]\(\1/", (CASES / "README.md").read_text(encoding="utf-8"), re.MULTILINE)
        self.assertEqual(sorted(listed), sorted(case_names()))

    def test_packages_do_not_refer_to_the_cases(self):
        self.assertEqual(list(mentions(ROOT / "plugins", case_names() | {CASES.name})), [])
        # 題材の中には、題材の名前がある。
        self.assertTrue(list(mentions(CASES, case_names())))

    def test_cases_do_not_name_another_plugin(self):
        entries = json.loads((ROOT / ".claude-plugin/marketplace.json").read_text(encoding="utf-8"))["plugins"]
        packages = {entry["name"]: ROOT / entry["source"] for entry in entries}
        skills = {name: CHECK.subdirectories(package / "skills") for name, package in packages.items()}
        for plugin in sorted(PLUGINS):
            own = {plugin} | skills[plugin] | CHECK.subdirectories(packages[plugin] / "internal")
            foreign = set(packages).union(*skills.values()) - own
            with self.subTest(plugin):
                self.assertEqual(CHECK.foreign_references([CASES / case / plugin for case in sorted(case_names())], foreign), [])


if __name__ == "__main__":
    unittest.main()
