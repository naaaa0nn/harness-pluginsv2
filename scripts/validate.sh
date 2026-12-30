#!/usr/bin/env bash
# 両 runtime の配布契約、資料のリンク先と太字、workflow の外部参照、利用者向け機能と配布処理の回帰を確かめる。
set -euo pipefail
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)
TOOLS="$ROOT/shared/harness-tools/tools"
TESTS="$ROOT/shared/harness-tools/tests"
export PYTHONDONTWRITEBYTECODE=1

python3 "$TOOLS/validate-plugin-repository.py" "$ROOT" --check-knowledge-placement
python3 "$TOOLS/check-links.py" "$ROOT"
python3 "$TOOLS/check-emphasis.py" "$ROOT"
python3 "$TOOLS/check-workflow-actions.py" "$ROOT"
python3 "$TOOLS/sync-shared-knowledge.py" "$ROOT" --check

shopt -s nullglob
tests=("$TESTS"/test*.{py,sh} "$TESTS"/plugins/*/test*.{py,sh})
if ((${#tests[@]} == 0)); then
  echo "FAIL: 流すテストが無い: $TESTS" >&2
  exit 1
fi
for test in "${tests[@]}"; do
  case "$test" in
    *.py) python3 "$test" ;;
    *.sh) bash "$test" ;;
  esac
done
