#!/usr/bin/env python3
"""状態ごとの参照、画面図の同期と逆引き、失敗時の成果の保全を確かめる。"""
import base64
import html
import importlib.util
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from urllib.parse import quote
import xml.etree.ElementTree as ET
import zlib

ROOT = Path(__file__).resolve().parents[5]
SCRIPTS = ROOT / 'plugins/screen-design/internal/skeleton-figure/scripts'
sys.path.insert(0, str(SCRIPTS))


def load(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


checker = load('checker', SCRIPTS / 'check-skeleton-doc.py')
syncer = load('syncer', SCRIPTS / 'sync-flow-skeleton.py')
from skeleton_assets import data_uri


MODEL = '<mxGraphModel><root><mxCell id="0"/><mxCell id="1" parent="0"/>{cells}</root></mxGraphModel>'
BUTTON = '<mxCell id="2" value="ボタン" style="rounded=1;" vertex="1" parent="1"><mxGeometry width="80" height="30" as="geometry"/></mxCell>'
IMPORT = '<UserObject id="{id}" label="" skeleton="{source}"><mxCell style="opacity=80;" vertex="1" parent="1"><mxGeometry x="15" width="80" height="30" as="geometry"/></mxCell></UserObject>'
EDGE = '<mxCell id="edge" value="① 選ぶ" edge="1" parent="1" source="s1" target="2"><mxGeometry relative="1" as="geometry"/></mxCell>'


def mxfile(cells):
    return f'<mxfile host="drawio"><diagram id="d" name="d">{MODEL.format(cells=cells)}</diagram></mxfile>'


def compressed_mxfile(cells):
    model = MODEL.format(cells=cells)
    compressor = zlib.compressobj(wbits=-15)
    compressed = compressor.compress(quote(model).encode()) + compressor.flush()
    payload = base64.b64encode(compressed).decode()
    return f'<mxfile><diagram id="d" name="d">{payload}</diagram></mxfile>'


def svg(definition):
    content = '' if definition is None else f' content="{html.escape(definition, quote=True)}"'
    return f'<svg xmlns="http://www.w3.org/2000/svg" width="80" height="30"{content}><rect width="80" height="30"/></svg>'


class SkeletonDocumentTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory(prefix='screen-design-doc-')
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        (self.root / '画面/.assets').mkdir(parents=True)
        (self.root / '体験.assets').mkdir()
        self.screen = self.root / '画面/.assets/骨組み-一覧.drawio.svg'
        self.screen.write_text(svg(mxfile(BUTTON.replace('ボタン', '① 一覧から選ぶ'))))
        self.empty_screen = self.screen.with_name('骨組み-空.drawio.svg')
        self.empty_screen.write_text(svg(mxfile(BUTTON.replace('ボタン', '② 最初の項目を作る'))))
        self.imported = IMPORT.format(id='s1', source='../画面/.assets/骨組み-一覧.drawio.svg')
        self.flow_definition = self.root / '体験.assets/動線.drawio'
        self.flow_definition.write_text(mxfile(self.imported + BUTTON + EDGE))
        self.flow = self.root / '体験.assets/動線.drawio.svg'
        self.document = self.root / '体験.md'
        self.document.write_text('# 体験\n\n![一覧の画面](画面/.assets/骨組み-一覧.drawio.svg)\n\n![動線](体験.assets/動線.drawio.svg)\n')
        self.export()

    def export(self):
        syncer.sync(self.flow_definition)
        self.flow.write_text(svg(self.flow_definition.read_text()))

    def problems(self):
        return '\n'.join(checker.check(self.document))

    def test_passes(self):
        self.assertEqual(self.problems(), '')

    def test_missing_figure(self):
        self.document.write_text(self.document.read_text() + '\n![無い図](画面/.assets/無い.drawio.svg)\n')
        self.assertIn('図が無い', self.problems())

    def test_empty_alt(self):
        self.document.write_text(self.document.read_text().replace('![一覧の画面]', '![]'))
        self.assertIn('代替テキストが空', self.problems())

    def test_not_editable(self):
        self.screen.write_text(svg(None))
        self.export()
        self.assertIn('定義を埋め込んでいない', self.problems())

    def test_no_drawio_figure(self):
        self.document.write_text('# 体験\n\n本文だけ。\n')
        self.assertIn('一つも指していない', self.problems())

    def test_stale_flow(self):
        self.screen.write_text(self.screen.read_text().replace('一覧から選ぶ', '項目を選ぶ'))
        self.assertIn('今の中身と違う', self.problems())
        self.export()
        self.assertEqual(self.problems(), '')

    def test_checks_references_in_each_state(self):
        self.document.write_text(
            '# 一覧\n'
            '## 項目がある\n![一覧](' + self.screen.relative_to(self.root).as_posix() + ')\n\n① 一覧から選ぶ。\n'
            '## 項目がない\n![空](' + self.empty_screen.relative_to(self.root).as_posix() + ')\n\n② 最初の項目を作る。\n',
        )
        self.assertEqual(self.problems(), '')
        self.document.write_text(self.document.read_text().replace('② 最初の項目を作る。', '① 一覧から選ぶ。'))
        self.assertIn('本文の ① が、直前の図に無い', self.problems())

    def test_marker_cannot_leak_into_state_with_missing_figure(self):
        self.document.write_text(
            f'## 項目がある\n![一覧]({self.screen.relative_to(self.root)})\n① 一覧から選ぶ。\n'
            '## 項目がない\n① 一覧から選ぶ。\n',
        )
        self.assertIn('本文の ① が、直前の図に無い', self.problems())

    def test_sync_recovers_editable_svg_to_drawio(self):
        existing = self.flow_definition.read_text()
        imported = ET.fromstring(existing).find('.//UserObject')
        source_svg = svg(compressed_mxfile(ET.tostring(imported, encoding='unicode') + BUTTON + EDGE))
        self.flow.write_text(source_svg)
        self.flow_definition.unlink()
        self.screen.write_text(self.screen.read_text().replace('一覧から選ぶ', '項目を選ぶ'))

        result = self.sync_command(self.flow)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn(str(self.flow_definition), result.stdout)
        self.assertEqual(self.flow.read_text(), source_svg)
        updated = ET.parse(self.flow_definition).getroot()
        cell = updated.find('.//UserObject/mxCell')
        self.assertIn(f'image={data_uri(self.screen)};', cell.get('style'))
        self.assertIn('opacity=80;', cell.get('style'))
        self.assertEqual(cell.find('mxGeometry').get('x'), '15')
        self.assertEqual(updated.find('.//mxCell[@id="edge"]').get('source'), 's1')
        self.assertEqual(updated.find('.//mxCell[@id="edge"]').get('value'), '① 選ぶ')
        self.export()
        self.assertEqual(self.problems(), '')

    def test_sync_svg_does_not_replace_existing_drawio(self):
        before = self.flow_definition.read_bytes(), self.flow.read_bytes()
        result = self.sync_command(self.flow)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('既存の .drawio', result.stderr)
        self.assertEqual((self.flow_definition.read_bytes(), self.flow.read_bytes()), before)

    def sync_command(self, figure):
        return subprocess.run(
            [sys.executable, SCRIPTS / 'sync-flow-skeleton.py', figure], text=True, capture_output=True,
        )

    def test_missing_second_source_preserves_existing_outputs(self):
        second = IMPORT.format(id='s2', source='../画面/.assets/骨組み-空.drawio.svg')
        self.flow_definition.write_text(mxfile(self.imported + second))
        self.export()
        self.screen.write_text(self.screen.read_text().replace('一覧から選ぶ', '項目を選ぶ'))
        self.empty_screen.unlink()
        before = self.flow_definition.read_bytes(), self.flow.read_bytes(), self.document.read_bytes()

        result = self.sync_command(self.flow_definition)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('object s2 の元の図が無い', result.stderr)
        self.assertEqual((self.flow_definition.read_bytes(), self.flow.read_bytes(), self.document.read_bytes()), before)

        self.flow_definition.unlink()
        result = self.sync_command(self.flow)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('object s2 の元の図が無い', result.stderr)
        self.assertFalse(self.flow_definition.exists())
        self.assertEqual((self.flow.read_bytes(), self.document.read_bytes()), before[1:])
        self.assertEqual(set(self.flow.parent.iterdir()), {self.flow})

    def test_sync_rejects_no_import(self):
        self.flow_definition.write_text(mxfile(BUTTON))
        with self.assertRaisesRegex(ValueError, 'skeleton を持つ object が無い'):
            syncer.sync(self.flow_definition)


    def test_lists_direct_and_indirect_users_of_only_the_requested_state(self):
        another = self.root / '別の体験.md'
        another.write_text(f'[画面]({self.screen.relative_to(self.root)})\n')
        indirect = self.root / '動線だけを参照.md'
        indirect.write_text(f'![動線]({self.flow.relative_to(self.root)})\n')
        nested = self.flow.with_name('動線の例.drawio.svg')
        nested.write_text(svg(mxfile(IMPORT.format(id='s1', source=self.flow.name))))
        nested_document = self.root / '動線の例を参照.md'
        nested_document.write_text(f'![動線の例]({nested.relative_to(self.root)})\n')
        empty_flow = self.flow.with_name('空の動線.drawio.svg')
        empty_flow.write_text(svg(mxfile(IMPORT.format(id='s1', source='../画面/.assets/骨組み-空.drawio.svg'))))
        unrelated = self.root / '無関係.md'
        unrelated.write_text(
            f'![空]({self.empty_screen.relative_to(self.root)})\n![空の動線]({empty_flow.relative_to(self.root)})\n'
            f'\n```markdown\n![例]({self.screen.relative_to(self.root)})\n```\n',
        )
        output = subprocess.check_output(
            [sys.executable, SCRIPTS / 'list-skeleton-users.py', self.screen, self.root], text=True,
        )
        expected = {
            f'資料: {self.document}',
            f'資料: {another}',
            f'資料: {indirect}',
            f'資料: {nested_document}',
            f'取り込んだ図: {self.flow_definition}',
            f'取り込んだ図: {self.flow}',
            f'取り込んだ図: {nested}',
        }
        self.assertCountEqual(output.splitlines(), expected)


if __name__ == '__main__':
    unittest.main(verbosity=2)
