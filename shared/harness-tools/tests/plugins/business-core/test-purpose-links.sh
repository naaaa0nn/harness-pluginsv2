#!/usr/bin/env bash
# purpose_links.py（業務の目的と決まりのたどりを両向きに判定する検査）を、正例・反例・境界例で確かめる。
# fixture は fixtures/purpose-links/ にあり、反例は一時ディレクトリへ写した fixture を一か所だけ変えて作る。
# 反例の合格述語は「検査が違反として exit 1 を返し、診断に決まった文言が出る」だけにする。
set -uo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../../.." && pwd)
TEST_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
checker="$ROOT/plugins/business-core/internal/business-documents/scripts/purpose_links.py"
fixtures="$TEST_DIR/fixtures/purpose-links"
examples="$ROOT/plugins/business-core/internal/worked-examples/examples"
passed=0 failed=0
pass() { printf 'PASS: %s\n' "$1"; passed=$((passed + 1)); }
fail() { printf 'FAIL: %s\n' "$1"; failed=$((failed + 1)); }
for cmd in python3 perl rg; do
  command -v "$cmd" >/dev/null 2>&1 || { echo "[error] command $cmd が無い" >&2; exit 2; }
done
export PYTHONDONTWRITEBYTECODE=1
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
purpose="$work/k/目的/業務の目的.md"
knowledge="$work/k/決まり/業務知識.md"
persistence="$work/k/決まり/永続化.md"

fresh() { rm -rf "$work/k"; mkdir -p "$work/k"; cp -R "$fixtures"/. "$work/k/"; }
accepts() { local name=$1; shift; python3 -I "$checker" "$@" >/dev/null 2>&1 && pass "$name" || fail "$name"; }
rejects() {
  local name=$1 expected=$2; shift 2
  local output status
  output=$(python3 -I "$checker" "$@" 2>&1); status=$?
  if [ "$status" -eq 1 ] && rg -F -- "$expected" <<< "$output" >/dev/null; then pass "$name"; else fail "${name}（exit ${status}）"; fi
}
exits() {
  local name=$1 code=$2; shift 2
  python3 -I "$checker" "$@" >/dev/null 2>&1
  [ "$?" -eq "$code" ] && pass "$name" || fail "$name"
}
edit() { perl -0pi -e "$2" "$1"; }

# 正例
fresh; accepts "たどりが両向きに閉じた正例" "$work/k"
fresh; accepts "目的と決まりを別々のディレクトリで渡した正例" "$work/k/目的" "$work/k/決まり"
accepts "同梱見本の正例" "$examples"

# 資料を読んで判断する内容は検査の合否を変えない。
fresh; edit "$knowledge" 's/受付担当者が、申出ごとに入室を認めるかを決める。/会議室の管理者が、申出ごとに入室を認めるかを決める。/'; accepts "決まりの本文を変えても通す" "$work/k"
fresh; edit "$knowledge" 's/^## 入室できる時間帯$/## 予約の時間帯/m'; accepts "決まりの名前を変えても通す" "$work/k"
fresh; edit "$knowledge" 's/^目的：(\[目的1[^\n]*)$/目的：$1、$1/m'; accepts "一つの欄に同じ目的を二つ並べても通す" "$work/k"
fresh; edit "$knowledge" 's/^# 使われ方[^\n]*\n\n/$&```\n目的：[目的1](..\/目的\/無い.md#無い)\n```\n\n/m'; accepts "コードブロックの中の欄は読まない" "$work/k"
fresh; edit "$knowledge" 's/^### 予約を確かめられない場合$/### 入室を取り消す/m'; accepts "第3レベルの見出しには欄を求めない" "$work/k"
fresh; edit "$knowledge" 's/^# 変更[^\n]*\n\n\| 変更 \| 行える人 \| 拒む条件 \| 成立すると変わること \| 目的 \|\n\|---\|---\|---\|---\|---\|\n[^\n]*\n//m'; \
  edit "$knowledge" 's/^## 入室できる時間帯\n\n目的：(\[目的2[^\n]*)$/## 入室できる時間帯\n\n目的：[目的2　予約した人は、入室できる時間帯を確かめられる](..\/目的\/業務の目的.md#目的2予約した人は入室できる時間帯を確かめられる)/m'; \
  accepts "表の列を使わずに欄だけで指しても通す" "$work/k"

fresh; edit "$purpose" 's/^## 目的1　入室/## 目的1　ID で入室/m'; \
  edit "$knowledge" 's/#目的1入室/#目的1id-で入室/g'; edit "$persistence" 's/#目的1入室/#目的1id-で入室/g'; \
  accepts "見出しの半角空白をハイフンにした綴りを通す" "$work/k"

# 反例
fresh; edit "$purpose" 's/^## 目的1　入室/## 目的1　ID で入室/m'; \
  edit "$knowledge" 's/#目的1入室/#目的1idで入室/g'; edit "$persistence" 's/#目的1入室/#目的1idで入室/g'; \
  rejects "見出しの半角空白を落とした綴りを拒否" "「目的：」が指す目的が無い" "$work/k"
fresh; edit "$knowledge" 's/^## 状態不変条件1　同じ時間帯の予約は一件まで\n\n目的：[^\n]*\n\n/## 状態不変条件1　同じ時間帯の予約は一件まで\n\n/m'; \
  rejects "名前付きの決まりに欄が無ければ拒否" "「状態不変条件1　同じ時間帯の予約は一件まで」に「目的：」のリンクが無い" "$work/k"
fresh; edit "$knowledge" 's/^## 入室できる時間帯\n\n目的：[^\n]*\n\n/## 入室できる時間帯\n\n/m'; \
  rejects "導出に欄が無ければ拒否" "「入室できる時間帯」に「目的：」のリンクが無い" "$work/k"
fresh; edit "$persistence" 's/^#### 業務制約: 同じ時間帯に二件の予約を確定しない\n\n目的：[^\n]*\n\n/#### 業務制約: 同じ時間帯に二件の予約を確定しない\n\n/m'; \
  rejects "業務制約に欄が無ければ拒否" "「同じ時間帯に二件の予約を確定しない」に「目的：」のリンクが無い" "$work/k"
fresh; edit "$knowledge" 's/#目的1入室できるのはその時間帯を予約した人だけである\)$/#目的1入室できるのは予約した人だけである)/m'; \
  rejects "アンカーがリンク先の目的と合わなければ拒否" "「目的：」が指す目的が無い" "$work/k"
fresh; edit "$knowledge" 's/\(\.\.\/目的\/業務の目的\.md#目的1入室できるのはその時間帯を予約した人だけである\)/(..\/目的\/業務の目的.md)/'; \
  rejects "アンカーの無いリンクを拒否" "「目的：」のリンクにアンカーが無い" "$work/k"
fresh; edit "$knowledge" 's/\.\.\/目的\/業務の目的\.md#目的1/..\/目的\/無い.md#目的1/'; \
  rejects "リンク先の資料が無ければ拒否" "「目的：」が指す資料が無い" "$work/k"
fresh; edit "$purpose" 's/^# 目的[^\n]*\n/$&\n## 目的3　受付担当者は、入室を断った理由を示せる\n\n断った相手に理由が一つ示される。\n/m'; \
  rejects "指す決まりの無い目的を拒否" "「目的3　受付担当者は、入室を断った理由を示せる」を指す決まりが無い" "$work/k"
fresh; edit "$knowledge" 's/^## 入室を認めるか$/## 入室を認めるか\n\n目的：[目的9　無い目的](..\/目的\/業務の目的.md#目的9無い目的)/m'; \
  rejects "リンク先に無い目的を指すと拒否" "「目的：」が指す目的が無い" "$work/k"

# 欄でない「目的」を欄と取り違えない。どれも、欄だけを消して別の書き方に替えると、欄が無いと数える。
without_field() { fresh; edit "$knowledge" 's/^(## 入室できる時間帯\n\n)目的：(\[[^\n]*)$/$1'"$1"'/m'; }
missing="「入室できる時間帯」に「目的：」のリンクが無い"
without_field '業務の目的と責任は$2が持つ。'; rejects "業務の目的を指す文を欄と数えない" "$missing" "$work/k"
without_field '業務の目的：$2'; rejects "行の頭が「業務の目的：」の行を欄と数えない" "$missing" "$work/k"
without_field '**目的**：$2'; rejects "太字の「目的」を欄と数えない" "$missing" "$work/k"
without_field '満たす結果：$2'; rejects "名前の違う欄を欄と数えない" "$missing" "$work/k"
without_field '| 業務の目的 |\n|---|\n| $2 |'; rejects "名前の違う列を欄と数えない" "$missing" "$work/k"
without_field '| 項目 |\n|---|\n| 目的 |\n| $2 |'; rejects "値が「目的」の行を列の見出しと数えない" "$missing" "$work/k"
without_field '| 判断 | 目的 |\n|---|---|\n| 入室 | $2 |'; accepts "決まりの下の表の「目的」の列を欄と数える" "$work/k"
fresh; edit "$knowledge" 's/^業務領域の目的と責任は[^\n]*$/業務領域の目的と責任は[業務の目的](..\/目的\/業務の目的.md#目的9無い目的)が持つ。/m'; accepts "文の中のリンクの先は照合しない" "$work/k"
fresh; edit "$purpose" 's/^## 目的2/### 目的2/m'; rejects "第2レベルでない見出しを目的と数えない" "「目的：」が指す目的が無い" "$work/k"
fresh; edit "$purpose" 's/^## 目的1　入室/## 問題1　入室/m'; edit "$knowledge" 's/#目的1入室/#問題1入室/g'; edit "$persistence" 's/#目的1入室/#問題1入室/g'; \
  rejects "問題を指す欄を拒否" "「目的：」が指す目的が無い" "$work/k"

# 境界例
# 渡したディレクトリの外にある目的は照合できないので、未確認にして合否を変えない。
fresh; cp -R "$fixtures/目的" "$work/外"
edit "$persistence" 's/\.\.\/目的\/業務の目的\.md/..\/..\/外\/業務の目的.md/g'
accepts "渡したディレクトリの外にある目的への参照は未確認として通す" "$work/k"
fresh; cp -R "$fixtures/目的" "$work/外"
edit "$knowledge" 's/\.\.\/目的\/業務の目的\.md/..\/..\/外\/業務の目的.md/g'
edit "$persistence" 's/\.\.\/目的\/業務の目的\.md/..\/..\/外\/業務の目的.md/g'
rejects "渡したディレクトリの中の目的が指されなければ拒否" "を指す決まりが無い" "$work/k"
fresh; exits "目的の見出しを持つ資料が無ければ exit 2" 2 "$work/k/決まり"
exits "ディレクトリでなければ exit 2" 2 "$knowledge"
exits "引数が無ければ exit 2" 2

printf '\npurpose_links.py: %d passed, %d failed\n' "$passed" "$failed"
[ "$failed" -eq 0 ]
