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
SCRIPTS = ROOT / 'plugins/product-development/user-experience/internal/wireframe-figure/scripts'
sys.path.insert(0, str(SCRIPTS))


def load(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


checker = load('checker', SCRIPTS / 'check-wireframe-doc.py')
syncer = load('syncer', SCRIPTS / 'sync-flow-wireframe.py')
from wireframe_assets import data_uri


MODEL = '<mxGraphModel><root><mxCell id="0"/><mxCell id="1" parent="0"/>{cells}</root></mxGraphModel>'
BUTTON = '<mxCell id="2" value="ボタン" style="rounded=1;" vertex="1" parent="1"><mxGeometry width="80" height="30" as="geometry"/></mxCell>'
IMPORT = '<UserObject id="{id}" label="" wireframe="{source}"><mxCell style="opacity=80;" vertex="1" parent="1"><mxGeometry x="15" width="80" height="30" as="geometry"/></mxCell></UserObject>'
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


class WireframeDocumentTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory(prefix='user-experience-doc-')
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name).resolve()
        (self.root / '画面/.assets').mkdir(parents=True)
        (self.root / '体験.assets').mkdir()
        self.screen = self.root / '画面/.assets/ワイヤーフレーム-一覧.drawio.svg'
        self.screen.write_text(svg(mxfile(BUTTON.replace('ボタン', '① 一覧から選ぶ'))))
        self.empty_screen = self.screen.with_name('ワイヤーフレーム-空.drawio.svg')
        self.empty_screen.write_text(svg(mxfile(BUTTON.replace('ボタン', '② 最初の項目を作る'))))
        self.imported = IMPORT.format(id='s1', source='../画面/.assets/ワイヤーフレーム-一覧.drawio.svg')
        self.flow_definition = self.root / '体験.assets/動線.drawio'
        self.flow_definition.write_text(mxfile(self.imported + BUTTON + EDGE))
        self.flow = self.root / '体験.assets/動線.drawio.svg'
        self.document = self.root / '体験.md'
        self.document.write_text('# 体験\n\n![一覧の画面](画面/.assets/ワイヤーフレーム-一覧.drawio.svg)\n\n![動線](体験.assets/動線.drawio.svg)\n')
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

    def test_only_the_last_figure_supplies_markers(self):
        figures = (f'![一覧]({self.screen.relative_to(self.root)})\n\n'
                   f'![空](<{self.empty_screen.relative_to(self.root)}> "空の状態")\n')
        self.document.write_text(figures + '\n① 一覧から選ぶ。\n')
        self.assertIn('本文の ① が、直前の図に無い', self.problems())
        self.document.write_text(figures + '\n② 最初の項目を作る。\n')
        self.assertEqual(self.problems(), '')

    def test_markers_follow_each_figure_in_source_order(self):
        self.document.write_text(
            f'![一覧]({self.screen.relative_to(self.root)}) ① 一覧を見る。 '
            f'![空]({self.empty_screen.relative_to(self.root)}) ② 最初の項目を作る。\n'
        )
        self.assertEqual(self.problems(), '')

    def test_existing_ux_image_requires_alt(self):
        image = self.root / '既存画面.svg'
        image.write_text(svg(None))
        self.document.write_text(f'![]({image.name})\n')
        problems = checker.check(self.document, ux=True)
        self.assertIn('代替テキストが空', '\n'.join(problems))

    def test_marker_comparison_requires_an_editable_figure(self):
        image = self.root / '既存画面.svg'
        image.write_text(svg(None))
        figure = f'![一覧]({self.screen.relative_to(self.root)})\n\n'
        self.document.write_text(figure + f'![既存の画面](<{image.name}> "現行")\n\n② 項目を選ぶ。\n')
        self.assertEqual(checker.check(self.document, ux=True), [])
        self.document.write_text(self.document.read_text() + '\n## 別の状態\n\n② 項目を選ぶ。\n')
        problems = checker.check(self.document, ux=True)
        self.assertEqual(len(problems), 1, problems)
        self.assertIn('本文の ② が、直前の図に無い', problems[0])

    def test_markers_in_rendered_prose_refer_to_the_figure(self):
        figure = f'![一覧]({self.screen.relative_to(self.root)})'
        for body in ('\n    ② ![図](missing.svg)', '\n\t② ![図](missing.svg)',
                     '\n1.  記法例\n\n        ② ![図](missing.svg)',
                     '\n<!-- 注記 -->## ② ![図](missing.svg)\n① 一覧を見る。',
                     '\n#<!-- 注記 --> 状態名ではない\n① 一覧を見る。'):
            with self.subTest(body=body):
                self.document.write_text(f'{figure}\n{body}\n')
                self.assertEqual(self.problems(), '')
        for body in ('1.  操作を確認する。\n\n    ② を選ぶ。', '操作を確認する。\n    ② を選ぶ。',
                     '`<!--` を記入する。\n\n② を選ぶ。', '`開始は\n注記 <!--` と書く。\n\n② を選ぶ。'):
            with self.subTest(body=body):
                self.document.write_text(f'{figure}\n\n{body}\n')
                self.assertIn('本文の ② が、直前の図に無い', self.problems())

    def test_uneditable_source_is_rejected_without_changing_outputs(self):
        for content in (None, '<mxfile/>', mxfile(''), '<mxfile><diagram><mxGraphModel/></diagram></mxfile>'):
            with self.subTest(content=content):
                self.screen.write_text(svg(content))
                before = self.flow_definition.read_bytes(), self.flow.read_bytes()
                result = self.sync_command(self.flow_definition)
                self.assertEqual(result.returncode, 1, result.stdout)
                self.assertIn(str(self.screen), result.stderr)
                self.assertEqual((self.flow_definition.read_bytes(), self.flow.read_bytes()), before)
                self.assertIn('draw.io の定義', self.problems())

    def test_empty_definition_in_direct_reference(self):
        self.screen.write_text(svg('<mxfile/>'))
        self.document.write_text(f'![一覧]({self.screen.relative_to(self.root)})\n')
        self.assertIn('draw.io の定義', self.problems())

    def test_hidden_markers_and_links_are_ignored(self):
        self.document.write_text(
            f'![一覧]({self.screen.relative_to(self.root)})\n'
            '<!-- ②\n## 見出し\n![図](missing.svg)\n-->\n① 一覧を選ぶ。\n'
        )
        self.assertEqual(self.problems(), '')

    def test_twenty_first_marker_is_checked(self):
        self.document.write_text(
            f'![一覧]({self.screen.relative_to(self.root)})\n㉑ 一覧を選ぶ。\n'
        )
        self.assertIn('本文の ㉑ が、直前の図に無い', self.problems())
        self.screen.write_text(svg(mxfile(BUTTON.replace('ボタン', '㉑ 一覧を選ぶ'))))
        self.assertEqual(self.problems(), '')

    def test_other_circled_number_styles_are_reported(self):
        self.document.write_text(
            f'![一覧]({self.screen.relative_to(self.root)})\n❶ 一覧を選ぶ。\n'
        )
        self.assertIn('本文の ❶ は未対応の丸数字', self.problems())

    def test_existing_image_can_support_ux_without_promising_editability(self):
        image = self.root / '既存画面.svg'
        image.write_text(svg(None))
        self.document.write_text(f'![一覧]({image.name})\n項目を選ぶ。\n')
        args = [sys.executable, SCRIPTS / 'check-wireframe-doc.py', self.document]
        self.assertEqual(subprocess.run(args, capture_output=True).returncode, 1)
        result = subprocess.run([*args, '--ux'], text=True, capture_output=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        image.unlink()
        result = subprocess.run([*args, '--ux'], text=True, capture_output=True)
        self.assertEqual(result.returncode, 1, result.stdout)
        self.assertIn('資料が指す図が無い', result.stderr)

    def test_stale_flow(self):
        self.screen.write_text(self.screen.read_text().replace('一覧から選ぶ', '項目を選ぶ'))
        self.assertIn('今の中身と違う', self.problems())
        self.export()
        self.assertEqual(self.problems(), '')

    def test_checks_references_in_each_state(self):
        self.document.write_text(
            '# 一覧\n'
            '## 項目がある\n![一覧](' + self.screen.relative_to(self.root).as_posix() + ')\n\n① 一覧から選ぶ。\n'
            '## 項目が無い\n![空](' + self.empty_screen.relative_to(self.root).as_posix() + ')\n\n② 最初の項目を作る。\n',
        )
        self.assertEqual(self.problems(), '')
        self.document.write_text(self.document.read_text().replace('② 最初の項目を作る。', '① 一覧から選ぶ。'))
        self.assertIn('本文の ① が、直前の図に無い', self.problems())

    def test_marker_cannot_leak_into_state_with_missing_figure(self):
        self.document.write_text(
            f'## 項目がある\n![一覧]({self.screen.relative_to(self.root)})\n① 一覧から選ぶ。\n'
            '## 項目が無い\n① 一覧から選ぶ。\n',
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
            [sys.executable, SCRIPTS / 'sync-flow-wireframe.py', figure], text=True, capture_output=True,
        )

    def test_missing_second_source_preserves_existing_outputs(self):
        second = IMPORT.format(id='s2', source='../画面/.assets/ワイヤーフレーム-空.drawio.svg')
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
        with self.assertRaisesRegex(ValueError, 'wireframe を持つ object が無い'):
            syncer.sync(self.flow_definition)


    def list_users(self):
        return subprocess.run(
            [sys.executable, SCRIPTS / 'list-wireframe-users.py', self.screen, self.root],
            text=True, capture_output=True,
        )

    def test_unreadable_figure_prevents_claim_of_no_users(self):
        unreadable = self.flow.with_name('定義が無い.drawio.svg')
        unreadable.write_text(svg(None))
        result = self.list_users()
        self.assertEqual(result.returncode, 2, result.stdout)
        self.assertIn(str(unreadable), result.stderr)
        self.assertNotIn('使っているものは無い', result.stdout)

    def test_nested_import_rejected_by_check_sync_and_reverse_lookup(self):
        nested_import = IMPORT.format(id='s2', source=self.flow.name)
        nested = self.flow.with_name('別の動線.drawio.svg')
        cell = nested_import.replace('opacity=80;', f'opacity=80;image={data_uri(self.flow)};')
        nested.write_text(svg(mxfile(cell)))
        self.document.write_text(f'![動線]({nested.relative_to(self.root)})\n')
        self.assertIn('動線図を取り込めない', self.problems())
        result = self.sync_command(nested)
        self.assertEqual(result.returncode, 1, result.stdout)
        self.assertIn('動線図を取り込めない', result.stderr)
        self.assertFalse(nested.with_suffix('').exists())
        result = self.list_users()
        self.assertEqual(result.returncode, 2, result.stdout)
        self.assertIn('動線図を取り込めない', result.stderr)

    def test_lists_only_users_of_the_requested_screen_state(self):
        another = self.root / '別の体験.md'
        another.write_text(f'[画面]({self.screen.relative_to(self.root)})\n')
        indirect = self.root / '動線だけを参照.md'
        indirect.write_text(f'![動線]({self.flow.relative_to(self.root)})\n')
        empty_flow = self.flow.with_name('空の動線.drawio.svg')
        empty_flow.write_text(svg(mxfile(IMPORT.format(id='s1', source='../画面/.assets/ワイヤーフレーム-空.drawio.svg'))))
        unrelated = self.root / '無関係.md'
        unrelated.write_text(
            f'![空]({self.empty_screen.relative_to(self.root)})\n![空の動線]({empty_flow.relative_to(self.root)})\n'
            f'\n```markdown\n![例]({self.screen.relative_to(self.root)})\n```\n',
        )
        output = subprocess.check_output(
            [sys.executable, SCRIPTS / 'list-wireframe-users.py', self.screen, self.root], text=True,
        )
        expected = {
            f'資料: {self.document}',
            f'資料: {another}',
            f'資料: {indirect}',
            f'取り込んだ図: {self.flow_definition}',
            f'取り込んだ図: {self.flow}',
        }
        self.assertCountEqual(output.splitlines(), expected)

    def test_lists_flows_that_refer_only_to_the_screen_document(self):
        screen = self.root / '画面/一覧の画面.md'
        screen.write_text(f'![一覧](.assets/{self.screen.name})\n\n[この節](#状態)\n')
        other_screen = self.root / '画面/空の画面.md'
        other_screen.write_text(f'![空](.assets/{self.empty_screen.name})\n')
        mentions_figure = self.root / '図の一覧.md'
        mentions_figure.write_text(f'[一覧の図]({self.screen.relative_to(self.root)})\n')
        flows = {}
        for name, target in {
            '画面だけ': '画面/一覧の画面.md',
            '画面の節': '画面/一覧の画面.md#項目がある',
            '符号化した節': f'{quote("画面/一覧の画面.md")}#{quote("項目がある")}',
            '別の画面': '画面/空の画面.md#項目が無い',
            '画面でない資料': '図の一覧.md',
        }.items():
            flows[name] = self.root / f'{name}の動線.md'
            flows[name].write_text(f'| ステップ | 画面 |\n|---|---|\n| 選ぶ | [画面]({target}) |\n')
        result = self.list_users()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertCountEqual(
            [line for line in result.stdout.splitlines() if line.startswith('資料: ')],
            [f'資料: {path}' for path in (
                self.document, screen, mentions_figure, flows['画面だけ'], flows['画面の節'], flows['符号化した節'])],
        )

    def test_reverse_lookup_uses_rendered_links(self):
        figure = self.screen.relative_to(self.root)
        documents = []
        for name, body in {
            'コード例': f'    [使い方]({figure})',
            'コメント': f'<!-- 注記 -->## [参照]({figure})',
            'リスト': f'1.  操作を確かめる。\n\n    [画面](<{figure}> "一覧")',
            '段落': f'操作を確かめる。\n    [画面]({figure})',
            'インラインコード': f'`<!--` と書く。\n\n[画面]({figure})',
        }.items():
            document = self.root / f'{name}.md'
            document.write_text(body + '\n')
            if name in ('リスト', '段落', 'インラインコード'):
                documents.append(document)
        result = self.list_users()
        self.assertEqual(result.returncode, 0, result.stderr)
        actual = set(result.stdout.splitlines())
        self.assertTrue({f'資料: {document}' for document in documents} <= actual)
        self.assertNotIn(f'資料: {self.root / "コード例.md"}', actual)
        self.assertNotIn(f'資料: {self.root / "コメント.md"}', actual)

    def test_state_diagram_matches_sections_and_operations(self):
        base = self.document.read_text()
        diagram = """
## 状態遷移

```mermaid
stateDiagram-v2
    state "項目がある" as some
    state "項目が無い" as none
    state found <<choice>>
    [*] --> found: 開く
    found --> some: 一件以上
    found --> none: 0件
    none --> some: 項目を作る
```
"""
        sections = '\n## 状態ごとの画面\n\n### 項目がある\n\n### 項目が無い\n'
        head = '\n## 操作\n\n| 操作 | 出る状態 | いつ押せるか | 押すと |\n|---|---|---|---|\n'
        create = '| 項目を作る | 項目が無い | この状態の間 | 一件増える |\n'
        leave = '| 項目を開く | 項目がある（読めるものだけ） | この状態の間 | 項目の詳細へ移る |\n'
        back = '| 戻る | どの状態にも | この状態の間 | 一覧へ戻る |\n'
        operations = head + create + leave
        cases = {
            'そろう': (diagram + sections + operations, None),
            'どの状態にも出る操作で出られる': (diagram + sections + head + create + back, None),
            '名前に読点がある状態を並べる': ((diagram + sections + head + create + back.replace('どの状態にも', '項目が無い（読めた時だけ）、項目がある')).replace('項目が無い', '項目が無く、作れる'), None),
            '状態が一つなら図は要らない': (sections.split('### 項目が無い')[0] + head + leave, None),
            '状態が複数で図も理由も無い': (sections + operations, '状態図も'),
            '図が要らない理由がある': ('\n## 状態遷移\n\n該当なし。利用者の種類で状態が決まり、開いた後は移らない。\n' + sections + operations, None),
            '理由が空': ('\n## 状態遷移\n\n該当なし。\n' + sections + operations, '状態図も'),
            '理由が雛形のまま': ('\n## 状態遷移\n\n該当なし。<理由>\n' + sections + operations, '状態図も'),
            '別の見出しの状態図': (diagram.replace('## 状態遷移', '## 状態の移り') + sections + operations, '「## 状態遷移」の節が無い'),
            '別の見出しの理由': ('\n## 状態の移り\n\n該当なし。利用者の種類で状態が決まり、開いた後は移らない。\n' + sections + operations, '状態図も'),
            '別の節の該当なし': (sections + operations + '\n## 置かないもの\n\n該当なし。出さない項目は無い。\n', '状態図も'),
            '見出しだけの状態': (diagram + sections + '\n### 読み込めない\n' + operations, '状態図に無い'),
            '図だけの状態': (diagram + sections.replace('### 項目が無い\n', '') + operations, '見出しが'),
            '宣言の無い状態': (diagram.replace('none --> some', 'nome --> some') + sections + operations, '宣言されていない'),
            '入れない状態': (diagram.replace('    found --> none: 0件\n', '') + sections + operations, '入る矢印が無い'),
            '出られない状態': (diagram + sections + head + create, '「項目がある」から出る矢印も'),
            '見出しに無い状態に出る操作': (diagram + sections + operations.replace('| 項目が無い |', '| 項目が空 |'), '「項目が空」が'),
            '図が無くても出る状態を照合する': (sections.split('### 項目が無い')[0] + operations, '「項目が無い」が'),
            '出る状態が空': (diagram + sections + operations.replace('| 項目が無い |', '|  |'), '「出る状態」が空'),
            '出る状態の列が無い': (diagram + sections + operations.replace(' 出る状態 |', ' 誰ができるか |'), '列が無い'),
        }
        for name, (body, diagnostic) in cases.items():
            with self.subTest(name=name):
                self.document.write_text(base + body)
                problems = self.problems()
                self.assertEqual(problems == '', diagnostic is None, problems)
                self.assertIn(diagnostic or '', problems)


if __name__ == '__main__':
    unittest.main(verbosity=2)
