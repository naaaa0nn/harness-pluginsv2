#!/usr/bin/env bash
# workspace root の検査入口。本体は harness-tools/tools/validate-workspace.sh にあり、ここは委譲するだけである。
#
#   bash scripts/validate.sh /absolute/path/to/changed-repository [...]
set -uo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
BODY="$ROOT/harness-tools/tools/validate-workspace.sh"
[ -f "$BODY" ] || { echo "[error] harness-tools が無い（保守 tool の実装元）: $BODY" >&2; exit 2; }
exec bash "$BODY" --workspace "$ROOT" "$@"
