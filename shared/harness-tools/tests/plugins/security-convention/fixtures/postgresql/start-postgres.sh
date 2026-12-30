# This script runs as the postgres OS user inside the disposable container.
set -eu
umask 077
data=/tmp/pg-fixture
initdb --no-sync --encoding=UTF8 --locale=C -D "$data" --auth-local=peer --auth-host=scram-sha-256 >/dev/null
cat > "$data/pg_ident.conf" <<'IDENT'
fixture postgres sample_app
fixture postgres sample_checker
IDENT
cat > "$data/pg_hba.conf" <<'HBA'
local all postgres peer
local postgres sample_app,sample_checker peer map=fixture
HBA
stage=$1
listen=''
set -- -D "$data" -k /tmp \
  -c log_statement=none -c log_min_error_statement=panic -c log_parameter_max_length=0
if [ "$stage" = tls ]; then
    cd "$data"
    # Use certificates created only inside the container, with no passphrase prompt.
    openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -days 1 \
      -subj /CN=fixture-ca -addext 'basicConstraints=critical,CA:TRUE' \
      -addext 'keyUsage=critical,keyCertSign,cRLSign' -keyout ca.key -out ca.crt >/dev/null 2>&1
    for identity in server client; do
        cn=localhost
        [ "$identity" = server ] || cn=sample_checker
        openssl req -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -subj "/CN=$cn" \
          -keyout "$identity.key" -out "$identity.csr" >/dev/null 2>&1
        printf 'subjectAltName=DNS:%s\n' "$cn" > "$identity.ext"
        openssl x509 -req -days 1 -in "$identity.csr" -extfile "$identity.ext" \
          -CA ca.crt -CAkey ca.key -CAcreateserial -out "$identity.crt" >/dev/null 2>&1
    done
    cat >> "$data/pg_hba.conf" <<'HBA'
hostnossl all all 127.0.0.1/32 reject
hostssl postgres sample_checker 127.0.0.1/32 cert
HBA
    listen=127.0.0.1
    set -- "$@" -c ssl=on -c ssl_ca_file=ca.crt
fi
exec postgres "$@" -c "listen_addresses=$listen"
