#!/usr/bin/env bash
# 両 runtime の配布契約、資料のリンク先と太字、workflow の外部参照、利用者向け機能と配布処理の回帰を確かめる。
set -euo pipefail
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)
TOOLS="$ROOT/shared/harness-tools/tools"
TESTS="$ROOT/shared/harness-tools/tests"
export PYTHONDONTWRITEBYTECODE=1

# 互いの結果を待たない検査なので、同時に流す。一つが落ちても残りを最後まで流し、失敗を全部出す。
LOGS=$(mktemp -d)
trap 'rm -rf "$LOGS"' EXIT
names=()
pids=()
start() {
  local name=$1
  shift
  "$@" >"$LOGS/${#names[@]}" 2>&1 &
  names+=("$name")
  pids+=("$!")
}

start validate-plugin-repository python3 "$TOOLS/validate-plugin-repository.py" "$ROOT" --check-knowledge-placement
start check-links python3 "$TOOLS/check-links.py" "$ROOT"
start check-emphasis python3 "$TOOLS/check-emphasis.py" "$ROOT"
start check-workflow-actions python3 "$TOOLS/check-workflow-actions.py" "$ROOT"
start sync-shared-knowledge python3 "$TOOLS/sync-shared-knowledge.py" "$ROOT" --check

shopt -s nullglob
tests=("$TESTS"/test*.{py,sh} "$TESTS"/plugins/*/test*.{py,sh})
if ((${#tests[@]} == 0)); then
  echo "FAIL: 流すテストが無い: $TESTS" >&2
  exit 1
fi
for test in "${tests[@]}"; do
  case "$test" in
    *.py) start "${test#"$ROOT/"}" python3 "$test" ;;
    *.sh) start "${test#"$ROOT/"}" bash "$test" ;;
  esac
done

failed=()
for i in "${!pids[@]}"; do
  status=0
  wait "${pids[$i]}" || status=$?
  echo "== ${names[$i]} (exit $status)"
  cat "$LOGS/$i"
  ((status == 0)) || failed+=("${names[$i]}")
done
if ((${#failed[@]} > 0)); then
  printf 'FAIL: %s\n' "${failed[@]}" >&2
  exit 1
fi
echo "${#pids[@]} 件の検査がすべて通った"
