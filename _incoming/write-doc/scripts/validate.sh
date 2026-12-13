#!/usr/bin/env bash
# write-doc repository の検査。意味が一意に決まることだけを判定する。
# 文章と図の出来は判定しない。SKILL.md、規範、図解ガイド、テンプレート、サンプルは、読んで評価する。
# 宣言の形は harness-pluginsv2 の .agents/rules/deterministic-validation.md に従う。
#
# 検査1: package の構造
#   基準資料: harness-tools/tools/validate-plugin-repository.py の docstring
#   入力: repository 全体
#   合格述語: validate-plugin-repository.py が終了状態 0 を返す
#   失敗時の診断: そのスクリプトの出力
#   正例 / 反例: そのスクリプトの docstring が持つ
#   意味評価として残す範囲: 公開入口の分け方が妥当か
#
# 検査2: テンプレートと見本の組
#   基準資料: AGENTS.md「assets/templates/<型>.md と assets/examples/<型>.example.md の組で置く」
#   入力: assets/templates/*.md と assets/examples/*.example.md のファイル名
#   合格述語: 二つの <型> の集合が一致する
#   失敗時の診断: 相手のいないファイルの名前
#   正例: templates/adr.md と examples/adr.example.md がある
#   反例: templates/adr.md があり examples/adr.example.md が無い
#   意味評価として残す範囲: 見本が判断の違いを見せているか
#
# 検査3: テンプレートと見本の冒頭の引用行
#   基準資料: AGENTS.md「メタ情報の一覧、引用block を置かない」
#   入力: assets/templates と assets/examples の各行
#   合格述語: 行頭が「> 型:」の行が無い
#   失敗時の診断: 該当するファイルと行
#   正例: 冒頭が本文の段落で始まる
#   反例: 「> 型: ADR」で始まる
#   意味評価として残す範囲: 冒頭の段落が主メッセージを運んでいるか
#
# 検査4: 図解ガイドとサンプルの対応
#   基準資料: references/diagram-guide.md が挙げる ../assets/diagram-samples/<名前>.drawio.svg への参照
#   入力: 図解ガイドの本文と、assets/diagram-samples/ のファイル名
#   合格述語: 図解ガイドが参照する名前の集合と、置かれた *.drawio.svg の名前の集合が一致し、ほかの種類のファイルが無い
#   失敗時の診断: 参照されているのに無い名前、置かれているのに参照されていない名前
#   正例: ガイドが 01-er-diagram.drawio.svg を参照し、同じ名前のファイルがある
#   反例: ガイドが参照する 12 枚のうち 1 枚が無い。参照の無い 13 枚目がある
#   意味評価として残す範囲: サンプルがその図種の必須要素を満たしているか
#
# 検査5: サンプルの書き出しの形
#   基準資料: references/diagram-guide.md「配色、書き出し、目視検品」
#   入力: assets/diagram-samples/*.drawio.svg
#   合格述語: 各ファイルが XML として読め、根の svg 要素の content 属性が <mxfile で始まり、
#     本文に light-dark( を含まず、width が 1100 以下の数値で、
#     根の style 属性の背景（#141414 か rgb(20, 20, 20)）か、埋め込まれた定義の background が #141414 である
#   失敗時の診断: ファイル名と、満たさなかった述語
#   正例: --theme light を付けて書き出した、幅 980px、背景 #141414 の .drawio.svg
#   反例: 定義を持たない生の SVG。light-dark() を含む SVG。幅 1400px の SVG。白背景の SVG
#   意味評価として残す範囲: 重なり、はみ出し、線の貫通、コントラスト、情報の密度（画像を見て評価する）
#
# 検査6: Markdown の相対リンク
#   基準資料: repository の中のファイルの配置
#   入力: repository の *.md（.git を除く）。コードブロックとインラインコードの中は読まない
#   合格述語: [..](..) の参照先のうち、スキーム、#、/、< で始まらないものが、その Markdown からの相対パスとして実在する
#   失敗時の診断: Markdown のパス、行番号、実在しない参照先
#   正例: references/diagram-guide.md の (../assets/templates/adr.md)
#   反例: 置かれていないファイルへの (../assets/templates/no-such-type.md)
#   意味評価として残す範囲: リンク先がその主張の根拠として適切か
#
# 検査7: CI の action の固定
#   基準資料 / 合格述語 / 正例 / 反例: harness-tools/tools/test-hardening.py の docstring が持つ
set -uo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
TOOLS="$ROOT/../harness-tools/tools"
[ -d "$TOOLS" ] || { echo "[error] 兄弟 checkout harness-tools が無い: $TOOLS" >&2; exit 2; }
for command in rg python3; do
  command -v "$command" >/dev/null 2>&1 || { echo "[error] required command not found: $command" >&2; exit 2; }
done

ENTRY="$ROOT/plugins/write-doc/skills/write-doc"
status=0
pass() { printf 'PASS: %s\n' "$1"; }
fail() { printf 'FAIL: %s\n' "$1"; status=1; }

if python3 "$TOOLS/validate-plugin-repository.py" "$ROOT"; then pass "package の構造"; else fail "package の構造"; fi

unpaired=$(
  for f in "$ENTRY"/assets/templates/*.md; do n=$(basename "$f" .md); [ -f "$ENTRY/assets/examples/$n.example.md" ] || printf 'templates/%s.md\n' "$n"; done
  for f in "$ENTRY"/assets/examples/*.example.md; do n=$(basename "$f" .example.md); [ -f "$ENTRY/assets/templates/$n.md" ] || printf 'examples/%s.example.md\n' "$n"; done
)
if [ -z "$unpaired" ]; then pass "テンプレートと見本が組になっている"; else fail "組の無いテンプレートか見本: $unpaired"; fi

if rg -n '^> 型:' "$ENTRY/assets/templates" "$ENTRY/assets/examples"; then
  fail "テンプレートか見本に > 型: の行がある"
else
  pass "テンプレートと見本に > 型: の行が無い"
fi

if python3 - "$ENTRY" <<'PY'
import re
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

entry = Path(sys.argv[1])
guide = entry / 'references/diagram-guide.md'
samples = entry / 'assets/diagram-samples'
problems = []

referenced = set(re.findall(r'\.\./assets/diagram-samples/([^)\s/]+\.drawio\.svg)', guide.read_text(encoding='utf-8')))
placed = {p.name for p in samples.iterdir() if p.is_file() and not p.name.startswith('.')} if samples.is_dir() else set()
if not referenced:
    problems.append(f'{guide}: diagram-samples への参照が無い')
for name in sorted(referenced - placed):
    problems.append(f'図解ガイドが参照するサンプルが無い: {name}')
for name in sorted(placed - referenced):
    problems.append(f'図解ガイドが参照しないファイルがある: {name}')

for path in sorted(samples.glob('*.drawio.svg')) if samples.is_dir() else []:
    text = path.read_text(encoding='utf-8')
    try:
        root = ET.fromstring(text)
    except ET.ParseError as error:
        problems.append(f'{path.name}: XML として読めない ({error})')
        continue
    if not root.tag.endswith('svg'):
        problems.append(f'{path.name}: 根の要素が svg でない')
    content = root.get('content', '')
    if not content.lstrip().startswith('<mxfile'):
        problems.append(f'{path.name}: content 属性が <mxfile で始まらない（draw.io で編集できない）')
    if 'light-dark(' in text:
        problems.append(f'{path.name}: light-dark( を含む（--theme light を付けて書き出す）')
    width = re.fullmatch(r'\s*([0-9]+(?:\.[0-9]+)?)(?:px)?\s*', root.get('width', ''))
    if width is None:
        problems.append(f'{path.name}: width が px の数値でない: {root.get("width")!r}')
    elif float(width.group(1)) > 1100:
        problems.append(f'{path.name}: width が {width.group(1)}px で、上限の 1100px を超える')
    style_background = re.search(r'background(?:-color)?\s*:\s*(?:#141414|rgb\(20,\s*20,\s*20\))', root.get('style', ''), re.IGNORECASE)
    model_background = re.search(r'background="#141414"', content, re.IGNORECASE)
    if not (style_background or model_background):
        problems.append(f'{path.name}: 背景が #141414 でない')

for problem in problems:
    print('  ' + problem)
sys.exit(1 if problems else 0)
PY
then pass "図解ガイドとサンプルが対応し、サンプルが書き出しの形を満たす"; else fail "図解ガイドとサンプルの対応か、サンプルの書き出しの形"; fi

if python3 - "$ROOT" <<'PY'
import re
import sys
from pathlib import Path

root = Path(sys.argv[1])
problems = []
for path in sorted(root.rglob('*.md')):
    if '.git' in path.relative_to(root).parts:
        continue
    fenced = False
    for number, line in enumerate(path.read_text(encoding='utf-8').splitlines(), 1):
        if line.lstrip().startswith('```'):
            fenced = not fenced
            continue
        if fenced:
            continue
        for target in re.findall(r'\]\(([^)\s]+)\)', re.sub(r'`[^`]*`', '', line)):
            if re.match(r'[A-Za-z][A-Za-z0-9+.-]*:', target) or target[0] in '#/<':
                continue
            if not (path.parent / target.split('#', 1)[0]).exists():
                problems.append(f'{path.relative_to(root)}:{number}: {target}')
for problem in problems:
    print('  リンク先が無い: ' + problem)
sys.exit(1 if problems else 0)
PY
then pass "Markdown の相対リンクの先が実在する"; else fail "Markdown の相対リンクが切れている"; fi

if python3 "$TOOLS/test-hardening.py" --repository "$ROOT" >/dev/null 2>&1; then pass "test-hardening --repository"; else fail "test-hardening --repository"; fi

[ "$status" -eq 0 ] && echo "Validation: passed" || echo "Validation: failed"
exit "$status"
