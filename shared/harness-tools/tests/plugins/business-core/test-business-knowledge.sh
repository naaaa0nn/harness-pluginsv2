#!/usr/bin/env bash
# business_knowledge.py（formulate-business-knowledge が保存した業務知識に一回かける検査）を、正例・反例・境界例で確かめる。
# fixture は fixtures/business-knowledge/ にあり、反例は一時ディレクトリへ写した fixture を一か所だけ変えて作る。
# 反例の合格述語は「検査が違反として exit 1 を返し、診断に決まった文言が出る」だけにする。
set -uo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../../.." && pwd)
TEST_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
checker="$ROOT/plugins/business-core/skills/formulate-business-knowledge/scripts/business_knowledge.py"
fixtures="$TEST_DIR/fixtures/business-knowledge"
passed=0 failed=0
pass() { printf 'PASS: %s\n' "$1"; passed=$((passed + 1)); }
fail() { printf 'FAIL: %s\n' "$1"; failed=$((failed + 1)); }
for cmd in python3 perl rg find; do
  command -v "$cmd" >/dev/null 2>&1 || { echo "[error] command $cmd が無い" >&2; exit 2; }
done
export PYTHONDONTWRITEBYTECODE=1
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
owner="$work/k/予約/business-knowledge.md"
user="$work/k/入室/business-knowledge.md"

fresh() { rm -rf "$work/k"; mkdir -p "$work/k"; cp -R "$fixtures"/. "$work/k/"; }
accepts() { local name=$1; shift; python3 "$checker" "$@" >/dev/null 2>&1 && pass "$name" || fail "$name"; }
rejects() {
  local name=$1 expected=$2; shift 2
  local output status
  output=$(python3 "$checker" "$@" 2>&1); status=$?
  if [ "$status" -eq 1 ] && rg -F -- "$expected" <<< "$output" >/dev/null; then pass "$name"; else fail "${name}（exit ${status}）"; fi
}
unverified() {
  local name=$1; shift
  local output status
  output=$(python3 "$checker" "$@" 2>&1); status=$?
  if [ "$status" -eq 0 ] && python3 "$TEST_DIR/assert-unverified.py" "$work/k/無い/business-knowledge.md" <<< "$output"; then pass "$name"; else fail "${name}（exit ${status}）"; fi
}
edit() { perl -0pi -e "$2" "$1"; }

# 正例
fresh; accepts "持ち主の資料の正例" check "$owner"
fresh; accepts "前提で持ち主を指す資料の正例" check "$user"
fresh; accepts "前提のリンク先がある資料の組の正例" check-set "$owner" "$user"

examples="$ROOT/plugins/business-core/internal/worked-examples/examples"
example_count=0
while IFS= read -r -d '' example; do
  example_count=$((example_count + 1))
  output=$(python3 "$checker" check "$example")
  if [ "$?" -eq 0 ]; then
    pass "同梱見本 $example"
  else
    fail "同梱見本 $example"
    printf '%s\n' "$output"
  fi
done < <(find "$examples" -type f -name '*の業務知識.md' -print0)
[ "$example_count" -gt 0 ] || fail "同梱見本が見つからない"

# 固定の節の有無と順
fresh; edit "$owner" 's/^## BDD — 取り消す$/## BDD/m'; accepts "固定の節の補足を省いた資料を通す" check "$owner"
fresh; edit "$owner" 's/^## いつも成り立つこと\n.*?(?=^## )//ms'; rejects "固定の節が無い資料を拒否" "「## いつも成り立つこと」の節が無い" check "$owner"
fresh; edit "$owner" 's/^(## はじめに\n.*?)(?=^## )(## 概念と、その関わり\n.*?)(?=^## )/$2$1/ms'; rejects "固定の節の順が違う資料を拒否" "「はじめに」が「概念と、その関わり」より後にある" check "$owner"
fresh; edit "$owner" 's/^## 人がすると起きること\n.*?(?=^## )//ms'; rejects "真ん中の節が一つも無い資料を拒否" "が一つも無い" check "$owner"
fresh; edit "$owner" 's/^## まだ決まっていないこと$/## 確かめたこと\n\n本文。\n\n$&/m'; rejects "真ん中の場所の外にある見出しを拒否" "固定の節に無い見出し「確かめたこと」" check "$owner"
fresh; edit "$owner" 's/^## いつも成り立つこと$/## 空き方の一覧\n\n本文。\n\n$&/m'; accepts "真ん中の節をいくつ置いても、どんな名前でも通す" check "$owner"
fresh; edit "$owner" 's/^(## いつも成り立つこと)\n.*?(?=^## )/$1\n\n該当なし\n\n/ms'; rejects "理由の無い該当なしを拒否" "「該当なし」に理由が無い" check "$owner"

# 図
fresh; edit "$owner" 's/ : 取り消す$//m'; rejects "きっかけの無い状態の移りを拒否" "状態の移りにきっかけが無い" check "$owner"

# BDD と参照
fresh; edit "$user" 's/\[会議室の予約の業務知識\]/[BDD-ROOM-RESERVATION-999]/'; rejects "リンク先に無い BDD ID を拒否" "参照した資料に BDD-ROOM-RESERVATION-999 が無い" check-set "$owner" "$user"
fresh; edit "$user" 's/\[会議室の予約の業務知識\]/[BDD-ROOM-RESERVATION-0001]/'; accepts "リンクで指定した資料の BDD ID を桁違いでも照合できる" check "$user"
fresh; edit "$owner" 's/^(### \[BDD-ROOM-RESERVATION-001\][^\n]*\n.*?)(```gherkin.*?```)/$1$2\n\n$2/ms'; rejects "一つの ID に二つの Gherkin ブロックがあると拒否" "一件の BDD に gherkin のブロックを一つ置く" check "$owner"
fresh; edit "$owner" 's/^### \[BDD-ROOM-RESERVATION-001\] /### /m'; rejects "ID のない Gherkin ブロックを拒否" "Gherkin ブロックに対応する BDD ID が無い" check "$owner"
fresh; edit "$owner" 's/^## BDD — 取り消す\n.*(?=^## まだ決まっていないこと)/## BDD\n\n該当なし。この資料で定めるのは値の成立範囲である。\n\n/ms'; accepts "BDD の節に理由付きの該当なしを一行で置ける" check "$owner"
fresh; edit "$user" 's#\.\./予約/business-knowledge\.md#../無い/business-knowledge.md#g'; unverified "前提のリンク先が無ければ未確認として通す" check-set "$user"
fresh; edit "$owner" 's/^(When: [^\n]*\n)/$1Then: 取り消される\nWhen: もう一度予約する\n/m'; rejects "二つの When を持つシナリオを拒否" "When が二つ以上ある" check "$owner"
fresh; edit "$owner" 's/BDD-ROOM-RESERVATION-002/BDD-ROOM-RESERVATION-0001/'; rejects "桁の違う同じシナリオ番号を拒否" "業務シナリオの番号が" check "$owner"
fresh; edit "$owner" 's/BDD-ROOM-RESERVATION-002/BDD-ROOM-RESERVATION-000/'; rejects "シナリオ番号の 0 を拒否" "業務シナリオの番号が 0 である" check "$owner"

# 引数
python3 "$checker" check >/dev/null 2>&1; [ $? -eq 2 ] && pass "引数の無い呼び出しは exit 2" || fail "引数の無い呼び出しの終了code"
fresh; python3 "$checker" check "$owner" "$user" >/dev/null 2>&1; [ $? -eq 2 ] && pass "check に二本渡すと exit 2" || fail "check に二本渡したときの終了code"
python3 "$checker" check "$work/無い.md" >/dev/null 2>&1; [ $? -eq 2 ] && pass "読めない資料は exit 2" || fail "読めない資料の終了code"

printf '\nbusiness_knowledge.py: %d passed, %d failed\n' "$passed" "$failed"
[ "$failed" -eq 0 ]
