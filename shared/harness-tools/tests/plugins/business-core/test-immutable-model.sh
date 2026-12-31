#!/usr/bin/env bash
# immutable_model.py（formulate-persistence の保存設計を検査）を、正例・反例・境界例で確かめる。
# fixture は fixtures/command-data-model/ にあり、反例は一時ディレクトリへコピーした fixture を一か所だけ変えて作る。
# 反例の合格述語は「検査が違反として exit 1 を返し、診断に決まった文言が出る」だけにする。exit 2（入力を読めない）を拒否と誤認しない。
set -uo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../../.." && pwd)
TEST_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
real="$ROOT/plugins/product-development/business-core/skills/formulate-persistence/scripts/immutable_model.py"
# 表を変えるテストは、変えた表から ER 図を描き直してから検査する。er.md と ER 図の有無のテストは描き直さない。
checker="$TEST_DIR/check-with-er.py"
fixtures="$TEST_DIR/fixtures/command-data-model"
passed=0 failed=0
pass() { printf 'PASS: %s\n' "$1"; passed=$((passed + 1)); }
fail() { printf 'FAIL: %s\n' "$1"; failed=$((failed + 1)); }
for cmd in python3 perl rg; do
  command -v "$cmd" >/dev/null 2>&1 || { echo "[error] command $cmd が無い" >&2; exit 2; }
done
export PYTHONDONTWRITEBYTECODE=1
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# fresh: fixture を一時ディレクトリへコピーし直す。
fresh() { rm -rf "$work/m"; mkdir -p "$work/m"; cp -R "$fixtures"/. "$work/m/"; }
cp -R "$TEST_DIR/fixtures/business-knowledge" "$work/"
# accepts <名前> <資料...>: exit 0 なら合格。
accepts() { local name=$1; shift; python3 "$checker" check "$@" >/dev/null 2>&1 && pass "$name" || fail "$name"; }
# rejects <名前> <診断の文言> <資料...>: exit 1 で、診断に文言が出れば合格。
rejects() {
  local name=$1 expected=$2; shift 2
  local output status
  output=$(python3 "$checker" check "$@" 2>&1); status=$?
  if [ "$status" -eq 1 ] && rg -F -- "$expected" <<< "$output" >/dev/null; then pass "$name"; else fail "${name}（exit ${status}）"; fi
}
# edit <perl の置換>: 一時ディレクトリの valid.md を書き換える。
edit() { perl -0pi -e "$1" "$work/m/valid.md"; }

fresh; accepts "構造の正例" "$work/m/valid.md"
fresh; accepts "技術処理単独の資料の正例" "$work/m/technical-only.md"
fresh; edit 's/^<!-- 保存規約: 基底イベント -->\n//m; s/reservation_base_events/reservation_history/g; s/\boccurred_at\b/effective_at/g; s/(\| `effective_at` \| timestamptz \| 不可 \|  \| 起きた時点 \|)/$1\n| `recorded_at` | timestamptz | 不可 |  | 記録した時点 |/'; accepts "規約を選ばない資料は独自のテーブル名と二時点を使える" "$work/m/valid.md"
edit 's/\| 種類 \|/| 保存の形 |/'; rejects "規約を選ばない資料も分類の一覧の形を検査する" "分類の一覧が0個ある" "$work/m/valid.md"
fresh; accepts "持ち主を参照する資料との組の正例" "$work/m/valid.md" "$work/m/reader.md"
fresh; accepts "条件付きNULL・状態・削除フラグを含むだけでは拒まない" "$work/m/conditional-null.md"
fresh; edit 's/\| 種類 \|/| 保存の形 |/'; rejects "列名が契約と違う分類の一覧を拒否" "分類の一覧が0個ある" "$work/m/valid.md"
fresh; rejects "性質が派生のテーブルを拒否" "許可値ではない: 派生" "$work/m/derived.md"
fresh; rejects "未分類のテーブルを拒否" "定義したテーブルが分類の一覧にも参照の一覧にも無い" "$work/m/unclassified.md"
fresh; edit 's/`occurred_at` \| timestamptz \| 不可 \|  \| 要求した時点/`requested_at` | timestamptz | 不可 |  | 要求した時点/'; rejects "occurred_at の無い技術イベントを拒否" "occurred_at の列が無い" "$work/m/valid.md"
fresh; edit 's/(\| `reason` \| text \| 不可 \|  \| 取消の理由 \|)/$1\n| `occurred_at` | timestamptz | 不可 |  | 取り消した時点 |/'; rejects "occurred_at を持つ詳細イベントを拒否" "詳細イベントが occurred_at の列を持つ" "$work/m/valid.md"
fresh; edit 's/(\| `reason` \| text \| 不可 \|  \| 取消の理由 \|)/$1\n| `cancelled_at` | timestamptz | 不可 |  | 取り消した時点 |/'; accepts "名前が _at で終わるだけの詳細イベントの列は拒まない" "$work/m/valid.md"
fresh; edit 's/(\| `occurred_at` \| timestamptz \| 不可 \|  \| 起きた時点 \|)/$1\n| `recorded_at` | timestamptz | 不可 |  | 記録した時点 |/'; accepts "名前が _at で終わるだけの基底イベントの列は拒まない" "$work/m/valid.md"
fresh; edit 's/reservation_base_events/reservation_header/g'; rejects "_events で終わらないイベントのテーブルを拒否" "_events で終わらない" "$work/m/valid.md"
fresh; edit 's/\n\| `version` \| bigint \| 不可 \|  \| 予約の中の順序 \|//'; rejects "通し番号の列の無い基底イベントを拒否" "基底イベントに、確定順の通し番号を表す" "$work/m/valid.md"
fresh; edit 's/\n\| `current_version` [^\n]*//'; accepts "導出した現在の version を論理リソースに要求しない" "$work/m/valid.md"
fresh; edit 's/\n\| `status` \| text \| 不可 \|  \| 今の状態 \|//'; accepts "導出した現在状態を論理リソースに要求しない" "$work/m/valid.md"
fresh; edit 's/\n    reservations \|\|[^\n]*//'; rejects "リソースと結ばれていない基底イベントを拒否" "イベント以外の業務のテーブルと結ばれていない" "$work/m/valid.md"
fresh; edit 's/\n\| 技術 \| `cancel_notice_succeeded_events`[^\n]*//; s/\n### `cancel_notice_succeeded_events`.*?(?=\n```mermaid)//s; s/\n    \w+ \|\|--o\| cancel_notice_succeeded_events [^\n]*//g'; accepts "要求と完了の形を一律に強制しない" "$work/m/valid.md"
fresh; edit 's/\n\| `version` \| bigint \| 不可 \|  \| 要求の中の回収の順序 \|//'; accepts "回収の version を一律に強制しない" "$work/m/valid.md"
fresh; edit 's/(\| `reason` \| text \| 不可 \|  \| 取消の理由 \|)/$1\n| `refund_due_on` | date | 不可 |  | 返金の期限 |/'; accepts "詳細イベントの日付の列は拒まない" "$work/m/valid.md"
fresh; edit 's/^## 予約と出来事の関係$/## 予約と二つのイベントのテーブル/m'; accepts "ひな形に無い見出しの文言は問わない" "$work/m/valid.md"
fresh; printf '\n| 性質 | 論理テーブル | 種類 | 根拠 |\n|---|---|---|---|\n' >> "$work/m/valid.md"; rejects "分類の一覧が二つある資料を拒否" "分類の一覧が2個ある" "$work/m/valid.md"
fresh; edit 's/(### `reservation_cancelled_events`[^\n]*\n\n(?:[^\n|]+\n)+)\n\| 列 .*?\n(?=\n### )/$1/s'; rejects "列の一覧の無いテーブルを拒否" "分類したテーブルに列の一覧が無い" "$work/m/valid.md"
fresh; edit 's/(## 論理テーブル\n)/$1\n| 列 | 型 | NULL | キー | 意味 |\n|---|---|---|---|---|\n| `note` | text | 不可 |  | メモ |\n/'; rejects "定義の見出しの外の列の一覧を拒否" "列の一覧がテーブルの定義の見出しの下に無い" "$work/m/valid.md"
fresh; edit 's/\| `reason` \| text \| 不可 \|  \|/| `reason` | text | 不可 | 主キー |/'; rejects "許されないキーの欄を拒否" "列の行が" "$work/m/valid.md"
fresh; edit 's/(\nerDiagram\n)/$1    rooms ||--o{ reservations : "予約した会議室"\n/'; rejects "分類にも参照にも無いテーブルを結ぶ関係を拒否" "ER 図の実体が分類の一覧にも参照の一覧にも無い" "$work/m/valid.md"
fresh; printf '\n```mermaid\nflowchart TD\n  A --> B\n```\n' >> "$work/m/valid.md"; accepts "保存する事実を示す Mermaid 図を置ける" "$work/m/valid.md"
rm "$work/m/valid.assets/model.drawio.svg"; rejects "実在しない図の参照を拒否" "図の参照先のファイルが無い" "$work/m/valid.md"
# ER 図の有無: テーブルや関係の数に関係なく要る
for name in valid technical-only conditional-null; do
  fresh; python3 "$real" check "$work/m/$name.md" >/dev/null 2>&1 && pass "描き直さない $name.md を通す" || fail "描き直さない $name.md"
done
fresh; perl -0pi -e 's/```mermaid\nerDiagram\n.*?\n```\n//s' "$work/m/conditional-null.md" "$work/m/er.md"
for name in conditional-null er; do
  output=$(python3 "$real" check "$work/m/$name.md" 2>&1); status=$?
  [ "$status" -eq 1 ] && rg -F '"ER 図が無い"' <<< "$output" >/dev/null && pass "ER 図の無い $name.md を拒否" || fail "ER 図の無い $name.md（exit ${status}）"
done
# ER 図: 列と関係を省略しない
edit_er() { perl -0pi -e "$1" "$work/m/er.md"; }
fresh; accepts "列と関係を省略しない ER 図を通す" "$work/m/er.md"
fresh; edit_er 's/reservations \|\|--o\{ entries : "予約した部屋へ入る"/entries }o--|| reservations : "入る部屋の予約"/; s/reservations\["[^"]*"\] \{/reservations {/'; accepts "関係の向き、関係の名前、表示名の書き方だけが違う ER 図を通す" "$work/m/er.md"
fresh; perl -0pi -e 's/\| `entry_id` \| uuid \| 不可 \| PK \| 入室 \|/| `entry_id` | uuid | 不可 | PK、UK | 入室 |/; s/uuid entry_id PK "NOT NULL。入室"/uuid entry_id UK, PK "NOT NULL。入室"/' "$work/m/er.md"; accepts "キーの並びだけが違う ER 図を通す" "$work/m/er.md"
fresh; edit_er 's/\n        bigint current_version [^\n]*//'; rejects "列を省いた ER 図を拒否" "ER 図に無い列がある" "$work/m/er.md"
fresh; edit_er 's/(reservations\["[^"]*"\] \{\n[^\n]*\n)/$1        text room_code "部屋"\n/'; rejects "読む列に無い属性を載せた ER 図を拒否" "列の一覧か読む列に無い属性がある" "$work/m/er.md"
fresh; edit_er 's/uuid entry_id PK "NOT NULL。入室"/uuid entry_id "NOT NULL。入室"/'; rejects "キーを省いた ER 図を拒否" "ER 図の型かキーが列の一覧と違う" "$work/m/er.md"
fresh; edit_er 's/text event_type "NOT NULL。種類"/integer event_type "NOT NULL。種類"/'; rejects "型の違う ER 図を拒否" "ER 図の型かキーが列の一覧と違う" "$work/m/er.md"
fresh; edit_er 's/\n    reservations \|\|--o\{ entries [^\n]*//'; rejects "関係を省いた ER 図を拒否" "FK の列があるのに、相手との関係が ER 図に無い" "$work/m/er.md"
fresh; edit_er 's/(\n    entries\[)/\n    reservations ||--o{ entry_base_events : "FK の無い関係"$1/'; rejects "FK の列の無い関係を載せた ER 図を拒否" "ER 図の関係に対応する FK の列が無い" "$work/m/er.md"
fresh; perl -0pi -e 's/\| `reservation_id` \| uuid \| 不可 \| FK \|/| `reservation_id` | uuid | 不可 |  |/; s/uuid reservation_id FK/uuid reservation_id/' "$work/m/er.md"; rejects "表と図の両方で FK を省いた関係を拒否" "ER 図の関係に対応する FK の列が無い" "$work/m/er.md"
fresh; edit_er 's/\n    reservations \|\|[^\n]*//; s/\n    reservations\["[^"]*"\] \{\n.*?\n    \}//s'; rejects "FK の相手の参照を丸ごと省いた ER 図を拒否" "FK の相手になる参照が ER 図に無い" "$work/m/er.md"
add_reference() { perl -0pi -e 's/(\n\| `reservations` \| `reservation_id`[^\n]*)/$1\n| `rooms` | `room_code` | 範囲の外: 「会議室」（設備の資料） |/' "$work/m/er.md"; }
fresh; add_reference; accepts "FK でつながらない参照を一覧だけに置く資料を通す" "$work/m/er.md"
fresh; add_reference; edit_er 's/(\n```\n\n## 論理テーブル)/\n    rooms {\n        text room_code PK "NOT NULL。部屋"\n    }$1/'; rejects "FK でつながらない参照を載せた ER 図を拒否" "FK でつながらない参照を ER 図に載せている" "$work/m/er.md"
fresh; edit_er 's/"NOT NULL。種類"/"種類"/'; rejects "NULL の可否を示さない説明を拒否" "でも始まらない" "$work/m/er.md"
fresh; edit_er 's/\n    reservations\["[^"]*"\] \{\n.*?\n    \}//s'; rejects "参照するテーブルを省いた ER 図を拒否" "ER 図にテーブルの属性が無い" "$work/m/er.md"
fresh; edit_er 's/(\n```\n\n## 論理テーブル)/\n    rooms {\n        text room_code PK "部屋"\n    }$1/'; rejects "表に無い実体を載せた ER 図を拒否" "ER 図の実体が分類の一覧にも参照の一覧にも無い" "$work/m/er.md"
fresh; edit_er 's/(\n    entries\[)/\n    entries -- entry_base_events$1/'; rejects "読めない行を含む ER 図を拒否" "ER 図の行を読めない" "$work/m/er.md"
fresh; perl -0pi -e 's/`reservation_id`、`status`/未定/; s/\n    reservations \|\|[^\n]*//' "$work/m/er.md"; rejects "未定の参照を載せた ER 図を拒否" "読む列が「未定」の参照を ER 図に載せている" "$work/m/er.md"
fresh; perl -0pi -e 's/`reservation_id`、`status`/`reservation_id`、`guest_name`/' "$work/m/reader.md"; rejects "持ち主の列の一覧に無い読む列を拒否" "読む列が持ち主の列の一覧に無い" "$work/m/reader.md"
fresh; perl -0pi -e 's/\(valid\.md\)/(missing.md)/' "$work/m/reader.md"
output=$(python3 "$checker" check "$work/m/reader.md" 2>&1); status=$?
[ "$status" -eq 0 ] && python3 "$TEST_DIR/assert-unverified.py" "$work/m/missing.md" <<< "$output" && pass "まだ無い持ち主は未確認として報告し、合否に数えない" || fail "まだ無い持ち主の扱い（exit ${status}）"
fresh; perl -0pi -e 's/reservation_base_events/room_base_events/g' "$work/m/derived.md"; accepts "残りの引数の資料の違反では判定する資料を落とさない" "$work/m/valid.md" "$work/m/derived.md"
fresh; edit 's/(\| 業務 \| `reservations` [^\n]*\n)/$1| 技術 | `external_accounts` | リソース | 認証の識別子を失うと利用を続けられない（品質要求） |\n/; s/(### `reservations`)/### `external_accounts`（外部の認証とのひも付け）\n\n種類：リソース。\nひも付け。\n\n| 列 | 型 | NULL | キー | 意味 |\n|---|---|---|---|---|\n| `external_subject` | text | 不可 | PK | 外部の認証の識別子 |\n| `user_id` | uuid | 不可 |  | 利用者 |\n\n$1/'; accepts "技術のリソースは status と current_version を求めない" "$work/m/valid.md"
fresh; perl -0pi -e 's/(\| 業務 \| `entries`[^\n]*\n)/$1| 業務 | `reservations` | ロングタームイベント | 入室の業務知識 |\n/; s/\n\| `reservations` \| `reservation_id`、`status` \|[^\n]*//; s/^(### `entries`)/### `reservations`（予約）\n\n種類：ロングタームイベント。\n予約。\n\n| 列 | 型 | NULL | キー | 意味 |\n|---|---|---|---|---|\n| `reservation_id` | uuid | 不可 | PK | 予約 |\n\n$1/m' "$work/m/reader.md"
rejects "残りの引数の資料も同じテーブルを分類していれば判定する資料で拒否" "同じテーブルをほかの資料も分類している" "$work/m/valid.md" "$work/m/reader.md"
for invalid in BDD-CDM-001 BDD-ROOM-RESERVATION-CDM-001 BDD-001 BDD-ROOM-RESERVATION-01; do
  fresh; perl -0pi -e "s/BDD-ROOM-RESERVATION-001/$invalid/" "$work/m/technical-only.md"
  rejects "永続化の見出しで $invalid を拒否" "BDD の見出しが" "$work/m/technical-only.md"
done
fresh; perl -0pi -e 's/\z/
### [BDD-ROOM-RESERVATION-001] 重複した見出し
/' "$work/m/technical-only.md"
rejects "永続化の重複 ID を拒否" "BDD-ROOM-RESERVATION-001 が資料の中で重複している" "$work/m/technical-only.md"

fresh; perl -0pi -e 's/\(valid\.md\)/(missing.md)/; s/`reservation_id`、`status`/未定/; s/\n    reservations \|\|[^\n]*//' "$work/m/reader.md"
output=$(python3 "$checker" check "$work/m/reader.md" 2>&1); status=$?
[ "$status" -eq 0 ] && python3 "$TEST_DIR/assert-unverified.py" "$work/m/missing.md" <<< "$output" && pass "持ち主の資料が無い間の未定の参照は未確認として通す" || fail "持ち主の資料が無い間の未定の参照（exit ${status}）"
output=$(python3 "$checker" check-set "$work/m/valid.md" "$work/m/reader.md" 2>&1); status=$?
[ "$status" -eq 0 ] && python3 "$TEST_DIR/assert-unverified.py" "$work/m/missing.md" <<< "$output" && pass "複数資料の検査でも持ち主の欠けは未確認にとどめる" || fail "複数資料の未確認（exit ${status}）"
fresh; perl -0pi -e 's/`reservation_id`、`status`/未定/; s/\n    reservations \|\|[^\n]*//' "$work/m/reader.md"; rejects "持ち主の資料があるのに残った未定を拒否" "持ち主の資料があるのに「未定」のまま残っている" "$work/m/reader.md"
fresh; perl -0pi -e 's/`reservation_id`、`status`/未定/' "$work/m/reader.md"; rejects "未定の参照を関係で結んだ資料を拒否" "読む列が「未定」の参照を ER 図に載せている" "$work/m/reader.md"
fresh; edit 's/(\| 技術 \| `cancel_notice_succeeded_events`[^\n]*\n)/$1| 技術 | `cancel_notice_batch_completed_events` | イベント | 取消を知らせる要求 |\n/; s/(### `reservations`)/### `cancel_notice_batch_completed_events`（単位の完了）\n\n種類：イベント。\n単位を終えた事実。\n\n| 列 | 型 | NULL | キー | 意味 |\n|---|---|---|---|---|\n| `batch_id` | uuid | 不可 | PK | 単位 |\n| `occurred_at` | timestamptz | 不可 |  | 終えた時点 |\n\n$1/'; accepts "単位の集合を別のテーブルに置かない型を許す" "$work/m/valid.md"
fresh; edit 's/(\| `reason` \| text \| 不可 \|  \| 取消の理由 \|)/$1\n| `room_code` | text | 不可 |  | 会議室 |/'
output=$(python3 "$checker" check "$work/m/valid.md" 2>&1); status=$?
[ "$status" -eq 0 ] && rg -F '"warning": "reservations.room_code"' <<< "$output" >/dev/null && pass "リソースと詳細イベントの同じ名前の列は警告にとどめる" || fail "複製の警告（exit ${status}）"
fresh; python3 "$checker" check-set "$work/m/valid.md" "$work/m/reader.md" >/dev/null 2>&1 && pass "複数資料の検査の正例" || fail "複数資料の検査の正例"
fresh; perl -0pi -e 's/\| `reservations` \| `reservation_id`、`status` \| \[[^\n]*/| 未定 | 未定 | [予約のコマンドデータモデル](missing.md) |/; s/\n    reservations \|\|[^\n]*//' "$work/m/reader.md"
output=$(python3 "$checker" check "$work/m/reader.md" 2>&1); status=$?
[ "$status" -eq 0 ] && python3 "$TEST_DIR/assert-unverified.py" "$work/m/missing.md" <<< "$output" && pass "テーブル名も未定の参照は未確認として通す" || fail "テーブル名も未定の参照（exit ${status}）"
fresh; perl -0pi -e 's/\| `reservations` \| (`reservation_id`、`status`) \|/| 未定 | $1 |/' "$work/m/reader.md"; rejects "テーブル名が未定なのに読む列を書いた参照を拒否" "テーブル名が「未定」なのに読む列が書かれている" "$work/m/reader.md"
fresh; perl -0pi -e 's/\[予約のコマンドデータモデル\]\(valid\.md\)/範囲の外: [要件](..\/要件.md)/' "$work/m/reader.md"; accepts "範囲の外の持ち主の参照は照合しない" "$work/m/reader.md"
python3 "$checker" check-set "$work/m/reader.md" >/dev/null 2>&1 && pass "範囲の外の持ち主は複数資料の検査でも違反に数えない" || fail "範囲の外の持ち主の複数資料の検査"
fresh; edit_er 's/(reservations\["[^"]*"\] \{\n[^\n]*\n        text status )"NOT NULL。/$1"NULL可。/'; rejects "持ち主の NULL と違う参照の説明を拒否" "ER 図の説明の頭が持ち主の列の一覧の NULL と違う" "$work/m/er.md"
# 列の一覧: SQL の型名、NULL の可否、取りうる値
edit_null() { perl -0pi -e "$1" "$work/m/conditional-null.md"; }
fresh; edit 's/\| `room_code` \| text \|/| `room_code` | 文字列 |/'; rejects "論理の型を拒否" "型が SQL の型名の形になっていない" "$work/m/valid.md"
fresh; edit 's/\| `room_code` \| text \|/| `room_code` | varchar(20) |/'; rejects "長さを付けた型を拒否" "型が SQL の型名の形になっていない" "$work/m/valid.md"
fresh; edit 's/\| `room_code` \| text \|/| `room_code` | character varying |/; s/\| `reason` \| text \|/| `reason` | varchar array |/'; accepts "空白を含む型名と配列の型を通す" "$work/m/valid.md"
fresh; edit 's/\| `room_code` \| text \| 不可 \|/| `room_code` | text | 任意 |/'; rejects "可・不可でない NULL の欄を拒否" "列の行が" "$work/m/valid.md"
fresh; edit 's/\| `reservation_id` \| uuid \| 不可 \| PK \|/| `reservation_id` | uuid | 可 | PK |/'; rejects "NULL を許す主キーを拒否" "主キーの列が NULL を許している" "$work/m/valid.md"
fresh; edit_null 's/\| 列 \| 型 \| NULL \| キー \| 意味 \|\n\|---\|---\|---\|---\|---\|/| 列 | 型 | キー | 意味 |\n|---|---|---|---|/; s/ \| (?:不可|可) \|/ |/g'; rejects "NULL の欄の無い旧い列の一覧を拒否" "分類したテーブルに列の一覧が無い" "$work/m/conditional-null.md"
fresh; perl -0pi -e 's/\| `current_version` \| bigint \| 不可 \|/| `current_version` | bigint | 可 |/' "$work/m/er.md"; rejects "NULL を許す列の説明が NOT NULL で始まる ER 図を拒否" "ER 図の説明の頭が列の一覧の NULL と違う" "$work/m/er.md"
fresh; edit_er 's/bigint current_version "NOT NULL。反映済みの最後の version"/bigint current_version "NULL可。反映済みの最後の version"/'; rejects "NULL を許さない列の説明が NULL可 で始まる ER 図を拒否" "ER 図の説明の頭が列の一覧の NULL と違う" "$work/m/er.md"
fresh; perl -0pi -e 's/\| `current_version` \| bigint \| 不可 \|/| `current_version` | bigint | 可 |/; s/bigint current_version "NOT NULL。反映済みの最後の version"/bigint current_version "NULL可。反映済みの最後の version"/' "$work/m/er.md"; accepts "NULL を許す列は NULL可、許さない列は NOT NULL で説明を始める ER 図を通す" "$work/m/er.md"
fresh; edit_null 's/値：`active`（有効）、`completed`（完了）/値：active、completed/'; rejects "読めない取りうる値の並びを拒否" "取りうる値の並びを読めない" "$work/m/conditional-null.md"
fresh; edit_null 's/\*\*completed\*\*/**done**/'; rejects "並べた値に無い BDD の値を拒否" "取りうる値に無い値がある: done" "$work/m/conditional-null.md"
fresh; edit_null 's/\| S-1 \| active \| ― \| false \|/| S-1 | active | ― | ― |/'; rejects "NULL を許さない列の ― を拒否" "NULL を許さない列に「―」がある" "$work/m/conditional-null.md"
fresh; edit_null 's/値：`active`（有効）、`completed`（完了）/値：`active`、`completed`/'; accepts "業務の言葉を添えない値の並びも読む" "$work/m/conditional-null.md"
# ER 図の取りうる値: 列の一覧の「値：」と同じ値と業務の言葉を同じ順に並べる
rejects_values() { # <名前> <診断の文言> <perl の置換>
  local output status
  fresh; edit_null "$3"; output=$(python3 "$real" check "$work/m/conditional-null.md" 2>&1); status=$?
  [ "$status" -eq 1 ] && rg -F -- "$2" <<< "$output" >/dev/null && pass "$1" || fail "$1（exit ${status}）"
}
rejects_values "取りうる値を一つ省いた ER 図を拒否" "ER 図の説明の末尾が、列の一覧の取りうる値と違う" 's/\|completed（完了）"/"/'
rejects_values "列の一覧に無い値を足した ER 図を拒否" "ER 図の説明の末尾が、列の一覧の取りうる値と違う" 's/\|completed（完了）"/|completed（完了）|deleted（削除済み）"/'
rejects_values "業務の言葉を省いた ER 図を拒否" "ER 図の説明の末尾が、列の一覧の取りうる値と違う" 's/\|completed（完了）"/|completed"/'
rejects_values "業務の言葉の違う ER 図を拒否" "ER 図の説明の末尾が、列の一覧の取りうる値と違う" 's/\|completed（完了）"/|completed（終了）"/'
rejects_values "値を並べない列に値を並べた ER 図を拒否" "列の一覧に取りうる値が無いのに" 's/その他はNULL"/その他はNULL。a|b"/'
# BDD の節: 読めない BDD を黙って飛ばさない
edit_tech() { perl -0pi -e "$1" "$work/m/technical-only.md"; }
fresh; edit_tech 's/^### \[BDD-ROOM-RESERVATION-00(\d)\] /### 永続化シナリオ$1　/mg'; rejects "BDD の節の型で読めない見出しを拒否" "BDD の節の第3レベルの見出しを BDD として読めない" "$work/m/technical-only.md"
fresh; edit_tech 's/^### \[BDD-ROOM-RESERVATION-001\] /### BDD-CDM-001 /m'; rejects "角括弧の無い BDD の見出しを拒否" "BDD の節の第3レベルの見出しを BDD として読めない" "$work/m/technical-only.md"
fresh; edit_tech 's/\n### \[BDD-ROOM-RESERVATION-001\].*//s'; rejects "BDD が一件も無い資料を拒否" "BDD の節に BDD が一件も無い" "$work/m/technical-only.md"
fresh; edit_tech 's/\n### \[BDD-ROOM-RESERVATION-001\].*/\n該当なし。足す場面が無い。\n/s'; accepts "BDD が無い理由を書いた資料を通す" "$work/m/technical-only.md"
fresh; edit_tech 's/\n### \[BDD-ROOM-RESERVATION-001\].*/\n該当なし。\n/s'; rejects "BDD が無い理由の無い資料を拒否" "「該当なし」に理由が無い" "$work/m/technical-only.md"
fresh; edit_tech 's/^## BDD\n\n//m'; rejects "BDD の節の無い資料を拒否" "BDD の節（見出し『## BDD』）が0個ある" "$work/m/technical-only.md"
fresh; edit_tech 's/^(### \[BDD-ROOM-RESERVATION-002\])/## BDD\n\n$1/m'; rejects "BDD の節が二つある資料を拒否" "BDD の節（見出し『## BDD』）が2個ある" "$work/m/technical-only.md"
fresh; edit_tech 's/^(#### データの状態)/#### 起きること\n\n要求が残る。\n\n$1/mg'; accepts "BDD の中の第4レベルの見出しは BDD として読まない" "$work/m/technical-only.md"
# ER 図: 描画の調整だけを持つ前置きと行を許し、ER 図そのものは検査する
fresh; edit_er 's/```mermaid\nerDiagram/```mermaid\n---\ntitle: 入室\nconfig:\n  theme: neutral\n---\nerDiagram/'; accepts "front matter のある ER 図を通す" "$work/m/er.md"
fresh; edit_er 's/```mermaid\nerDiagram/```mermaid\n---\nconfig:\n  theme: neutral\n---\nerDiagram/; s/\n        bigint current_version [^\n]*//'; rejects "front matter のある ER 図も列を省けば拒否" "ER 図に無い列がある" "$work/m/er.md"
fresh; edit_er 's/```mermaid\nerDiagram/```mermaid\n%%{init: {"theme": "neutral"}}%%\nerDiagram/; s/\n        bigint current_version [^\n]*//'; rejects "%% の指示を前に置いた ER 図も検査する" "ER 図に無い列がある" "$work/m/er.md"
fresh; edit_er 's/```mermaid\nerDiagram/```mermaid\n---\nconfig:\n  theme: neutral\nerDiagram/'; rejects "閉じていない front matter の ER 図を拒否" "ER 図の前置きを読めない" "$work/m/er.md"
fresh; edit_er 's/(\nerDiagram\n)/$1    accTitle: 入室と予約\n    accDescr: 入室は予約を一つ指す\n    accDescr {\n        起きたことを\n        一件以上持つ\n    }\n    direction LR\n    classDef owned fill:#eef\n    class entries,entry_base_events owned\n    style reservations fill:#eee\n/'; accepts "アクセシビリティと描画の調整の行を許す" "$work/m/er.md"
fresh; edit_er 's/(\nerDiagram\n)/$1    class entries,rooms owned\n/'; rejects "表に無い実体を class で描く ER 図を拒否" "ER 図の実体が分類の一覧にも参照の一覧にも無い" "$work/m/er.md"
fresh; edit_er 's/(\n```\n\n## 論理テーブル)/\n    accDescr {\n        閉じない説明$1/'; rejects "閉じていない accDescr の ER 図を拒否" "accDescr の「{」が閉じていない" "$work/m/er.md"
# 画像のリンク先: CommonMark の書き方で読む
fresh; edit 's/\(valid\.assets\/model\.drawio\.svg\)/(<valid.assets\/model.drawio.svg>)/'; accepts "山括弧のリンク先の図を通す" "$work/m/valid.md"
fresh; cp "$work/m/valid.assets/model.drawio.svg" "$work/m/valid.assets/model with space.drawio.svg"; edit 's/\(valid\.assets\/model\.drawio\.svg\)/(<valid.assets\/model with space.drawio.svg>)/'; accepts "空白を含む山括弧のリンク先の図を通す" "$work/m/valid.md"
fresh; edit 's/\(valid\.assets\/model\.drawio\.svg\)/(<valid.assets\/no such.drawio.svg>)/'; rejects "空白を含む山括弧のリンク先が無ければ拒否" "図の参照先のファイルが無い" "$work/m/valid.md"
fresh; cp "$work/m/valid.assets/model.drawio.svg" "$work/m/valid.assets/model with space.drawio.svg"; edit 's/\(valid\.assets\/model\.drawio\.svg\)/(valid.assets\/model%20with%20space.drawio.svg)/'; accepts "パーセント符号化したリンク先の図を通す" "$work/m/valid.md"
fresh; edit 's/\(valid\.assets\/model\.drawio\.svg\)/(valid.assets\/missing.drawio.svg "題")/'; rejects "題を付けたリンク先が無ければ拒否" "図の参照先のファイルが無い" "$work/m/valid.md"
# 種類: 分類の一覧、テーブルの説明の一行目、ER 図の見出しがそろう
fresh; edit 's/\| 業務 \| `reservations` \| ロングタームイベント \|/| 業務 | `reservations` | リソース |/; s/種類：ロングタームイベント。/種類：リソース。/'; accepts "リソースを通す" "$work/m/valid.md"
fresh; edit 's/\| 業務 \| `reservations` \| ロングタームイベント \|/| 業務 | `reservations` | 現在状態 |/'; rejects "許可値でない種類を拒否し、許可値を示す" "リソース・イベント・ロングタームイベント・対応表" "$work/m/valid.md"
fresh; edit 's/\| 業務 \| `reservations` \| ロングタームイベント \|/| 業務 | `reservations` |  |/'; rejects "種類の書き忘れを拒否" "許可値ではない: （空）" "$work/m/valid.md"
fresh; edit 's/種類：ロングタームイベント。\n//'; rejects "テーブルの説明に無い種類を拒否" "テーブルの説明の最初の行が" "$work/m/valid.md"
fresh; edit 's/種類：ロングタームイベント。/種類：リソース。/'; rejects "一覧と食い違う説明の種類を拒否" "テーブルの説明の最初の行が" "$work/m/valid.md"
fresh; perl -0pi -e 's/entries\["[^"]*"\]/entries/' "$work/m/er.md"; rejects "ER 図の見出しに無い種類を拒否" "ER 図の実体の見出しに" "$work/m/er.md"
fresh; edit 's/(`cancel_notice_succeeded_events` \|) イベント \|/$1 対応表 |/; s/(### `cancel_notice_succeeded_events`[^\n]*\n\n)種類：イベント。/$1種類：対応表（`cancel_notice_requested_events` と `cancel_notice_claimed_events` をつなぐ）。/'; accepts "つなぐ相手を書いた対応表を通す" "$work/m/valid.md"
edit 's/（`cancel_notice_requested_events` と `cancel_notice_claimed_events` をつなぐ）//'; rejects "つなぐ相手の無い対応表を拒否" "対応表がつなぐ二つ以上のテーブルが書かれていないか" "$work/m/valid.md"
python3 "$checker" check >/dev/null 2>&1; [ $? -eq 2 ] && pass "引数の無い呼び出しは exit 2" || fail "引数の無い呼び出しの終了code"
python3 "$checker" check "$work/none.md" >/dev/null 2>&1; [ $? -eq 2 ] && pass "読めない資料は exit 2" || fail "読めない資料の終了code"

printf '\nimmutable_model.py: %d passed, %d failed\n' "$passed" "$failed"
[ "$failed" -eq 0 ]
