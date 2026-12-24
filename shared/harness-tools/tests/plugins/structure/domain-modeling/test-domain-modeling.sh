#!/usr/bin/env bash
# 基準資料: model-domain の assets/templates/domain-model.md と verify.py の検査宣言。
# 入力: fixture と、その表・BDD参照を変えた候補本文。
# 合格述語: 正例が成功し、各反例が対応する診断で失敗する。
# 失敗時の診断: 期待した診断と実際の標準エラーを表示する。
# 正例: template、見本、fixture、仮名、未決の種別、関係のないモデル。
# 反例: 表の欠落、不正な行、未宣言要素、未知・逆順のBDD。
# 意味評価として残す範囲: 図と表の一致、設計の妥当性。
set -uo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../../../.." && pwd)
TEST_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
PB="$ROOT/plugins/structure/domain-modeling/skills/model-domain"
FIX="$TEST_DIR/fixtures/library-lending"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/domain-modeling-test.XXXXXX")
trap 'rm -rf "$TMP"' EXIT
PASS=0
FAIL=0

ok() { echo "  ok: $1"; PASS=$((PASS + 1)); }
ng() { echo "  NG: $1"; FAIL=$((FAIL + 1)); }
verify() { python3 "$PB/scripts/verify.py" --source "$FIX/business-knowledge.md" < "$1"; }
expect_ok() {
  verify "$1" >"$TMP/out" 2>"$TMP/err" && { ok "$2"; return; }
  ng "$2: $(head -3 "$TMP/err")"
}
expect_error() {
  local wanted="$1" candidate="$2"
  if verify "$candidate" >/dev/null 2>"$TMP/err"; then ng "should fail: $wanted"; return; fi
  grep -qF "$wanted" "$TMP/err" && ok "$wanted" || ng "expected $wanted / got: $(head -3 "$TMP/err")"
}

for fixture in "$TEST_DIR"/fixtures/*; do
  if python3 "$PB/scripts/verify.py" --source "$fixture/business-knowledge.md" < "$fixture/domain-model.md" >"$TMP/out" 2>"$TMP/err"; then
    ok "fixture: $(basename "$fixture")"
  else
    ng "fixture: $(cat "$TMP/err")"
  fi
done

# 旧形式の業務知識と既存の参照はそのまま照合できる。
sed -e 's/^## \[BDD-LENDING-/### [BDD-/' "$FIX/business-knowledge.md" > "$TMP/legacy-source.md"
sed -e 's/BDD-LENDING-/BDD-/g' "$FIX/domain-model.md" > "$TMP/legacy-model.md"
if python3 "$PB/scripts/verify.py" --source "$TMP/legacy-source.md" < "$TMP/legacy-model.md" >"$TMP/out" 2>"$TMP/err"; then
  ok "旧形式の見出しと参照"
else
  ng "旧形式の見出しと参照: $(cat "$TMP/err")"
fi

# template と見本は、検査が読む目印の持ち主と、その使い方の例である。目印の仕様と検査が食い違えばここで落ちる。
expect_ok "$PB/assets/templates/domain-model.md" "template の目印が検査に通る"
expect_ok "$PB/assets/examples/domain-model.example.md" "見本が検査に通る"

python3 - "$FIX/domain-model.md" "$TMP" <<'PYTEST'
from pathlib import Path
import sys
text = Path(sys.argv[1]).read_text()
out = Path(sys.argv[2])
cases = {
    "provisional": text.replace("| Loan | 貸出 |", "| Loan | 貸出候補 |"),
    "no-stereotype": text.replace("| 値オブジェクト・文脈共有 |", "|  |", 1),
    "custom-stereotype": text.replace("| 値オブジェクト・文脈共有 |", "| 文脈共有 |", 1),
    "domain-service": text.replace("| 値オブジェクト・文脈共有 |", "| ドメインサービス |", 1),
    "no-elements": text.replace("<!-- domain-model:elements -->", ""),
    "no-relations": text.replace("<!-- domain-model:relations -->", ""),
    "bad-relation": text.replace("| Loan | UserNumber |", "| Loan | MissingNumber |", 1),
    "bad-kind": text.replace("| 参照 | 誰の貸出か |", "| 不明 | 誰の貸出か |", 1),
    "bad-columns": text.replace("| Loan | 貸出 | 集約ルート |", "| Loan | 貸出 |"),
    "bad-header": text.replace("| 識別子 | 名前 | 種別 |", "| ID | 名前 | 種別 |"),
    "bad-separator": text.replace("| --- | --- | --- |", "| --- | 壊れた区切り | --- |", 1),
    "bad-identifier": text.replace("| Loan | 貸出 |", "| 1Loan | 貸出 |"),
    "empty-label": text.replace("| Loan | 貸出 |", "| Loan |  |"),
    "duplicate": text.replace("| Loan | 貸出 | 集約ルート |", "| Loan | 貸出 | 集約ルート |\n| Loan | 仮名 |  |"),
    "duplicate-marker": text + "\n<!-- domain-model:elements -->\n",
    "wrong-kind": text.replace("BDD-LENDING-007", "BDD-BC-007", 1),
    "range": text + "\n出典は BDD-LENDING-013〜BDD-LENDING-014。\n",
    "range-reversed": text + "\n出典は BDD-LENDING-014〜000。\n",
    "mermaid": text + "\n```mermaid\nflowchart TD\n  A --> B\n```\n",
    "comment": text + "\n<!-- 出典の例\nBDD-LENDING-999\n-->\n",
    "hidden-heading": text + "\n\n<!-- 例 -->## [BDD-LENDING-999] 架空の見出し\n",
    "range-huge": text + "\n出典は BDD-LENDING-017〜999999999999。\n",
    "range-missing": text + "\n出典は BDD-LENDING-017〜018。\n",
    "unknown-bdd": text + "\n出典は BDD-LENDING-999。\n",
    "inline-comment": text + "\n記号の例は ``例 ` <!--`` です。\n\n出典は BDD-LENDING-999。\n",
    "multiline-inline-comment": text + "\n記号の例は ``例\n記号 <!--`` です。\n\n出典は BDD-LENDING-999。\n",
    "indented-example": text + "\n\n    ![図](example.svg) [資料](example.md) BDD-LENDING-999\n",
    "list-continuation": text + "\n\n100. 出典の一覧\n\n     ![図](example.svg) [資料](example.md) BDD-LENDING-999\n",
    "paragraph-continuation": text + "\n\n出典の一覧\n    ![図](example.svg) [資料](example.md) BDD-LENDING-999\n",
    "range-width": text + "\n出典は BDD-LENDING-013〜BDD-LENDING-0014。\n",
    "range-width-explicit-end": text + "\n出典は BDD-LENDING-013〜BDD-LENDING-0015。\n",
    "range-different-prefix": text + "\n出典は BDD-LENDING-013〜BDD-014。\n",
    "fenced-marker": "```text\n" + text + "\n```\n",
}
# 関係が無い叩き台も許す。図の有無と内容はここで判定しない。
cases["no-edges"] = """<!-- domain-model:elements -->

| 識別子 | 名前 | 種別 |
| --- | --- | --- |
| Loan | 仮の貸出 |  |

<!-- domain-model:relations -->

| 関係元 | 関係先 | 種類 | 関係 |
| --- | --- | --- | --- |
"""
for name, body in cases.items():
    (out / (name + ".md")).write_text(body)
PYTEST
expect_ok "$TMP/provisional.md" "設計上の仮名を許す"
expect_ok "$TMP/no-stereotype.md" "種別の未決を許す"
expect_ok "$TMP/no-edges.md" "関係のないモデルを許す"
expect_ok "$TMP/custom-stereotype.md" "根拠に沿った種別を記述できる"
expect_ok "$TMP/domain-service.md" "横断保証の担い手は意味評価で判断する"
expect_error "表の目印は一つ必要: domain-model:elements" "$TMP/no-elements.md"
expect_error "表の目印は一つ必要: domain-model:relations" "$TMP/no-relations.md"
expect_error "関係が未宣言要素を参照している: MissingNumber" "$TMP/bad-relation.md"
expect_error "関係の種類が契約に無い: 不明" "$TMP/bad-kind.md"
expect_error "表の列数が不正" "$TMP/bad-columns.md"
expect_error "表の見出しまたは区切り行が不正" "$TMP/bad-header.md"
expect_error "表の見出しまたは区切り行が不正" "$TMP/bad-separator.md"
expect_error "要素の識別子が不正: 1Loan" "$TMP/bad-identifier.md"
expect_error "要素の名前が空: Loan" "$TMP/empty-label.md"
expect_error "要素を重複宣言している: Loan" "$TMP/duplicate.md"
expect_error "表の目印は一つ必要: domain-model:elements" "$TMP/duplicate-marker.md"
expect_error "業務知識の資料に無いBDD参照: BDD-BC-007" "$TMP/wrong-kind.md"
expect_ok "$TMP/range.md" "接頭辞付きの範囲を展開する"
expect_error "BDD参照範囲が逆順" "$TMP/range-reversed.md"
expect_ok "$TMP/mermaid.md" "Mermaid を本文の構造検査から除く"
expect_ok "$TMP/comment.md" "説明コメントを出典と数えない"
expect_ok "$TMP/hidden-heading.md" "コメントブロックの後ろに書いた番号を本文の参照にしない"
expect_error "業務知識の資料に無いBDD参照: BDD-LENDING-018" "$TMP/range-missing.md"

expect_error "業務知識の資料に無いBDD参照: BDD-LENDING-018" "$TMP/range-huge.md"

for fence in '```' '~~~' '````'; do
  {
    cat "$FIX/business-knowledge.md"
    printf '\n%stext\n' "$fence"
    if [ "$fence" = '````' ]; then printf '```\n'; fi
    printf '## [BDD-LENDING-999] 架空の見出し\n%s\n' "$fence"
  } > "$TMP/fenced-source.md"
  if python3 "$PB/scripts/verify.py" --source "$TMP/fenced-source.md" < "$TMP/unknown-bdd.md" >"$TMP/out" 2>"$TMP/err"; then
    ng "コード例の中だけにあるBDD参照: $fence"
  elif grep -qF "業務知識の資料に無いBDD参照: BDD-LENDING-999" "$TMP/err"; then
    ok "コード例の中だけにあるBDD参照: $fence"
  else
    ng "コード例の中だけにあるBDD参照: $(cat "$TMP/err")"
  fi
done
expect_error "業務知識の資料に無いBDD参照: BDD-LENDING-999" "$TMP/unknown-bdd.md"
expect_error "業務知識の資料に無いBDD参照: BDD-LENDING-999" "$TMP/inline-comment.md"
expect_error "業務知識の資料に無いBDD参照: BDD-LENDING-999" "$TMP/multiline-inline-comment.md"
expect_ok "$TMP/indented-example.md" "字下げされたコード例の番号は参照ではない"
expect_error "業務知識の資料に無いBDD参照: BDD-LENDING-999" "$TMP/list-continuation.md"
expect_error "業務知識の資料に無いBDD参照: BDD-LENDING-999" "$TMP/paragraph-continuation.md"
expect_error "業務知識の資料に無いBDD参照: BDD-LENDING-0014" "$TMP/range-width.md"
{
  cat "$FIX/business-knowledge.md"
  printf '\n## [BDD-LENDING-0015] 明示された終点\n'
} > "$TMP/numbered-source.md"
if python3 "$PB/scripts/verify.py" --source "$TMP/numbered-source.md" < "$TMP/range-width-explicit-end.md" >"$TMP/out" 2>"$TMP/err"; then
  ok "途中番号と、桁が異なる明示の終点を照合する"
else
  ng "桁が異なる明示の終点: $(cat "$TMP/err")"
fi
{
  cat "$FIX/business-knowledge.md"
  printf '\n## [BDD-014] 別の系列\n'
} > "$TMP/mixed-source.md"
if python3 "$PB/scripts/verify.py" --source "$TMP/mixed-source.md" < "$TMP/range-different-prefix.md" >"$TMP/out" 2>"$TMP/err"; then
  ng "別の系列をまたぐ範囲を認めた"
elif grep -qF "BDD参照範囲を解釈できない" "$TMP/err"; then
  ok "別の系列をまたぐ範囲は解釈できない"
else
  ng "別の系列をまたぐ範囲: $(cat "$TMP/err")"
fi
for heading in '<!-- 例 -->## [BDD-LENDING-999] 架空の見出し' $'<!-- 例\n-->## [BDD-LENDING-999] 架空の見出し' '    ## [BDD-LENDING-999] 字下げされたコード'; do
  {
    cat "$FIX/business-knowledge.md"
    printf '\n\n%s\n' "$heading"
  } > "$TMP/hidden-source.md"
  if python3 "$PB/scripts/verify.py" --source "$TMP/hidden-source.md" < "$TMP/unknown-bdd.md" >"$TMP/out" 2>"$TMP/err"; then
    ng "本文の見出しではない出典を認めた: $heading"
  elif grep -qF "業務知識の資料に無いBDD参照: BDD-LENDING-999" "$TMP/err"; then
    ok "本文の見出しではない出典を除く: $heading"
  else
    ng "本文の見出しではない出典: $(cat "$TMP/err")"
  fi
done
expect_error "表の目印は一つ必要: domain-model:elements" "$TMP/fenced-marker.md"

: > "$TMP/empty.md"
expect_error "標準入力が空" "$TMP/empty.md"

echo "domain modeling structure checks: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
