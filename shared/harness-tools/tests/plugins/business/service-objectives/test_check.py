#!/usr/bin/env python3
"""検査 script の正例と反例。正例を一時ディレクトリへ写し、壊した写しを拒むことを確かめる。"""

from __future__ import annotations

import json
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[6]
SKILLS = ROOT / "plugins/business/service-objectives/skills"
FIXTURES = Path(__file__).resolve().parent / "fixtures"
REQUIREMENTS = SKILLS / "discover-requirements/scripts/check.py"
QUALITY = SKILLS.parent / "scripts/document.py"
ARCHITECTURE = ROOT / "plugins/platform/cloud-architecture/skills/design-cloud-architecture/scripts/architecture.py"


class CheckTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory(prefix="service-objectives-check-")
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name).resolve()
        shutil.copytree(FIXTURES, self.root, dirs_exist_ok=True)

    def run_script(self, *arguments: str) -> subprocess.CompletedProcess[str]:
        return subprocess.run(["python3", *arguments], text=True, capture_output=True, check=False)

    def edit(self, name: str, old: str, new: str) -> None:
        path = self.root / name
        text = path.read_text(encoding="utf-8")
        self.assertIn(old, text)
        path.write_text(text.replace(old, new, 1), encoding="utf-8")

    def assert_pass(self, *arguments: str) -> None:
        result = self.run_script(*arguments)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertTrue(json.loads(result.stdout)["verified"])

    def assert_fail(self, diagnosis: str, *arguments: str) -> None:
        result = self.run_script(*arguments)
        self.assertEqual(result.returncode, 2, result.stdout)
        self.assertIn(diagnosis, result.stderr)

    def requirements(self) -> tuple[str, str]:
        return (str(REQUIREMENTS), str(self.root / "requirements-discovery.md"))

    def nfr(self) -> tuple[str, str]:
        return (str(QUALITY), str(self.root / "non-functional-requirements.md"))

    def architecture(self) -> tuple[str, str]:
        return (str(ARCHITECTURE), str(self.root / "cloud-architecture.md"))

    def test_fixtures_pass(self):
        self.assert_pass(*self.requirements())
        self.assert_pass(*self.nfr())
        self.assert_pass(*self.architecture())

    def test_packaged_architecture_example_passes(self):
        example = ARCHITECTURE.parents[1] / 'assets/examples/cloud-architecture.example.md'
        self.assert_pass(str(ARCHITECTURE), str(example))

    def test_architecture_requires_a_rendered_image(self):
        image = '![配置図](<cloud-architecture.assets/infrastructure.drawio.svg> "経路")'
        document = self.root / 'cloud-architecture.md'
        for hidden in (f'    {image}', f'\t{image}', f'<!-- 注記 -->## {image}',
                       f'1.  記法例\n\n        {image}'):
            with self.subTest(hidden=hidden):
                document.write_text(f'# 配置\n\n{hidden}\n', encoding='utf-8')
                self.assert_fail('構成図', *self.architecture())
        for visible in (f'1.  配置を見る\n\n    {image}', f'配置と経路を確かめる。\n    {image}',
                        f'`<!--` はコメントの開始記号。\n\n{image}',
                        f'`開始は\n注記 <!--` と書く。\n\n{image}'):
            with self.subTest(visible=visible):
                document.write_text(f'# 配置\n\n{visible}\n', encoding='utf-8')
                self.assert_pass(*self.architecture())

    def test_comment_is_ignored(self):
        self.edit("cloud-architecture.md", "\n![構成図", "\n<!-- 執筆指示 -->\n![構成図")
        self.assert_pass(*self.architecture())

    def test_prose_and_heading_layout_are_reviewed_by_the_reader(self):
        fixture = self.root / "cloud-architecture.md"
        diagram = next(line for line in fixture.read_text().splitlines() if line.startswith("!["))
        fixture.write_text(f"{diagram}\n\n~~~markdown\n## 見出しの例\n~~~\n", encoding="utf-8")
        self.assert_pass(*self.architecture())

    def test_missing_diagram_file(self):
        (self.root / "cloud-architecture.assets/infrastructure.drawio.svg").unlink()
        self.assert_fail("図のファイルが無い", *self.architecture())

    def test_diagram_without_definition(self):
        (self.root / "cloud-architecture.assets/infrastructure.drawio.svg").write_text("<svg/>", encoding="utf-8")
        self.assert_fail("draw.io の定義", *self.architecture())

    def test_diagram_outside_assets(self):
        shutil.copy(self.root / "cloud-architecture.assets/infrastructure.drawio.svg", self.root / "infrastructure.drawio.svg")
        self.edit("cloud-architecture.md", "](cloud-architecture.assets/infrastructure.drawio.svg)", "](infrastructure.drawio.svg)")
        self.assert_fail(".assets/ に無い", *self.architecture())

    def test_requirements_diagram_outside_assets(self):
        shutil.copy(self.root / "cloud-architecture.assets/infrastructure.drawio.svg", self.root / "flow.drawio.svg")
        self.edit("requirements-discovery.md", "## 前提にする制約", "![予約の流れ](flow.drawio.svg)\n\n## 前提にする制約")
        self.assert_fail(".assets/ に無い", *self.requirements())

    def test_remote_image_cannot_supply_the_architecture(self):
        self.edit("cloud-architecture.md", "](cloud-architecture.assets/infrastructure.drawio.svg)",
                  "](https://example.invalid/infrastructure.drawio.svg)")
        self.assert_fail("構成図", *self.architecture())

    def test_absolute_image_path_is_not_portable(self):
        image = self.root / "cloud-architecture.assets/infrastructure.drawio.svg"
        self.edit("cloud-architecture.md", "](cloud-architecture.assets/infrastructure.drawio.svg)", f"]({image})")
        self.assert_fail("相対パス", *self.architecture())

    def test_svg_comment_and_empty_definition_are_not_editable(self):
        image = self.root / "cloud-architecture.assets/infrastructure.drawio.svg"
        empty_graph = '&lt;mxfile&gt;&lt;diagram&gt;&lt;mxGraphModel&gt;&lt;root&gt;&lt;mxCell id=&quot;0&quot;/&gt;&lt;/root&gt;&lt;/mxGraphModel&gt;&lt;/diagram&gt;&lt;/mxfile&gt;'
        for svg in ('<svg><!-- mxfile --></svg>', '<svg content="&lt;mxfile/&gt;"/>', f'<svg content="{empty_graph}"/>'):
            with self.subTest(svg=svg):
                image.write_text(svg, encoding="utf-8")
                self.assert_fail("draw.io の定義", *self.architecture())

    def test_example_images_are_ignored(self):
        self.edit("requirements-discovery.md", "## 前提にする制約",
                  "````markdown\n```\n![例](missing.svg)\n```\n````\n\n## 前提にする制約")
        self.assert_pass(*self.requirements())

    def test_mermaid_is_allowed_alongside_an_editable_architecture(self):
        self.edit("cloud-architecture.md", "## 障害時の振る舞い",
                  "```mermaid\nflowchart TD\n  A --> B\n```\n\n## 障害時の振る舞い")
        self.assert_pass(*self.architecture())

    def test_alternate_spelling_and_image_link_syntax_are_accepted(self):
        self.edit("cloud-architecture.md", "# 会議室の予約サービスのインフラ構成", "# クラウド上の配置")
        self.edit("cloud-architecture.md", "](cloud-architecture.assets/infrastructure.drawio.svg)",
                  '](<cloud-architecture.assets/infrastructure.drawio.svg> "構成")')
        self.edit("cloud-architecture.md", "## この構成を選んだ理由", "## 採用根拠")
        self.assert_pass(*self.architecture())

    def test_unreadable_image_link_in_angle_brackets_is_rejected(self):
        self.edit("requirements-discovery.md", "## 前提にする制約",
                  '![図](<所在不明の 図.svg> "説明")\n\n## 前提にする制約')
        self.assert_fail("図のファイルが無い", *self.requirements())

    def test_hidden_or_fenced_architecture_does_not_supply_the_required_image(self):
        image = "![図](cloud-architecture.assets/infrastructure.drawio.svg)"
        file = self.root / "cloud-architecture.md"
        for hidden in (f"<!-- {image} -->", f"~~~markdown\n{image}\n~~~", f"`{image}`"):
            with self.subTest(hidden=hidden):
                file.write_text(f"# 構成\n\n{hidden}\n\n概要\n\n## 節\n", encoding="utf-8")
                self.assert_fail("構成図", *self.architecture())

    def test_missing_argument(self):
        self.assert_fail("usage", str(REQUIREMENTS))


if __name__ == "__main__":
    unittest.main(verbosity=1)
