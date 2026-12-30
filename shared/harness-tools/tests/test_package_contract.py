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
        packages = {"one": "plugins/product-development/one", "two": "plugins/foundations/two"}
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
        self.entry = "plugins/product-development/one/skills/one/SKILL.md"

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

    def validate(self, expected=None, *, options=()):
        result = subprocess.run([sys.executable, str(VALIDATOR), str(self.root), *options], text=True, capture_output=True)
        if expected is None:
            self.assertEqual(result.returncode, 0, result.stderr)
        else:
            self.assertEqual(result.returncode, 1, result.stderr)
            self.assertIn(expected, result.stderr)
        return result

    def test_both_catalogs_cover_multiple_packages(self):
        self.edit_json(MARKETPLACES[1], lambda data: data["plugins"].reverse())
        self.validate()

    def test_registration_missing_from_both_catalogs(self):
        for path in MARKETPLACES:
            self.edit_json(path, lambda data: data["plugins"].pop())
        self.validate("登録漏れ=['./plugins/foundations/two']")

    def test_registration_missing_from_one_catalog(self):
        for path in MARKETPLACES:
            with self.subTest(marketplace=path):
                original = (self.root / path).read_text()
                self.edit_json(path, lambda data: data["plugins"].pop())
                self.validate("marketplace の名前・version・配布元が一致しない")
                self.write(path, original)

    def test_deleted_package_still_registered_in_both_catalogs(self):
        shutil.rmtree(self.root / "plugins/foundations/two")
        self.validate("存在しない配布元=['./plugins/foundations/two']")
        for path in MARKETPLACES:
            self.edit_json(path, lambda data: data["plugins"].pop())
        self.validate()

    def test_registered_source_must_be_a_directory(self):
        shutil.rmtree(self.root / "plugins/foundations/two")
        self.write("plugins/foundations/two", "file at a package path\n")
        self.validate("存在しない配布元=['./plugins/foundations/two']")

    def test_unregistered_package_is_rejected(self):
        for category in ("product-development", "foundations"):
            with self.subTest(category=category):
                package = self.root / "plugins" / category / "three"
                shutil.copytree(self.root / "plugins/foundations/two", package)
                self.validate(f"登録漏れ=['./plugins/{category}/three']")
                shutil.rmtree(package)

    def test_only_the_two_categories_and_shared_knowledge_sit_under_plugins(self):
        self.write("plugins/shared-knowledge/topic/SKILL.md", "知識\n")
        self.validate()
        for target in ("plugins/three", "plugins/group/three"):
            with self.subTest(target=target):
                shutil.copytree(self.root / "plugins/foundations/two", self.root / target)
                self.validate("plugins/ の直下に置けるのは product-development、foundations、shared-knowledge だけ")
                shutil.rmtree(self.root / "plugins" / Path(target).parts[1])
        self.validate()

    def test_nested_package_is_rejected(self):
        shutil.copytree(self.root / "plugins/foundations/two", self.root / "plugins/foundations/group/two")
        self.validate("登録漏れ=['./plugins/foundations/group']")

    def test_catalogs_register_only_packages_directly_under_a_category(self):
        originals = {path: (self.root / path).read_text() for path in MARKETPLACES}
        for source in ("./plugins/two", "./plugins/group/two", "./plugins/foundations/group/two"):
            with self.subTest(source=source):
                shutil.copytree(self.root / "plugins/foundations/two", self.root / source)
                self.edit_json(MARKETPLACES[0], lambda data: data["plugins"][1].update(source=source))
                self.edit_json(MARKETPLACES[1], lambda data: data["plugins"][1]["source"].update(path=source))
                self.validate("source は ./plugins/<product-development か foundations>/<plugin名>")
                shutil.rmtree(self.root / Path(source).parent if "group" in source else self.root / source)
                for path, text in originals.items():
                    self.write(path, text)
        self.validate()

    def test_directories_outside_packages_cannot_have_a_manifest(self):
        for directory in ("plugins", "plugins/product-development", "plugins/foundations", "plugins/shared-knowledge"):
            with self.subTest(directory=directory):
                self.write_json(f"{directory}/.codex-plugin/plugin.json", {"name": "design"})
                self.validate("配布ディレクトリの外に manifest を置かない")
                shutil.rmtree(self.root / directory / ".codex-plugin")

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
        self.write("plugins/product-development/one/skills/one/missing.md", "# 資料\n")
        self.validate()

    def test_multiline_inline_code_ignores_comment_delimiter_and_link_example(self):
        self.append("記号の例は ``例\n記号 <!-- [資料](code-example.md)`` と書く。\n\n"
                    "[資料](missing.md)\n")
        self.validate("missing.md")
        self.write("plugins/product-development/one/skills/one/missing.md", "# 資料\n")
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
        self.write("plugins/product-development/one/skills/one/missing.svg", "<svg/>\n")
        self.validate()

    def test_manifest_version_mismatch(self):
        self.edit_json("plugins/product-development/one/.codex-plugin/plugin.json", lambda data: data.update(version="2.0.0"))
        self.validate("manifest（名前・version・skills・metadata.harness）が一致しない")

    def test_distributed_license_matches_repository_license(self):
        self.write("plugins/product-development/one/LICENSE", "different license\n")
        self.validate("ルートのライセンス本文と一致しない")

    def test_dangling_documented_script(self):
        self.append("```bash\npython3 scripts/missing.py\n```\n")
        self.validate("実行先が存在しない")

    def internal_skill(self):
        self.write("plugins/product-development/one/internal/judge/SKILL.md", "---\nname: judge\ndescription: Skill\n---\n")
        for runtime in ("claude", "codex"):
            self.edit_json(f"plugins/product-development/one/.{runtime}-plugin/plugin.json",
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
        self.write("plugins/product-development/one/skills/one/references/補足.md", "# 補足\n")
        self.write("plugins/product-development/one/skills/one/scripts/check.py", "pass\n")
        self.append(
            "[`補足`](references/補足.md)\n"
            "[外部](https://example.org/)\n"
            "判断は two が持つ。\n"
            "````markdown\n[成果物の見本](example.md)\n```gherkin\nGiven: example\n```\n````\n"
            "```bash\npython3 scripts/check.py\n```\n"
        )
        self.edit_json(MARKETPLACES[0], lambda data: data["plugins"].reverse())
        self.validate()

    def test_knowledge_placement_counts_only_direct_public_callers_per_part(self):
        self.internal_skill()
        self.write_json("plugins/shared-knowledge/distribution.json", {})
        self.write("plugins/product-development/one/skills/another/SKILL.md",
                   "---\nname: another\ndescription: Skill\n---\n\n[入口](../one/SKILL.md)\n")
        for runtime in ("claude", "codex"):
            self.edit_json(f"plugins/product-development/one/.{runtime}-plugin/plugin.json",
                           lambda data: data["skills"].append("./skills/another"))
        self.write("plugins/product-development/one/skills/another/references/照合.md",
                   "# 照合\n\n[補足](../../../internal/judge/references/詳細.md)\n")
        self.append("\n[判断][judge-ref]\n\n[judge-ref]: ../../internal/judge/SKILL.md\n")
        self.write("plugins/product-development/one/internal/judge/SKILL.md",
                   "---\nname: judge\ndescription: Skill\n---\n\n[補足](references/詳細.md#補足)\n"
                   "\n`python3 scripts/run.py` で確かめる。\n")
        self.write("plugins/product-development/one/internal/judge/scripts/run.py", "import helper\n")
        self.write("plugins/product-development/one/internal/judge/scripts/helper.py", "pass\n")
        self.write("plugins/product-development/one/internal/judge/references/詳細.md",
                   "# 補足\n\n![図](<図 1.svg>)\n\n[判断](../SKILL.md)\n")
        self.write("plugins/product-development/one/internal/judge/references/図 1.svg", "<svg/>\n")
        self.validate("知識の配置: 2 件が不合格", options=("--check-knowledge-placement",))
        second_entry = "plugins/product-development/one/skills/another/SKILL.md"
        self.write("plugins/product-development/one/README.md", "[照合](skills/another/references/照合.md)\n")
        self.write(second_entry, (self.root / second_entry).read_text() + "[案内](../../README.md)\n"
                   "[図](<../../internal/judge/references/図 1.svg>)\n"
                   "![埋め込んだ図](<../../internal/judge/references/図 1.svg>)\n")
        self.write("plugins/product-development/one/skills/another/references/添付.svg", "<svg/>\n")
        self.validate("知識の配置: 1 件が不合格", options=("--check-knowledge-placement",))
        self.write(second_entry, (self.root / second_entry).read_text() + "[照合](references/照合.md)\n")
        self.validate(options=("--check-knowledge-placement",))
        self.append("\n[照合](../another/references/照合.md)\n")
        self.validate("別の skill の内部ファイルを参照")

    def test_internal_part_can_link_to_public_entry_but_not_its_references(self):
        self.internal_skill()
        judge = "plugins/product-development/one/internal/judge/SKILL.md"
        body = (self.root / judge).read_text()
        self.write(judge, body + "\n[判断の持ち主](../../skills/one/SKILL.md)\n")
        self.validate()

        self.write("plugins/product-development/one/skills/one/references/detail.md", "# 詳細\n")
        self.write(judge, body + "\n[判断の資料](../../skills/one/references/detail.md)\n")
        self.validate("別の skill の内部ファイルを参照")

    def test_knowledge_placement_only_follows_actual_links_from_public_skills(self):
        self.internal_skill()
        self.write_json("plugins/shared-knowledge/distribution.json", {})
        self.write(self.entry,
                   '---\nname: one\ndescription: "[メタデータ](references/orphan.md)"\n---\n')
        self.append("\n[判断](../../internal/judge/SKILL.md)\n"
                    "[判断の再掲](../../internal/judge/SKILL.md#判断)\n"
                    "[使わない定義]: references/orphan.md\n\n"
                    "<!-- [隠す](references/orphan.md) -->\n\n"
                    "```md\n[例](references/orphan.md)\n```\n")
        self.write("plugins/product-development/one/skills/one/references/orphan.md", "[別](../../one/references/also-orphan.md)\n")
        self.write("plugins/product-development/one/skills/one/references/also-orphan.md", "[最初](orphan.md)\n")
        self.write("plugins/product-development/one/internal/judge/references/orphan.md", "# 補足\n")
        self.validate()
        result = self.validate("知識の配置: 4 件が不合格", options=("--check-knowledge-placement",))
        for file in ("skills/one/references/orphan.md", "skills/one/references/also-orphan.md",
                     "internal/judge/references/orphan.md"):
            self.assertIn(f"{self.root / 'plugins/product-development/one' / file}: 公開 skill からたどれるリンクが無い", result.stderr)
        self.assertIn(f"{self.root / 'plugins/product-development/one/internal/judge'}: 直接参照する公開 skill が一つだけ", result.stderr)

    def test_internal_dependencies_do_not_add_public_callers(self):
        self.internal_skill()
        self.write_json("plugins/shared-knowledge/distribution.json", {})
        self.append("\n[判断](../../internal/judge/SKILL.md)\n")
        judge = "plugins/product-development/one/internal/judge/SKILL.md"
        support = "plugins/product-development/one/internal/support/SKILL.md"
        self.write(judge, (self.root / judge).read_text() + "\n[補助](../support/SKILL.md)\n")
        self.write(support, "---\nname: support\ndescription: Skill\n---\n")
        for runtime in ("claude", "codex"):
            self.edit_json(f"plugins/product-development/one/.{runtime}-plugin/plugin.json", lambda data:
                           data["metadata"]["harness"]["internalPlugins"].update(support="./internal/support"))
        options = ("--check-knowledge-placement",)
        result = self.validate("知識の配置: 1 件が不合格", options=options)
        self.assertIn(f"{(self.root / judge).parent}: 直接参照する公開 skill が一つだけ", result.stderr)

        # 循環する参照だけでは、用途が増えない。
        self.write(support, (self.root / support).read_text() + "\n[判断](../judge/SKILL.md)\n")
        self.validate("知識の配置: 1 件が不合格", options=options)

        # 各部品に直接届き、別々に呼び出せるときは内部依存を認める。
        self.append("\n[補助](../../internal/support/SKILL.md)\n")
        self.validate(options=options)

    def test_validates_only_selected_package_bodies(self):
        self.write("plugins/foundations/two/skills/two/SKILL.md", "missing frontmatter")
        self.validate("閉じた frontmatter が無い")
        self.validate(options=("--plugin", "one"))
        self.append("\n`two` を使う。\n")
        self.validate("ほかの plugin を名前で指す", options=("--plugin", "one"))

    def test_knowledge_placement_shared_copy_can_have_one_public_skill(self):
        self.internal_skill()
        self.append("\n[判断](../../internal/judge/SKILL.md)\n")
        judge = (self.root / "plugins/product-development/one/internal/judge/SKILL.md").read_text()
        self.write_json("plugins/shared-knowledge/distribution.json", {"judge": ["one", "two"]})
        self.write("plugins/shared-knowledge/judge/SKILL.md", judge)
        self.write("plugins/foundations/two/internal/judge/SKILL.md", judge)
        self.write("plugins/foundations/two/skills/two/SKILL.md",
                   "---\nname: two\ndescription: Skill\n---\n\n[判断](../../internal/judge/SKILL.md)\n")
        for runtime in ("claude", "codex"):
            self.edit_json(f"plugins/foundations/two/.{runtime}-plugin/plugin.json",
                           lambda data: data["metadata"]["harness"].update(internalPlugins={"judge": "./internal/judge"}))
        self.validate(options=("--check-knowledge-placement",))
        self.write("plugins/product-development/one/internal/judge/references/dead.md", "# 補足\n")
        self.validate("知識の配置: 1 件が不合格", options=("--check-knowledge-placement",))

    def test_knowledge_placement_leaves_runtime_hooks_to_their_manifests(self):
        self.write_json("plugins/shared-knowledge/distribution.json", {})
        hook = "plugins/product-development/one/internal/handler"
        for runtime in ("claude", "codex"):
            self.edit_json(f"plugins/product-development/one/.{runtime}-plugin/plugin.json",
                           lambda data: data["metadata"]["harness"].update(internalPlugins={"handler": "./internal/handler"}))
            self.write_json(f"{hook}/.{runtime}-plugin/plugin.json",
                            {"name": "handler", "version": "1.0.0", "hooks": "./hooks/hooks.json"})
        self.write_json(f"{hook}/hooks/hooks.json",
                        {"hooks": {"PostToolUse": [{"hooks": [{
                            "type": "command", "command": 'python3 "$CLAUDE_PLUGIN_ROOT/scripts/handler.py"',
                        }]}]}})
        self.write(f"{hook}/scripts/handler.py", "pass\n")
        self.validate(options=("--check-knowledge-placement",))

    def test_body_does_not_name_another_plugin(self):
        original = (self.root / self.entry).read_text()
        for line in ("`two` を使う。", "two plugin を使う。", "`two` plugin を使う。", "twoプラグインを使う。"):
            with self.subTest(line=line):
                self.write(self.entry, original + line + "\n")
                self.validate(f"{self.entry}:5: ")
        self.write(self.entry, original)
        for path in ("assets/templates/資料.md", "references/README.md", "scripts/check.py"):
            with self.subTest(path=path):
                target = f"plugins/product-development/one/skills/one/{path}"
                self.write(target, "# `two` に渡す\n")
                self.validate(f"{target}:1: `two`")
                (self.root / target).unlink()

    def test_plugin_test_does_not_read_another_plugin(self):
        target = "shared/harness-tools/tests/plugins/one/test_one.py"
        for path in ('ROOT / "plugins/foundations/two/skills"', 'ROOT / "plugins" / "foundations" / "two"', 'ROOT / "plugins" / "two"'):
            with self.subTest(path=path):
                self.write(target, path + "\n")
                self.validate(f"{target}:1: plugins")
        self.write(target, 'ROOT / "plugins/product-development/one/skills"\nROOT / "plugins/shared-knowledge"\ntwo = 2\n')
        self.validate()

    def test_hyphenated_plugin_and_entry_names_are_references_without_marks(self):
        self.bdd_writer()
        self.entry = "plugins/product-development/one/skills/one/SKILL.md"
        original = (self.root / self.entry).read_text()
        for name in ("business-core", "write-test"):
            with self.subTest(name=name):
                self.write(self.entry, original + f"続きは{name}に任せる。\n")
                self.validate(f"{self.entry}:5: {name}")
        self.write(self.entry, original + "my-business-core と write-tests は別の名前である。\n")
        self.validate()

    def test_entry_name_shared_by_two_plugins_points_to_its_own(self):
        for package in ("product-development/one", "foundations/two"):
            for runtime in ("claude", "codex"):
                self.edit_json(f"plugins/{package}/.{runtime}-plugin/plugin.json",
                               lambda data: data["skills"].append("./skills/run-check"))
            self.write(f"plugins/{package}/skills/run-check/SKILL.md",
                       "---\nname: run-check\ndescription: Skill\n---\n")
        self.append("`run-check` を使う。\n")
        self.validate()

    def test_readme_and_own_names_are_not_foreign_references(self):
        self.write("plugins/product-development/one/README.md", "`two` plugin と組み合わせる。\n")
        self.append("`one` plugin の `one` を使う。two と network は英単語である。\n")
        self.validate()

    def test_worked_examples_do_not_name_another_plugin(self):
        for runtime in ("claude", "codex"):
            self.edit_json(f"plugins/product-development/one/.{runtime}-plugin/plugin.json",
                           lambda data: data["metadata"]["harness"].update(
                               internalPlugins={"worked-examples": "./internal/worked-examples"}))
        self.write("plugins/product-development/one/internal/worked-examples/SKILL.md",
                   "---\nname: worked-examples\ndescription: 見本\n---\n")
        target = "plugins/product-development/one/internal/worked-examples/examples/資料.md"
        self.write(target, "`two` に渡す。\n")
        self.validate(f"{target}:1: `two`")

    def bdd_writer(self):
        """見本を内部 skill に置く配布物。見本の到達性は公開入口から確かめる。"""
        name = "business-core"
        package = f"plugins/product-development/{name}"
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
        self.validate("からたどれる参照が無い")

    def test_bdd_writer_rejects_example_without_readable_link(self):
        skill = self.bdd_writer()
        self.write(f"{skill}/orphan.md", "# 見本\n")
        self.append(
            "[ディレクトリ](../../internal/knowledge/examples/write-test/)\n"
            "<!-- [見本](../../internal/knowledge/examples/write-test/orphan.md) -->\n"
            "```markdown\n[見本](../../internal/knowledge/examples/write-test/orphan.md)\n```\n"
            "\n[example]: ../../internal/knowledge/examples/write-test/orphan.md\n"
        )
        self.validate("からたどれる参照が無い")


if __name__ == "__main__":
    unittest.main()
