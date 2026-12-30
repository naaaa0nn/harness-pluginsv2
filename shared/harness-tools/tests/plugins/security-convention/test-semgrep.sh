#!/bin/sh
set -eu
here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
root=$(CDPATH= cd -- "$here/../../../../.." && pwd)
semgrep_bin=${SEMGREP_BIN:-semgrep}
if ! command -v "$semgrep_bin" >/dev/null 2>&1; then
  echo 'SQL 組み立ての Semgrep 試験は実行していない（semgrep が見つかりません）。'
  exit 0
fi

state=$(mktemp -d "${TMPDIR:-/tmp}/security-semgrep.XXXXXXXX")
trap 'rm -rf -- "$state"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
mkdir "$state/cases"
cp "$here"/fixtures/semgrep/sql-construction.* "$state/cases/"
cp "$root/plugins/product-development/security-convention/skills/automate-security-checks/assets/sql-construction.yaml" "$state/cases/"

if [ -z "${SSL_CERT_FILE:-}" ] && [ -r /etc/ssl/cert.pem ]; then
  export SSL_CERT_FILE=/etc/ssl/cert.pem
fi
SEMGREP_SEND_METRICS=off SEMGREP_ENABLE_VERSION_CHECK=0 \
  SEMGREP_LOG_FILE="$state/log" SEMGREP_SETTINGS_FILE="$state/settings.yml" \
  XDG_CACHE_HOME="$state" TMPDIR="$state" PYTHONDONTWRITEBYTECODE=1 \
  "$semgrep_bin" --test "$state/cases" --metrics=off --disable-version-check
