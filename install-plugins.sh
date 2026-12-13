#!/usr/bin/env bash
# plugin 導入の入口。本体は harness-tools/tools/install-plugins.sh にあり、ここは委譲するだけである。
#
#   bash install-plugins.sh [--runtime claude|codex|both] [--owner <github owner>]
set -uo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
BODY="$ROOT/harness-tools/tools/install-plugins.sh"
[ -f "$BODY" ] || { echo "[error] harness-tools が無い（保守 tool の実装元）: $BODY" >&2; exit 2; }
exec bash "$BODY" "$@"
