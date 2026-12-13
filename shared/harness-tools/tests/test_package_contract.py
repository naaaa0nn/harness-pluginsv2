#!/usr/bin/env python3
"""両 marketplace に共通する、配布前の故障と正しい参照の境界を検査する。"""
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

VALIDATOR = Path(__file__).resolve().parents[1] / "tools/validate-plugin-repository.py"
MARKETPLACES = (".claude-plugin/marketplace.json", ".agents/plugins/marketplace.json")


class PackageContractTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name).resolve()
        self.write("LICENSE", "fixture license\n")
        for name in ("one", "two"):
            package = f"plugins/{name}"
            self.write(f"{package}/LICENSE", "fixture license\n")
            manifest = {
                "name": name,
                "version": "1.0.0",
                "skills": [f"./skills/{name}"],
                "metadata": {"harness": {"marketplace": "fixture"}},
            }
            self.write_json(f"{package}/.claude-plugin/plugin.json", manifest)
            self.write_json(f"{package}/.codex-plugin/plugin.json", {
                **manifest, "interface": {"capabilities": ["Skills"]},
            })
            self.write(f"{package}/skills/{name}/SKILL.md", f"---\nname: {name}\ndescription: Skill\n---\n")
        for path in MARKETPLACES:
            entries = []
            for name in ("one", "two"):
                source = f"./plugins/{name}"
                if path.startswith(".agents"):
                    source = {"source": "local", "path": source}
                entries.append({"name": name, "version": "1.0.0", "source": source})
            self.write_json(path, {"name": "fixture", "plugins": entries})
        self.entry = "plugins/one/skills/one/SKILL.md"

    def write(self, path, content):
        target = self.root / path
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(content, encoding="utf-8")

    def write_json(self, path, value):
        self.write(path, json.dumps(value))

    def edit_json(self, path, edit):
        data = json.loads((self.root / path).read_text())
        edit(data)
        self.write_json(path, data)

    def append(self, content):
        self.write(self.entry, (self.root / self.entry).read_text() + content)

    def validate(self, expected=None):
        result = subprocess.run([sys.executable, str(VALIDATOR), str(self.root)], text=True, capture_output=True)
        if expected is None:
            self.assertEqual(result.returncode, 0, result.stderr)
        else:
            self.assertEqual(result.returncode, 1, result.stderr)
            self.assertIn(expected, result.stderr)

    def test_registration_missing_from_both_catalogs(self):
        for path in MARKETPLACES:
            self.edit_json(path, lambda data: data["plugins"].pop())
        self.validate("登録漏れ=['./plugins/two']")

    def test_duplicate_registration(self):
        self.edit_json(MARKETPLACES[0], lambda data: data["plugins"].append(data["plugins"][0]))
        self.validate("重複")

    def test_dangling_markdown_link(self):
        self.append("[資料](references/missing.md)\n")
        self.validate("リンク先が存在しない")

    def test_manifest_version_mismatch(self):
        self.edit_json("plugins/one/.codex-plugin/plugin.json", lambda data: data.update(version="2.0.0"))
        self.validate("manifest（名前・version・skills・metadata.harness）が一致しない")

    def test_distributed_license_matches_repository_license(self):
        self.write("plugins/one/LICENSE", "different license\n")
        self.validate("ルートのライセンス本文と一致しない")

    def test_dangling_documented_script(self):
        self.append("```bash\npython3 scripts/missing.py\n```\n")
        self.validate("実行先が存在しない")

    def test_positive_references_and_examples(self):
        self.write("plugins/one/skills/one/references/補足.md", "# 補足\n")
        self.write("plugins/one/skills/one/scripts/check.py", "pass\n")
        self.append(
            "[`補足`](references/補足.md)\n"
            "[外部](https://example.org/)\n"
            "判断は two が持つ。\n"
            "````markdown\n[成果物の見本](example.md)\n```gherkin\nGiven: example\n```\n````\n"
            "```bash\npython3 scripts/check.py\n```\n"
        )
        self.edit_json(MARKETPLACES[0], lambda data: data["plugins"].reverse())
        self.validate()


if __name__ == "__main__":
    unittest.main()
