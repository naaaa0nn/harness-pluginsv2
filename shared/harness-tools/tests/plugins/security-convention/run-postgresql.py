#!/usr/bin/env python3
"""公式イメージを使い、使い捨ての PostgreSQL で検査の感度を確かめる。実行方法は同じディレクトリの README を参照。"""
import argparse
import json
import os
from pathlib import Path
import re
import shutil
import signal
import stat
import subprocess
import sys
import time
import uuid

HERE = Path(__file__).resolve().parent
SCRIPTS = (HERE.parents[4] / "plugins/product-development/security-convention"
           / "skills/assess-security-controls/scripts")
sys.path.insert(0, str(SCRIPTS))

from check import CATALOG, HBA, PSQL, STATUS, catalog_results, item_result, load_policy

FIXTURES = HERE / "fixtures/postgresql"
DATA = "/tmp/pg-fixture"
LABEL = "pg-check-fixture"
READ_ONLY = "BEGIN ISOLATION LEVEL REPEATABLE READ READ ONLY; SET LOCAL search_path = pg_catalog;\n"
INVENTORY_MUTATIONS = {
    "undeclared-schema": ({"coverage", "rls-mode", "rls-policy"},
                          {"coverage": ("スキーマが未分類 hidden", "hidden.secrets")}),
    "undeclared-table": ({"coverage", "rls-mode", "rls-policy"},
                         {"coverage": ("sample_data.new_table",)}),
    "undeclared-superuser": ({"coverage", "role-power"},
                             {"role-power": ("stray_superuser", "SUPERUSER")}),
    "undeclared-read-all": ({"coverage", "role-power"},
                            {"role-power": ("stray_reader", "member:pg_read_all_data")}),
    "undeclared-policy": ({"rls-policy"}, {"rls-policy": (
        "sample_data.events/p_open", "SELECT PERMISSIVE TO PUBLIC", "USING は無条件に真",
        "current_setting(sample.tenant) の直接参照なし",
    )}),
}


def docker_base():
    host = os.getenv("DOCKER_HOST") if not os.getenv("DOCKER_CONTEXT") else None
    if not host:
        context = subprocess.run(
            ["docker", "context", "inspect", "--format", "{{ .Endpoints.docker.Host }}"],
            text=True, capture_output=True, check=True, timeout=2,
        )
        host = context.stdout.strip()
    if not host.startswith("unix:///") or not stat.S_ISSOCK(os.stat(host[7:]).st_mode):
        raise ValueError("ローカルの Docker Unix ソケットを確認できません")
    # An explicit -H together with DOCKER_CONTEXT would select ambiguous endpoints.
    env = {key: value for key, value in os.environ.items() if key not in {"DOCKER_CONTEXT", "DOCKER_TLS", "DOCKER_TLS_VERIFY", "DOCKER_CERT_PATH"}}
    return ["docker", "--host", host], env


class LocalPostgres:
    def __init__(self, major, tls, deadline):
        self.docker, self.env = docker_base()
        self.name = "pg-check-" + uuid.uuid4().hex
        self.major = major
        self.tls = tls
        self.deadline = deadline

    def call(self, args, *, data=None, check=True, timeout=None):
        remaining = self.deadline - time.monotonic() if timeout is None else timeout
        if remaining <= 0:
            raise TimeoutError("検証の制限時間に達しました")
        return subprocess.run(
            self.docker + args, input=data, text=True, capture_output=True, check=check,
            timeout=remaining, env=self.env,
        )

    def start(self):
        bootstrap = (FIXTURES / "start-postgres.sh").read_text()
        command = ["run", "-d", "--pull=never", "--name", self.name, "--label", f"{LABEL}={self.name}",
                   "--network", "none", "--user", "postgres", "--entrypoint", "sh",
                   f"docker.io/library/postgres:{self.major}", "-c", bootstrap, "bootstrap",
                   "tls" if self.tls else "socket"]
        self.call(command)
        while time.monotonic() < self.deadline:
            ready = self.call(["exec", self.name, "pg_isready", "-q", "-h", "/tmp", "-U", "postgres"],
                              check=False)
            if ready.returncode == 0:
                return
            running = self.call(["inspect", "--format", "{{ .State.Running }}", self.name])
            if running.stdout.strip() != "true":
                raise ValueError("コンテナ内の PostgreSQL が起動できません")
            time.sleep(0.15)
        raise TimeoutError("PostgreSQL が準備完了になる前に時間切れ")

    def close(self):
        result = self.call(["ps", "-aq", "--filter", f"label={LABEL}={self.name}"], timeout=1.5)
        ids = result.stdout.splitlines()
        if ids:
            if len(ids) != 1 or not re.fullmatch(r"[0-9a-f]{12,64}", ids[0]):
                raise ValueError("削除するコンテナ ID を一意に照合できません")
            self.call(["rm", "-fv", ids[0]], timeout=2.5)

    def psql(self, sql, user="postgres", variables=()):
        return self.call(["exec", "-i", self.name, *PSQL, "-h", "/tmp", "-d", "postgres",
                          "-U", user, *variables], data=sql).stdout

    def hba_file(self, contents):
        self.call(["exec", "-i", self.name, "sh", "-c", 'cat > "$1"', "hba", f"{DATA}/pg_hba.conf"],
                  data=contents)


def report_row(label, result, expected):
    actual = {f"{row['item']}={row['status']}" for row in result if row["status"] != STATUS[0]}
    success = actual == expected
    show = lambda values: ", ".join(sorted(values)) if values else STATUS[0]
    print(f"| {label} | {show(expected)} | {show(actual)} | {'一致' if success else '不一致'} |",
          flush=True)
    return success


def catalog_tests(pg, sql, variables):
    pg.psql((FIXTURES / "good.sql").read_text())
    baseline = json.loads(pg.psql(READ_ONLY + sql + "\nROLLBACK;", "sample_checker", variables))
    success = report_row("good（最小ロール）", catalog_results(baseline), set())

    spec = json.loads(variables[1].removeprefix("policy="))
    spec.update(trusted_schema="sample_data", trusted_writers=["sample_migration"])
    trusted_schema = """
        ALTER DATABASE postgres SET search_path TO pg_catalog, sample_data, pg_temp;
        ALTER FUNCTION sample_data.status() SET search_path TO pg_catalog, sample_data, pg_temp;
    """
    for label, mutation, policy, expected in [
        ("信頼スキーマを含む検索パス", trusted_schema, spec, set()),
        ("未承認ロールが検索先に作成", trusted_schema + "GRANT CREATE ON SCHEMA sample_data TO sample_app;",
         spec, {f"{item}={STATUS[1]}" for item in ("search-path", "definer-path")}),
        ("監査表の列をアプリが読める", "GRANT SELECT (event) ON sample_data.events TO sample_group;",
         None, {f"audit-integrity={STATUS[1]}"}),
        ("監査表にアプリが追記できない", "REVOKE INSERT ON sample_data.events FROM sample_app;",
         None, {f"audit-integrity={STATUS[1]}"}),
        ("監査表に読取ロールが追記できる", "GRANT INSERT ON sample_data.events TO sample_reader;",
         None, {f"audit-integrity={STATUS[1]}"}),
    ]:
        case_variables = ("-v", "policy=" + json.dumps(policy)) if policy is not None else variables
        report = json.loads(pg.psql(
            f"BEGIN; SET LOCAL search_path = pg_catalog; {mutation} "
            f"SET LOCAL ROLE sample_checker;\n{sql}\nROLLBACK;", variables=case_variables,
        ))
        success &= report_row(label, catalog_results(report), expected)

    files = sorted(FIXTURES.glob("break-*.sql"))
    require_ids = (set(CATALOG) - {"coverage"}) | INVENTORY_MUTATIONS.keys() | {"changed-policy", "known-login-power"}
    if {path.stem.removeprefix("break-") for path in files} != require_ids:
        raise ValueError("カタログ項目と変異 SQL の一覧が一致しません")

    # Each deliberate change and the SELECT that must observe it share one transaction.
    # Session and role alterations are reverted before the next case.
    batch = []
    for path in files:
        batch.append("BEGIN; SET LOCAL search_path = pg_catalog;\n" + path.read_text() +
                     "SET LOCAL ROLE sample_checker;\n" + sql + "\nROLLBACK;\n")
    data = pg.psql("".join(batch), variables=variables)
    for path, line in zip(files, data.splitlines(), strict=True):
        item = path.stem.removeprefix("break-")
        results = catalog_results(json.loads(line))
        if item in INVENTORY_MUTATIONS:
            unknown, evidence = INVENTORY_MUTATIONS[item]
            success &= report_row(path.stem, results, {f"{key}={STATUS[2]}" for key in unknown})
            for row in results:
                facts = "\n".join(row["unknown"] + row.get("evidence", []))
                if not all(fragment in facts for fragment in evidence.get(row["item"], ())):
                    print(f"{path.stem}: {row['item']} の根拠が不足", flush=True)
                    success = False
        else:
            item = {"known-login-power": "role-power", "changed-policy": "rls-policy"}.get(item, item)
            affected = {item}
            if item in {"public-relations", "table-owner"}:
                affected.add("audit-integrity")
            success &= report_row(path.stem, results, {f"{key}={STATUS[1]}" for key in affected})

    for mutation, expected in [
        ("ALTER ROLE sample_reader RENAME TO sample_missing;", "対象ロールなし"),
        ("ALTER TABLE sample_data.events RENAME TO missing_events;", "対象表なし"),
    ]:
        report = json.loads(pg.psql(
            f"BEGIN; SET LOCAL search_path = pg_catalog; {mutation} "
            f"SET LOCAL ROLE sample_checker;\n{sql}\nROLLBACK;", variables=variables
        ))
        results = catalog_results(report)
        unknown = next(row["status"] == STATUS[2] for row in results if row["item"] == "coverage")
        print(f"| {expected} | {STATUS[2]} | {STATUS[2] if unknown else '誤判定'} | "
              f"{'一致' if unknown else '不一致'} |", flush=True)
        success &= unknown

    rls_sql = (FIXTURES / "rls-session.sql").read_text()
    pg.psql(rls_sql, "sample_app")
    print("| RLS と同一セッション再利用 | 合格 | 合格 | 一致 |", flush=True)
    try:
        pg.psql(rls_sql.replace("SET LOCAL sample.tenant = 'a';", "SET sample.tenant = 'a';", 1),
                "sample_app")
        reset_detected = False
    except subprocess.CalledProcessError as error:
        reset_detected = "missing subject returned rows" in (error.stderr or "")
    print(f"| セッション設定が残る変異 | {STATUS[1]} | "
          f"{STATUS[1] if reset_detected else '期待した結果を観測できず'} | "
          f"{'一致' if reset_detected else '不一致'} |", flush=True)
    return success and reset_detected


def tls_tests(pg, variables):
    sql = (SCRIPTS / "check-hba.sql").read_text(encoding="utf-8")
    original = pg.call(["exec", pg.name, "cat", f"{DATA}/pg_hba.conf"]).stdout
    variants = {
        "hba-auth/trust": ("peer map=fixture", "trust", "hba-auth"),
        "hba-auth/md5": (" cert\n", " md5\n", "hba-auth"),
        "hba-cidr": ("127.0.0.1/32 cert", "0.0.0.0/0 cert", "hba-cidr"),
        "hba-tls": ("hostssl postgres sample_checker 127.0.0.1/32 cert",
                    "host postgres sample_checker 127.0.0.1/32 scram-sha-256", "hba-tls"),
    }
    print("\n### HBA ファイルと TLS")
    print("| 試験 | 期待 | 実測 | 照合 |\n|---|---|---|---|")
    success = True
    try:
        for label, (before, after, item) in {
            "HBA good": ("", "", None), **variants,
        }.items():
            if item:
                if original.count(before) != 1:
                    raise ValueError("HBA の変異対象が一意に決まりません")
                pg.hba_file(original.replace(before, after))
            values = json.loads(pg.psql(READ_ONLY + sql + "\nROLLBACK;", variables=variables))
            success &= report_row(label, [item_result(k, values.get(k)) for k in HBA],
                                  {f"{item}={STATUS[1]}"} if item else set())
    finally:
        pg.hba_file(original)

    for label, host, sslmode, root_cert, error_text in [
        ("TLS good", "localhost", "verify-full", "ca.crt", None),
        ("平文 TCP を拒否", "localhost", "disable", "ca.crt", "pg_hba.conf rejects connection"),
        ("ホスト名不一致を拒否", "wrong.invalid", "verify-full", "ca.crt", "does not match host name"),
        ("require でホスト名の検証が外れる変異", "wrong.invalid", "require", "ca.crt", None),
        ("信頼していない CA を拒否", "localhost", "verify-full", "client.crt",
         "certificate verify failed"),
    ]:
        conn = (f"host={host} hostaddr=127.0.0.1 dbname=postgres user=sample_checker "
                f"connect_timeout=3 gssencmode=disable sslmode={sslmode} sslrootcert={DATA}/{root_cert} "
                f"sslcert={DATA}/client.crt sslkey={DATA}/client.key")
        result = pg.call(["exec", "-e", "LC_ALL=C", pg.name, *PSQL, "-d", conn,
                          "-c", "SELECT ssl FROM pg_stat_ssl WHERE pid = pg_backend_pid()"],
                         check=False)
        passed = (result.returncode == 0 and result.stdout.strip() == "t" if error_text is None else
                  result.returncode != 0 and error_text in result.stderr)
        actual = ("接続" if result.returncode == 0 else
                  "期待した拒否" if passed else "別の理由で拒否")
        print(f"| {label} | {'接続' if error_text is None else '期待した拒否'} | {actual} | "
              f"{'一致' if passed else '不一致'} |", flush=True)
        success &= passed
    return success


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("major", choices=("15", "16", "17", "18", "19"))
    parser.add_argument("--tls", action="store_true", help="HBA の変異と TLS 接続試験も行う")
    args = parser.parse_args()
    if not shutil.which("docker"):
        print("PostgreSQL の試験は実行していない（docker が見つかりません）。")
        return 20
    start = time.monotonic()
    pg = None
    code = 20
    try:
        pg = LocalPostgres(args.major, args.tls, start + 54)
        pg.start()
        print(f"### PostgreSQL {args.major} のカタログ検査")
        print("| 試験 | 期待 | 実測 | 照合 |\n|---|---|---|---|", flush=True)
        sql = (SCRIPTS / "check.sql").read_text(encoding="utf-8")
        spec = load_policy(SCRIPTS / "policy.example.json")
        spec["definers"] = {"sample_data.status()": ["sample_app", "sample_migration"]}
        variables = ("-v", "policy=" + json.dumps(spec))
        success = catalog_tests(pg, sql, variables)
        if args.tls:
            success &= tls_tests(pg, variables)
        code = 0 if success else 10
    except subprocess.CalledProcessError as error:
        stage = "公式イメージの起動" if "run" in error.cmd else "fixture または Docker の実行"
        # Only the isolated container emits SQL errors. Never print command arguments.
        detail = (error.stderr or "").splitlines()[:3]
        print(f"{stage}に失敗しました。{' '.join(detail)}", flush=True)
    except (OSError, ValueError, subprocess.TimeoutExpired):
        print("ローカルの Docker、入力、または制限時間を確認してください。", flush=True)
    finally:
        if pg is not None:
            try:
                pg.close()
            except (OSError, ValueError, subprocess.SubprocessError):
                print(f"この実行で使ったラベルのコンテナを削除できませんでした。{LABEL}={pg.name}",
                      flush=True)
                code = 20
    print(f"実行時間 {time.monotonic() - start:.1f} 秒", flush=True)
    return code


if __name__ == "__main__":
    def stop(_signum, _frame):
        raise KeyboardInterrupt

    signal.signal(signal.SIGTERM, stop)
    raise SystemExit(main())
