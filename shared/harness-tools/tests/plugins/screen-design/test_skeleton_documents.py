#!/usr/bin/env python3
"""画面図の同期、構造検査、逆引きと、失敗時の元データ保全を確かめる。"""
import html
import importlib.util
from pathlib import Path
import subprocess
import tempfile
import sys
import unittest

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


MODEL = '<mxGraphModel><root><mxCell id="0"/><mxCell id="1" parent="0"/>{cells}</root></mxGraphModel>'
BUTTON = '<mxCell id="2" value="ボタン" style="rounded=1;" vertex="1" parent="1"><mxGeometry width="80" height="30" as="geometry"/></mxCell>'
IMPORT = '<UserObject id="s1" label="" skeleton="{source}"><mxCell style="" vertex="1" parent="1"><mxGeometry width="80" height="30" as="geometry"/></mxCell></UserObject>'


def mxfile(cells):
    return f'<mxfile host="drawio"><diagram id="d" name="d">{MODEL.format(cells=cells)}</diagram></mxfile>'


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
        self.screen.write_text(svg(mxfile(BUTTON)))
        self.flow_definition = self.root / '体験.assets/動線.drawio'
        self.flow_definition.write_text(mxfile(IMPORT.format(source='../画面/.assets/骨組み-一覧.drawio.svg')))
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

    def test_mermaid(self):
        self.document.write_text(self.document.read_text() + '\n```mermaid\ngraph TD\n```\n')
        self.assertIn('Mermaid', self.problems())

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
        self.screen.write_text(svg(mxfile(BUTTON.replace('ボタン', '送る'))))
        self.assertIn('今の中身と違う', self.problems())
        self.export()
        self.assertEqual(self.problems(), '')

    def test_sync_rejects_missing_source(self):
        self.flow_definition.write_text(mxfile(IMPORT.format(source='../画面/.assets/無い.drawio.svg')))
        before = self.flow_definition.read_text()
        with self.assertRaisesRegex(ValueError, '元の図が無い'):
            syncer.sync(self.flow_definition)
        self.assertEqual(self.flow_definition.read_text(), before)

    def test_sync_rejects_no_import(self):
        self.flow_definition.write_text(mxfile(BUTTON))
        with self.assertRaisesRegex(ValueError, 'skeleton を持つ object が無い'):
            syncer.sync(self.flow_definition)


    def test_lists_only_users_of_the_requested_figure(self):
        another = self.root / '別の体験.md'
        another.write_text(f'![画面]({self.screen.relative_to(self.root)})\n')
        unrelated = self.root / '無関係.md'
        unrelated.write_text('![別の図](画面/.assets/別.drawio.svg)\n')
        output = subprocess.check_output(
            [sys.executable, SCRIPTS / 'list-skeleton-users.py', self.screen, self.root], text=True,
        )
        expected = {
            f'資料: {self.document}',
            f'資料: {another}',
            f'取り込んだ図: {self.flow_definition}',
            f'取り込んだ図: {self.flow}',
        }
        self.assertCountEqual(output.splitlines(), expected)


if __name__ == '__main__':
    unittest.main(verbosity=2)
