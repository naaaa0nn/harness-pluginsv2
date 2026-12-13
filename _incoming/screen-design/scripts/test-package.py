#!/usr/bin/env python3
"""validate-package.py と、内部 skill の script（check-skeleton-doc.py、sync-flow-skeleton.py）が宣言した述語を一つずつ破り、拒むことを確かめる。"""
import html
import importlib.util
from pathlib import Path
import shutil
import tempfile
import sys
import unittest

ROOT = Path(__file__).resolve().parents[1]
SCRIPTS = ROOT / 'plugins/screen-design/internal/skeleton-figure/scripts'
sys.path.insert(0, str(SCRIPTS))


def load(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


validator = load('validator', ROOT / 'scripts/validate-package.py')
checker = load('checker', SCRIPTS / 'check-skeleton-doc.py')
syncer = load('syncer', SCRIPTS / 'sync-flow-skeleton.py')
ENTRY = validator.PACKAGE + '/skills/draft-ux-story/SKILL.md'

MODEL = '<mxGraphModel><root><mxCell id="0"/><mxCell id="1" parent="0"/>{cells}</root></mxGraphModel>'
BUTTON = '<mxCell id="2" value="ボタン" style="rounded=1;" vertex="1" parent="1"><mxGeometry width="80" height="30" as="geometry"/></mxCell>'
IMPORT = '<UserObject id="s1" label="" skeleton="{source}"><mxCell style="" vertex="1" parent="1"><mxGeometry width="80" height="30" as="geometry"/></mxCell></UserObject>'


def mxfile(cells):
    return f'<mxfile host="drawio"><diagram id="d" name="d">{MODEL.format(cells=cells)}</diagram></mxfile>'


def svg(definition):
    content = '' if definition is None else f' content="{html.escape(definition, quote=True)}"'
    return f'<svg xmlns="http://www.w3.org/2000/svg" width="80" height="30"{content}><rect width="80" height="30"/></svg>'


class PackageTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory(prefix='screen-design-package-')
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        for name in ('plugins', '.claude-plugin', '.agents'):
            shutil.copytree(ROOT / name, self.root / name)

    def edit(self, relative, transform):
        path = self.root / relative
        path.write_text(transform(path.read_text()))

    def reject(self, expected):
        with self.assertRaisesRegex(ValueError, expected):
            validator.validate(self.root)

    def test_real_distribution_copy(self):
        validator.validate(self.root)

    def test_description_missing(self):
        self.edit(ENTRY, lambda t: t.replace('\ndescription:', '\nsummary:', 1))
        self.reject('description missing')

    def test_shell_block(self):
        self.edit(ENTRY, lambda t: t + '\n```bash\necho hello\n```\n')
        self.reject('shell block')

    def test_missing_script(self):
        self.edit(ENTRY, lambda t: t + '\n`python3 scripts/missing.py` を実行する。\n')
        self.reject('script missing')

    def test_sibling_path(self):
        self.edit(ENTRY, lambda t: t + '\n../draft-screen-skeleton と internal/skeleton-figure/scripts を読む。\n')
        self.reject('ほかの skill')

    def test_broken_link(self):
        self.edit(ENTRY, lambda t: t + '\n[欠けた資料](references/missing.md)\n')
        self.reject('link missing')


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


if __name__ == '__main__':
    unittest.main(verbosity=2)
