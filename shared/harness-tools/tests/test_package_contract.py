#!/usr/bin/env python3
"""両 marketplace に共通する、配布前の故障と正しい参照の境界を検査する。"""
import json
from pathlib import Path
import shutil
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
        self.write_json(".agents/rules/plugin-categories.json", {"categories": ["structure", "work"]})
        packages = {"one": "plugins/structure/one", "two": "plugins/work/two"}
        for name, package in packages.items():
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
            for name, package in packages.items():
                source = f"./{package}"
                if path.startswith(".agents"):
                    source = {"source": "local", "path": source}
                entries.append({"name": name, "version": "1.0.0", "source": source})
            self.write_json(path, {"name": "fixture", "plugins": entries})
        self.entry = "plugins/structure/one/skills/one/SKILL.md"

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

    def test_both_catalogs_cover_packages_in_multiple_categories(self):
        self.edit_json(MARKETPLACES[1], lambda data: data["plugins"].reverse())
        self.validate()

    def test_registration_missing_from_both_catalogs(self):
        for path in MARKETPLACES:
            self.edit_json(path, lambda data: data["plugins"].pop())
        self.validate("登録漏れ=['./plugins/work/two']")

    def test_registration_missing_from_one_catalog(self):
        for path in MARKETPLACES:
            with self.subTest(marketplace=path):
                original = (self.root / path).read_text()
                self.edit_json(path, lambda data: data["plugins"].pop())
                self.validate("marketplace の名前・版・配布元が一致しない")
                self.write(path, original)

    def test_deleted_package_still_registered_in_both_catalogs(self):
        shutil.rmtree(self.root / "plugins/work/two")
        self.validate("存在しない配布元=['./plugins/work/two']")
        for path in MARKETPLACES:
            self.edit_json(path, lambda data: data["plugins"].pop())
        self.validate()

    def test_registered_source_must_be_a_directory(self):
        shutil.rmtree(self.root / "plugins/work/two")
        self.write("plugins/work/two", "file at a package path\n")
        self.validate("存在しない配布元=['./plugins/work/two']")

    def test_unregistered_package_directly_under_plugins_is_rejected(self):
        shutil.copytree(self.root / "plugins/work/two", self.root / "plugins/two")
        self.validate("配布契約にある分類の直下に plugin を置く")

    def test_unregistered_package_in_unknown_category_is_rejected(self):
        shutil.copytree(self.root / "plugins/work/two", self.root / "plugins/unknown/two")
        self.validate("配布契約にある分類の直下に plugin を置く")

    def test_catalogs_cannot_register_a_package_outside_categories(self):
        for source in ("./plugins/two", "./plugins/unknown/two"):
            with self.subTest(source=source):
                self.edit_json(MARKETPLACES[0], lambda data: data["plugins"][1].update(source=source))
                self.edit_json(MARKETPLACES[1], lambda data: data["plugins"][1]["source"].update(path=source))
                self.validate("source は ./plugins/<許可された分類>/<package>")

    def test_category_cannot_have_a_manifest(self):
        self.write_json("plugins/structure/.codex-plugin/plugin.json", {"name": "design"})
        self.validate("配布ディレクトリの外に manifest を置かない")

    def test_duplicate_registration(self):
        self.edit_json(MARKETPLACES[0], lambda data: data["plugins"].append(data["plugins"][0]))
        self.validate("重複")

    def test_dangling_markdown_link(self):
        self.append("[資料](references/missing.md)\n")
        self.validate("リンク先が存在しない")

    def test_indented_code_does_not_link_to_missing_assets(self):
        self.append("コードの例。\n\n"
                    "    100. [資料](missing.md) ![図](missing.svg)\n"
                    "\n\t[資料](also-missing.md)\n")
        self.validate()

    def test_links_after_inline_comment_delimiter_are_checked(self):
        self.append("コメント開始は ``例 ` <!--`` と書く。\n\n[資料](missing.md)\n")
        self.validate("リンク先が存在しない")
        self.write("plugins/structure/one/skills/one/missing.md", "# 資料\n")
        self.validate()

    def test_multiline_inline_code_ignores_comment_delimiter_and_link_example(self):
        self.append("記号の例は ``例\n記号 <!-- [資料](code-example.md)`` と書く。\n\n"
                    "[資料](missing.md)\n")
        self.validate("missing.md")
        self.write("plugins/structure/one/skills/one/missing.md", "# 資料\n")
        self.validate()

    def test_comment_cannot_create_reference_definition(self):
        self.append("<!-- 例 -->[資料]: missing.md\n\n<!-- 例\n-->[図]: missing.svg\n")
        self.validate()

    def test_comment_block_cannot_create_heading_with_link(self):
        self.append("<!-- 例 -->## [資料](missing.md)\n\n<!-- 例\n-->## ![図](missing.svg)\n")
        self.validate()

    def test_list_and_paragraph_continuation_links_and_images_are_checked(self):
        for introduction, indent in (("100. 資料の一覧\n\n", "     "), ("資料の一覧\n", "    ")):
            for reference in ("[資料](missing.md)", "![図](missing.svg)"):
                with self.subTest(introduction=introduction, reference=reference):
                    self.write(self.entry, "---\nname: one\ndescription: Skill\n---\n\n"
                               + introduction + indent + reference + "\n")
                    self.validate("リンク先が存在しない")
        self.write("plugins/structure/one/skills/one/missing.svg", "<svg/>\n")
        self.validate()

    def test_manifest_version_mismatch(self):
        self.edit_json("plugins/structure/one/.codex-plugin/plugin.json", lambda data: data.update(version="2.0.0"))
        self.validate("manifest（名前・version・skills・metadata.harness）が一致しない")

    def test_distributed_license_matches_repository_license(self):
        self.write("plugins/structure/one/LICENSE", "different license\n")
        self.validate("ルートのライセンス本文と一致しない")

    def test_dangling_documented_script(self):
        self.append("```bash\npython3 scripts/missing.py\n```\n")
        self.validate("実行先が存在しない")

    def internal_skill(self):
        self.write("plugins/structure/one/internal/judge/SKILL.md", "---\nname: judge\ndescription: Skill\n---\n")
        for runtime in ("claude", "codex"):
            self.edit_json(f"plugins/structure/one/.{runtime}-plugin/plugin.json",
                           lambda data: data["metadata"]["harness"].update(internalPlugins={"judge": "./internal/judge"}))

    def test_internal_skill_identifier_requires_local_link(self):
        self.internal_skill()
        self.append("判断は `judge` を読む。\n")
        self.validate("内部入口へのリンクが必要")

    def test_internal_skill_identifier_links_to_its_entry(self):
        self.internal_skill()
        self.append("判断は [`judge`](../../internal/judge/SKILL.md) を読む。\n")
        self.validate()

    def test_internal_skill_identifier_link_cannot_point_elsewhere(self):
        self.internal_skill()
        self.append("判断は [`judge`](SKILL.md) を読む。\n")
        self.validate("内部入口へのリンクが必要")

    def test_internal_skill_can_use_reference_style_markdown_link(self):
        self.internal_skill()
        self.append("`judge` の[判断][internal]を使う。\n\n"
                    "[internal]: ../../internal/judge/SKILL.md\n")
        self.validate()

    def test_unused_reference_definition_does_not_make_internal_skill_reachable(self):
        self.internal_skill()
        self.append("`judge` を使う。\n\n"
                    "[internal]: ../../internal/judge/SKILL.md\n")
        self.validate("内部入口へのリンクが必要")

    def test_image_does_not_make_internal_skill_reachable(self):
        self.internal_skill()
        self.append("`judge` を使う。\n"
                    "![資料](../../internal/judge/SKILL.md)\n"
                    "![図][internal]\n\n[internal]: ../../internal/judge/SKILL.md\n")
        self.validate("内部入口へのリンクが必要")

    def test_internal_skill_link_with_missing_destination_is_rejected(self):
        self.internal_skill()
        self.append("判断は [`judge`](../../internal/judge/missing.md) に従う。\n")
        self.validate("リンク先が存在しない")

    def test_internal_skill_example_and_comment_are_not_references(self):
        self.internal_skill()
        self.append("judge は英単語である。\n<!-- 説明の例 `judge` -->\n"
                    "```markdown\n`judge`\n```\n")
        self.validate()

    def test_positive_references_and_examples(self):
        self.write("plugins/structure/one/skills/one/references/補足.md", "# 補足\n")
        self.write("plugins/structure/one/skills/one/scripts/check.py", "pass\n")
        self.append(
            "[`補足`](references/補足.md)\n"
            "[外部](https://example.org/)\n"
            "判断は two が持つ。\n"
            "````markdown\n[成果物の見本](example.md)\n```gherkin\nGiven: example\n```\n````\n"
            "```bash\npython3 scripts/check.py\n```\n"
        )
        self.edit_json(MARKETPLACES[0], lambda data: data["plugins"].reverse())
        self.validate()

    def bdd_writer(self):
        """見本を内部 skill に置く配布物。見本の到達性は公開入口から確かめる。"""
        name = "bdd-discovery-and-formulation"
        package = f"plugins/structure/{name}"
        skill = f"{package}/skills/write-test"
        self.write(f"{package}/LICENSE", "fixture license\n")
        for runtime, catalog in zip(("claude", "codex"), MARKETPLACES):
            source = f"./{package}"
            manifest = {
                "name": name,
                "version": "1.0.0",
                "skills": ["./skills/write-test"],
                "metadata": {"harness": {"marketplace": "fixture",
                                         "internalPlugins": {"knowledge": "./internal/knowledge"}}},
                "interface": {"capabilities": ["Skills"]},
            }
            self.write_json(f"{package}/.{runtime}-plugin/plugin.json", manifest)
            if runtime == "codex":
                source = {"source": "local", "path": source}
            self.edit_json(catalog, lambda data: data["plugins"].append({
                "name": name, "version": "1.0.0", "source": source,
            }))
        self.write(f"{package}/internal/knowledge/SKILL.md",
                   "---\nname: knowledge\ndescription: 共通の判断\n---\n")
        self.entry = f"{skill}/SKILL.md"
        self.write(self.entry, "---\nname: write-test\ndescription: Skill\n---\n")
        return f"{package}/internal/knowledge/examples/write-test"

    def test_bdd_writer_reaches_example_inputs_and_images(self):
        skill = self.bdd_writer()
        self.write(f"{skill}/complete.md",
                   "[根拠](agreement.md)\n![図][image]\n\n[image]: .assets/diagram.svg\n")
        self.write(f"{skill}/agreement.md", "# 根拠\n")
        self.write(f"{skill}/.assets/diagram.svg", "<svg/>\n")
        self.append("## 完成した資料\n\n[参照資料][sample]\n\n[sample]: ../../internal/knowledge/examples/write-test/complete.md\n")
        self.validate()
        self.write(f"{skill}/.assets/unlinked.svg", "<svg/>\n")
        self.validate("から辿れる参照が無い")

    def test_bdd_writer_rejects_example_without_readable_link(self):
        skill = self.bdd_writer()
        self.write(f"{skill}/orphan.md", "# 見本\n")
        self.append(
            "[ディレクトリ](../../internal/knowledge/examples/write-test/)\n"
            "<!-- [見本](../../internal/knowledge/examples/write-test/orphan.md) -->\n"
            "```markdown\n[見本](../../internal/knowledge/examples/write-test/orphan.md)\n```\n"
            "\n[example]: ../../internal/knowledge/examples/write-test/orphan.md\n"
        )
        self.validate("から辿れる参照が無い")


if __name__ == "__main__":
    unittest.main()
