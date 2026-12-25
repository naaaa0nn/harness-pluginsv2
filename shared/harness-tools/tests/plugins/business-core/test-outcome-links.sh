#!/usr/bin/env bash
# outcome_links.py（業務の目的の結果と決まりのたどりを両向きに判定する検査）を、正例・反例・境界例で確かめる。
# fixture は fixtures/outcome-links/ にあり、反例は一時ディレクトリへ写した fixture を一か所だけ変えて作る。
# 反例の合格述語は「検査が違反として exit 1 を返し、診断に決まった文言が出る」だけにする。
set -uo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../../.." && pwd)
TEST_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
checker="$ROOT/plugins/business-core/internal/knowledge/scripts/outcome_links.py"
fixtures="$TEST_DIR/fixtures/outcome-links"
examples="$ROOT/plugins/business-core/skills"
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
accepts "同梱見本の正例" \
  "$examples/formulate-business-purpose/assets/examples" \
  "$examples/formulate-business-knowledge/assets/examples" \
  "$examples/formulate-persistence/assets/examples"

# 資料を読んで判断する内容は検査の合否を変えない。
fresh; edit "$knowledge" 's/受付担当者が、申出ごとに入室を認めるかを決める。/会議室の管理者が、申出ごとに入室を認めるかを決める。/'; accepts "決まりの本文を変えても通す" "$work/k"
fresh; edit "$knowledge" 's/^## 入室できる時間帯$/## 予約の時間帯/m'; accepts "決まりの名前を変えても通す" "$work/k"
fresh; edit "$knowledge" 's/^満たす結果：(\[結果1[^\n]*)$/満たす結果：$1、$1/m'; accepts "一つの欄に同じ結果を二つ並べても通す" "$work/k"
fresh; edit "$knowledge" 's/^# 使われ方[^\n]*\n\n/$&```\n満たす結果：[結果1](..\/目的\/無い.md#無い)\n```\n\n/m'; accepts "コードブロックの中の欄は読まない" "$work/k"
fresh; edit "$knowledge" 's/^### 予約を確かめられない場合$/### 入室を取り消す/m'; accepts "第3レベルの見出しには欄を求めない" "$work/k"
fresh; edit "$knowledge" 's/^# 変更[^\n]*\n\n\| 変更 \| 行える人 \| 拒む条件 \| 成立すると変わること \| 満たす結果 \|\n\|---\|---\|---\|---\|---\|\n[^\n]*\n//m'; \
  edit "$knowledge" 's/^## 入室できる時間帯\n\n満たす結果：(\[結果2[^\n]*)$/## 入室できる時間帯\n\n満たす結果：[結果2　予約した人は、入室できる時間帯を確かめられる](..\/目的\/業務の目的.md#結果2予約した人は入室できる時間帯を確かめられる)/m'; \
  accepts "表の列を使わずに欄だけで指しても通す" "$work/k"

fresh; edit "$purpose" 's/^### 結果1　入室/### 結果1　ID で入室/m'; \
  edit "$knowledge" 's/#結果1入室/#結果1id-で入室/g'; edit "$persistence" 's/#結果1入室/#結果1id-で入室/g'; \
  accepts "見出しの半角空白をハイフンにした綴りを通す" "$work/k"

# 反例
fresh; edit "$purpose" 's/^### 結果1　入室/### 結果1　ID で入室/m'; \
  edit "$knowledge" 's/#結果1入室/#結果1idで入室/g'; edit "$persistence" 's/#結果1入室/#結果1idで入室/g'; \
  rejects "見出しの半角空白を落とした綴りを拒否" "満たす結果 が指す結果が無い" "$work/k"
fresh; edit "$knowledge" 's/^## 状態不変条件1　同じ時間帯の予約は一件まで\n\n満たす結果：[^\n]*\n\n/## 状態不変条件1　同じ時間帯の予約は一件まで\n\n/m'; \
  rejects "名前付きの決まりに欄が無ければ拒否" "「状態不変条件1　同じ時間帯の予約は一件まで」に 満たす結果 のリンクが無い" "$work/k"
fresh; edit "$knowledge" 's/^## 入室できる時間帯\n\n満たす結果：[^\n]*\n\n/## 入室できる時間帯\n\n/m'; \
  rejects "導出に欄が無ければ拒否" "「入室できる時間帯」に 満たす結果 のリンクが無い" "$work/k"
fresh; edit "$persistence" 's/^#### 業務制約: 同じ時間帯に二件の予約を確定しない\n\n満たす結果：[^\n]*\n\n/#### 業務制約: 同じ時間帯に二件の予約を確定しない\n\n/m'; \
  rejects "業務制約に欄が無ければ拒否" "「同じ時間帯に二件の予約を確定しない」に 満たす結果 のリンクが無い" "$work/k"
fresh; edit "$knowledge" 's/#結果1入室できるのはその時間帯を予約した人だけである\)$/#結果1入室できるのは予約した人だけである)/m'; \
  rejects "アンカーがリンク先の結果と合わなければ拒否" "満たす結果 が指す結果が無い" "$work/k"
fresh; edit "$knowledge" 's/\(\.\.\/目的\/業務の目的\.md#結果1入室できるのはその時間帯を予約した人だけである\)/(..\/目的\/業務の目的.md)/'; \
  rejects "アンカーの無いリンクを拒否" "満たす結果 のリンクにアンカーが無い" "$work/k"
fresh; edit "$knowledge" 's/\.\.\/目的\/業務の目的\.md#結果1/..\/目的\/無い.md#結果1/'; \
  rejects "リンク先の資料が無ければ拒否" "満たす結果 が指す資料が無い" "$work/k"
fresh; edit "$purpose" 's/^## 満たす結果[^\n]*\n/$&\n### 結果3　受付担当者は、入室を断った理由を示せる\n\n**成り立つこと** 断った相手に理由が一つ示される。\n/m'; \
  rejects "指す決まりの無い結果を拒否" "「結果3　受付担当者は、入室を断った理由を示せる」を指す決まりが無い" "$work/k"
fresh; edit "$knowledge" 's/^## 入室を認めるか$/## 入室を認めるか\n\n満たす結果：[結果9　無い結果](..\/目的\/業務の目的.md#結果9無い結果)/m'; \
  rejects "リンク先に無い結果を指すと拒否" "満たす結果 が指す結果が無い" "$work/k"

# 境界例
# 渡したディレクトリの外にある結果は照合できないので、未確認にして合否を変えない。
fresh; cp -R "$fixtures/目的" "$work/外"
edit "$persistence" 's/\.\.\/目的\/業務の目的\.md/..\/..\/外\/業務の目的.md/g'
accepts "渡したディレクトリの外にある結果への参照は未確認として通す" "$work/k"
fresh; cp -R "$fixtures/目的" "$work/外"
edit "$knowledge" 's/\.\.\/目的\/業務の目的\.md/..\/..\/外\/業務の目的.md/g'
edit "$persistence" 's/\.\.\/目的\/業務の目的\.md/..\/..\/外\/業務の目的.md/g'
rejects "渡したディレクトリの中の結果が指されなければ拒否" "を指す決まりが無い" "$work/k"
fresh; exits "結果の見出しを持つ資料が無ければ exit 2" 2 "$work/k/決まり"
exits "ディレクトリでなければ exit 2" 2 "$knowledge"
exits "引数が無ければ exit 2" 2

printf '\noutcome_links.py: %d passed, %d failed\n' "$passed" "$failed"
[ "$failed" -eq 0 ]
