#!/usr/bin/env bash
# business_knowledge.py（formulate-business-knowledge が保存した業務知識に一回かける検査）を、正例・反例・境界例で確かめる。
# fixture は fixtures/business-knowledge/ にあり、反例は一時ディレクトリへ写した fixture を一か所だけ変えて作る。
# 反例の合格述語は「検査が違反として exit 1 を返し、診断に決まった文言が出る」だけにする。
set -uo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../../../.." && pwd)
TEST_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
checker="$ROOT/plugins/business/business-core/skills/formulate-business-knowledge/scripts/business_knowledge.py"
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
named="$work/k/入場券/business-knowledge.md"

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
fresh; accepts "名前付きの行為と短い比較表を含む正例" check "$named"
fresh; accepts "前提で持ち主を指す資料の正例" check "$user"
fresh; accepts "前提のリンク先がある資料の組の正例" check-set "$owner" "$user"

examples="$ROOT/plugins/business/business-core/skills/formulate-business-knowledge/assets/examples"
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
done < <(find "$examples" -type f -name '*.md' ! -name 'README.md' -print0)
[ "$example_count" -gt 0 ] || fail "同梱見本が見つからない"

# 資料を読んで判断する内容は検査の合否を変えない。
fresh; edit "$owner" 's/ — 誰のために何を守るか？//m'; accepts "章見出しの補足を省いた資料を通す" check "$owner"
fresh; edit "$owner" 's/^# 行為と反応[^\n]*\n\n/$&| 契機 | 結果 |\n|---|---|\n| 予約を申し出る | 利用日が確定する |\n\n/m'; accepts "行為の説明に使う二列の表を通す" check "$owner"
fresh; edit "$user" 's/^\| 無い \| どれでも \| 予約の無い人 \|/| 無い | 予約をした利用者 | 予約の無い人 |/m'; accepts "入力値の全組み合わせを宣言していない比較表を通す" check "$user"
fresh; edit "$user" 's/^## 入室する日$/## 予約している/m; s/入室する日/予約している/g'; accepts "別資料の項目と同じ名前でも通す" check-set "$owner" "$user"
fresh; edit "$user" 's/\[会議室の予約の業務知識\]/[BDD-ROOM-RESERVATION-999]/'; rejects "リンク先に無い BDD ID を拒否" "参照した資料に BDD-ROOM-RESERVATION-999 が無い" check-set "$owner" "$user"
fresh; edit "$user" 's/\[会議室の予約の業務知識\]/[BDD-ROOM-RESERVATION-0001]/'; accepts "リンクで指定した資料の BDD ID を桁違いでも照合できる" check "$user"
fresh; edit "$owner" 's/^(## \[BDD-ROOM-RESERVATION-001\][^\n]*\n.*?)(```gherkin.*?```)/$1$2\n\n$2/ms'; rejects "一つの ID に二つの Gherkin ブロックがあると拒否" "一件の BDD に gherkin のブロックを一つ置く" check "$owner"
fresh; edit "$owner" 's/^## \[BDD-ROOM-RESERVATION-001\] /## /m'; rejects "ID のない Gherkin ブロックを拒否" "Gherkin ブロックに対応する BDD ID が無い" check "$owner"
fresh; edit "$owner" 's/^(# 業務シナリオ[^\n]*\n).*/$1\n該当なし。この資料で定めるのは値の成立範囲である。\n/ms'; accepts "BDD の節に理由付きの該当なしを一行で置ける" check "$owner"

fresh; edit "$user" 's#\.\./予約/business-knowledge\.md#../無い/business-knowledge.md#g'; unverified "前提のリンク先が無ければ未確認として通す" check-set "$user"
fresh; edit "$owner" 's/^(When: [^\n]*\n)/$1Then: 取り消される\nWhen: もう一度予約する\n/m'; rejects "二つの When を持つシナリオを拒否" "When が二つ以上ある" check "$owner"
fresh; edit "$owner" 's/BDD-ROOM-RESERVATION-002/BDD-ROOM-RESERVATION-0001/'; rejects "桁の違う同じシナリオ番号を拒否" "業務シナリオの番号が" check "$owner"
fresh; edit "$owner" 's/BDD-ROOM-RESERVATION-002/BDD-ROOM-RESERVATION-000/'; rejects "シナリオ番号の 0 を拒否" "業務シナリオの番号が 0 である" check "$owner"

fresh; edit "$owner" 's/^## 状態不変条件2　/## 状態不変条件001　/m'; rejects "桁の違う同じ状態不変条件の番号を拒否" "状態不変条件の番号が" check "$owner"
fresh; edit "$owner" 's/^## 状態不変条件2　/## 状態不変条件0　/m'; rejects "状態不変条件番号の 0 を拒否" "状態不変条件の番号が 0 である" check "$owner"

# 引数
python3 "$checker" check >/dev/null 2>&1; [ $? -eq 2 ] && pass "引数の無い呼び出しは exit 2" || fail "引数の無い呼び出しの終了code"
fresh; python3 "$checker" check "$owner" "$user" >/dev/null 2>&1; [ $? -eq 2 ] && pass "check に二本渡すと exit 2" || fail "check に二本渡したときの終了code"
python3 "$checker" check "$work/無い.md" >/dev/null 2>&1; [ $? -eq 2 ] && pass "読めない資料は exit 2" || fail "読めない資料の終了code"

printf '\nbusiness_knowledge.py: %d passed, %d failed\n' "$passed" "$failed"
[ "$failed" -eq 0 ]
