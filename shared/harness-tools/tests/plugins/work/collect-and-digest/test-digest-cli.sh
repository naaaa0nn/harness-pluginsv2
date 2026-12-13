#!/usr/bin/env bash
# 収集した索引と設定から、素材の選択と共有メタデータを作る CLI を検査する。
set -uo pipefail
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../../../.." && pwd)
TMP_ROOT=$(mktemp -d "${TMPDIR:-/tmp}/collect-and-digest-test.XXXXXX") || exit 2
trap 'rm -rf "$TMP_ROOT"' EXIT
failed=0
pass() { printf 'PASS: %s\n' "$1"; }
fail() { printf 'FAIL: %s\n' "$1"; failed=1; }
ENTRY_DIR="$ROOT/plugins/work/collect-and-digest/skills"

# make-session-digest material.py: 索引からmaterialを標準出力へ返す。fileは書かない。
# 基準資料: 索引のschema（選択に必要な項目と REQUIRED_MATERIAL_KEYS）。入力: --day-index の絶対pathと --date。正規化: JSONL行ごとのparse。
# 合格述語: 対象日の完成済みroot sessionをrecordsにし、artifact.material / input_hash / target_date / session_count を返す。
# 診断: 標準出力の JSON error、exit 2 / 4。正例: 1 root session。反例: provisional、原文欠落、相対path。
# 境界例: 対象日に0件（exit 4）、fileが生成されないこと。
validate_session_digest_material_fixture() {
  local fixture="$TMP_ROOT/session-digest-material"
  local script="$ENTRY_DIR/make-session-digest/scripts/material.py"
  local status=0
  mkdir -p "$fixture/non-git" "$fixture/provisional" "$fixture/absent"
  fixture=$(cd "$fixture" && pwd -P)

  printf '%s\n' '{}' > "$fixture/source.jsonl"
  local fingerprint
  fingerprint=$(shasum -a 256 "$fixture/source.jsonl" | cut -d ' ' -f 1) || return 1
  printf '%s\n' '{"schema":1,"source":"fixture","source_id":"root","activity_dates":["2026-09-02"],"relation":"root","parent_source_id":null,"state":"quiescent","provisional":false,"source_ref":{"path":"'"$fixture/source.jsonl"'","fingerprint":"'"$fingerprint"'"},"observed_at":"2026-09-02T00:00:00Z","collector":"fixture"}' > "$fixture/2026-09-02.jsonl"
  (cd "$fixture/non-git" && python3 "$script" --day-index "$fixture/2026-09-02.jsonl" --date 2026-09-02) > "$fixture/generated.json" || status=1
  jq -e '.decision=="written" and
    (.artifact|keys|sort)==["input_hash","material","session_count","target_date"] and
    (.artifact.material|type=="array" and length==1) and
    (.artifact.material[0]|keys|sort)==["collector","display","observed_at","parent_source_id","relation","source","source_fingerprint","source_id","source_path","target_date"] and
    .artifact.material[0].display==true and
    .artifact.target_date=="2026-09-02" and .artifact.session_count==1 and
    (.artifact.input_hash|test("^[0-9a-f]{64}$")) and
    .counts.items==1' "$fixture/generated.json" >/dev/null || status=1
  # fileを書かない: fixture配下に生成物が増えていない（non-gitは空のまま）。
  [ -z "$(find "$fixture/non-git" -mindepth 1)" ] || status=1
  [ -z "$(find "$fixture" -name 'session-material-*')" ] || status=1

  # 対象日に0件なら exit 4 で止まり、空の最終資料も作らない。
  touch "$fixture/2026-09-03.jsonl"
  (cd "$fixture/non-git" && python3 "$script" --day-index "$fixture/2026-09-03.jsonl" --date 2026-09-03) >/dev/null 2>&1
  [ "$?" -eq 4 ] || status=1

  # provisionalは完成済み素材ではないため、documentへ進まず止まる（exit 2）。
  jq -c '.provisional=true' "$fixture/2026-09-02.jsonl" > "$fixture/provisional/2026-09-02.jsonl"
  (cd "$fixture/non-git" && python3 "$script" --day-index "$fixture/provisional/2026-09-02.jsonl" --date 2026-09-02) >/dev/null 2>&1
  [ "$?" -eq 2 ] || status=1

  # 反例: 原文が無い、相対path。
  jq -c '.source_ref.path="'"$fixture/absent.jsonl"'"' "$fixture/2026-09-02.jsonl" > "$fixture/absent/2026-09-02.jsonl"
  if (cd "$fixture/non-git" && python3 "$script" --day-index "$fixture/absent/2026-09-02.jsonl" --date 2026-09-02) >/dev/null 2>&1; then status=1; fi
  if (cd "$fixture" && python3 "$script" --day-index 2026-09-02.jsonl --date 2026-09-02) >/dev/null 2>&1; then status=1; fi
  return "$status"
}


validate_session_digest_material_fixture && pass "make-session-digest material.py の標準出力material・0件・provisional" || fail "make-session-digest material.py"

# digest material.py: 設定fileの1層読み取り、期間、型固定、0件 / skipped の区別
validate_digest_material() {
  local repo="$TMP_ROOT/digest-repo" status=0 out
  mkdir -p "$repo/.harness-plugins" "$repo/notes/2026-09-15" "$repo/slack"
  cp "$ENTRY_DIR/digest/assets/digest.config.example.yml" "$repo/.harness-plugins/digest.config.yml"
  printf -- '---\nsource: notes\nsource_id: a\ntitle: t\noccurred_at: 2026-09-15T10:00:00+09:00\n---\nbody\n' > "$repo/notes/2026-09-15/a.md"
  printf 'no front matter\n' > "$repo/notes/2026-09-15/b.md"
  out=$(python3 "$ENTRY_DIR/digest/scripts/material.py" list --config "$repo/.harness-plugins/digest.config.yml" --digest daily --ref 2026-09-15) || status=1
  jq -e '.count==1 and (.skipped|map(select(.reason|test("front matter")))|length)==1 and .type=="period-digest" and .from=="2026-09-15" and .to=="2026-09-15"' <<<"$out" >/dev/null || status=1
  out=$(python3 "$ENTRY_DIR/digest/scripts/material.py" list --config "$repo/.harness-plugins/digest.config.yml" --digest daily --ref 2026-09-14) || status=1
  jq -e '.count==0' <<<"$out" >/dev/null || status=1
  if python3 "$ENTRY_DIR/digest/scripts/material.py" list --config "$repo/.harness-plugins/digest.config.yml" --digest absent --ref 2026-09-15 >/dev/null 2>&1; then status=1; fi
  if python3 "$ENTRY_DIR/digest/scripts/material.py" list --config "$repo/.harness-plugins/missing.yml" --digest daily >/dev/null 2>&1; then status=1; fi
  yq -i '.digests[0].type = "tutorial"' "$repo/.harness-plugins/digest.config.yml"
  if python3 "$ENTRY_DIR/digest/scripts/material.py" list --config "$repo/.harness-plugins/digest.config.yml" --digest daily >/dev/null 2>&1; then status=1; fi
  return "$status"
}
validate_digest_material && pass "digest material.py の設定読み取り・期間・型固定・skipped" || fail "digest material.py"

# digest doc-meta.py skeleton: 共有される資料の末尾に載せる素材は、出典へ戻る値だけを持つ。
# 基準資料: doc-meta.py の SHAREABLE_MATERIAL_KEYS。入力: material.py list の items と同じ形の JSON。
# 合格述語: materials の各要素の key が date / source / title / url / occurred_at の部分集合で、path と dir を持たない。
# 診断: FAIL の行。正例: path と dir を持つ素材。反例: 素材が object の配列でない（exit 2）。
validate_doc_meta_skeleton() {
  local repo="$TMP_ROOT/doc-meta-repo" status=0 out materials
  mkdir -p "$repo/.harness-plugins"
  cp "$ENTRY_DIR/digest/assets/digest.config.example.yml" "$repo/.harness-plugins/digest.config.yml"
  out=$(python3 "$ENTRY_DIR/digest/scripts/doc-meta.py" skeleton --config "$repo/.harness-plugins/digest.config.yml" --digest daily \
    --from 2026-09-15 --to 2026-09-15 --materials '[{"path":"/home/u/notes/a.md","dir":"/home/u/notes","date":"2026-09-15","source":"notes","source_id":"a","url":"https://example.com/a","title":"t","occurred_at":"","parts":false,"bytes":1}]') || status=1
  jq -e '.materials == [{"date":"2026-09-15","source":"notes","title":"t","url":"https://example.com/a","occurred_at":""}]
      and (.labels | index("source:notes") != null)' <<<"$out" >/dev/null || status=1
  out=$(python3 "$ENTRY_DIR/digest/scripts/doc-meta.py" skeleton --config "$repo/.harness-plugins/digest.config.yml" --digest daily 2>&1)
  [ "$?" -eq 2 ] || status=1
  for materials in '"x"' '[]' '['; do
    out=$(python3 "$ENTRY_DIR/digest/scripts/doc-meta.py" skeleton --config "$repo/.harness-plugins/digest.config.yml" --digest daily --materials "$materials")
    [ "$?" -eq 2 ] && jq -e 'has("error")' <<<"$out" >/dev/null || status=1
  done
  return "$status"
}
validate_doc_meta_skeleton && pass "digest doc-meta.py skeleton は素材の手元のpathを載せない" || fail "digest doc-meta.py skeleton"

[ "$failed" -eq 0 ]
