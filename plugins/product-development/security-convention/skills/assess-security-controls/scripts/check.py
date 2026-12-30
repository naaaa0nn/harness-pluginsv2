#!/usr/bin/env python3
"""PostgreSQL のカタログから、明示された期待との一致を判定する。"""
import argparse
import ipaddress
import json
from pathlib import Path
import re
import subprocess

ROOT = Path(__file__).resolve().parent
CATALOG = (
    "coverage", "connection-limit", "timeouts", "role-power", "role-separation",
    "table-owner", "credential-expiry", "public-schema", "search-path", "public-db",
    "public-relations", "public-routines", "default-privileges", "audit-integrity",
    "reach", "view-invoker", "definer-path", "definer-execute", "extensions", "rls-mode",
    "rls-policy", "log-settings",
)
HBA = ("hba-auth", "hba-cidr", "hba-tls")
EXTERNAL = (
    "connection-source", "server-tls", "client-tls", "pool-reset", "login-sharing",
    "rls-subject", "sql-values", "sql-identifiers", "sql-dynamic", "log-samples",
    "backup-access",
)
ROLE_KINDS = {"app", "migration", "reader", "operations"}
RUNTIME_ROLES = {"app", "reader"}
TIMEOUTS = {"statement_timeout", "lock_timeout", "idle_in_transaction_session_timeout"}
PRIVILEGES = {"SELECT", "INSERT", "UPDATE", "DELETE", "TRUNCATE",
              "REFERENCES", "TRIGGER", "MAINTAIN", "USAGE"}
STATUS = {0: "合格", 1: "不合格", 2: "未確認", 3: "対象外"}
SUMMARY_STATUS = {0: STATUS[0], 10: STATUS[1], 20: STATUS[2]}
ATTRIBUTES = {"SUPERUSER", "CREATEROLE", "CREATEDB", "REPLICATION", "BYPASSRLS"}
IDENTIFIER = r'(?:[a-z_][a-z_0-9]*|"(?:[^"\x00]|"")+")'
OBJECT = re.compile(rf"({IDENTIFIER})\.({IDENTIFIER})")
# -X ignores psqlrc. The wrapper never echoes psql stderr or connection arguments.
PSQL = ["psql", "-X", "-w", "-qAt", "-v", "ON_ERROR_STOP=1", "-P", "pager=off"]


def require(condition, field):
    if not condition:
        raise ValueError(field)


def keys(value, expected, field):
    require(isinstance(value, dict) and set(value) == expected, field)


def strings(value, valid, field, minimum=0):
    require(isinstance(value, list) and len(value) >= minimum
            and all(isinstance(v, str) and valid(v) for v in value)
            and len(set(value)) == len(value), field)


def positive_int(value):
    return type(value) is int and 0 < value <= 2147483647


def name(value):
    return isinstance(value, str) and 0 < len(value.encode("utf-8")) <= 63 and "\x00" not in value


def object_schema(match):
    token = match[1]
    return token[1:-1].replace('""', '"') if token.startswith('"') else token


def reason(value):
    return isinstance(value, str) and bool(value.strip())


def load_policy(path):
    spec = json.loads(path.read_text(encoding="utf-8"))
    required = {
        "roles", "schemas", "trusted_schema", "trusted_writers", "audit", "rls", "views", "definers",
        "extensions", "access", "public_creators", "extra_power_roles", "password_roles",
        "max_password_days", "connection_limits", "timeouts_ms", "hba_cidrs", "hba_methods",
    }
    optional = {"login_roles", "rls_policy_reviews", "rls_subject_setting"}
    require(isinstance(spec, dict) and required <= set(spec) <= required | optional, "設定キー")
    spec.setdefault("login_roles", {})
    spec.setdefault("rls_policy_reviews", {})
    keys(spec["roles"], ROLE_KINDS, "roles")
    require(all(name(v) for v in spec["roles"].values()), "roles")
    strings(spec["schemas"], name, "schemas", minimum=1)
    require(spec["trusted_schema"] is None or spec["trusted_schema"] in spec["schemas"], "trusted_schema")

    def scoped_object(value):
        match = OBJECT.fullmatch(value)
        return match and object_schema(match) in spec["schemas"]

    for field in ("audit", "views"):
        strings(spec[field], scoped_object, field)
    if isinstance(spec["rls"], list):
        strings(spec["rls"], scoped_object, "rls")
        spec["rls"] = {target: {"mode": "required", "reason": None} for target in spec["rls"]}
    else:
        require(isinstance(spec["rls"], dict), "rls")
        for target, entry in spec["rls"].items():
            keys(entry, {"mode", "reason"}, "rls")
            require(scoped_object(target) and entry["mode"] in ("required", "exempt")
                    and reason(entry["reason"]), "rls")
    for field in ("extensions", "public_creators", "trusted_writers", "extra_power_roles"):
        strings(spec[field], name, field)
    require(spec["trusted_schema"] is not None or not spec["trusted_writers"], "trusted_writers")
    require(isinstance(spec["login_roles"], dict), "login_roles")
    for role, entry in spec["login_roles"].items():
        keys(entry, {"purpose", "allow_power"}, "login_roles")
        require(name(role) and reason(entry["purpose"]), "login_roles")
        strings(entry["allow_power"], lambda v: v in ATTRIBUTES or (
            v.startswith("member:") and (v[7:].startswith("pg_") or v[7:] in spec["extra_power_roles"]))
            and name(v[7:]), "allow_power")
    if "rls_subject_setting" in spec:
        value = spec["rls_subject_setting"]
        require(isinstance(value, str) and re.fullmatch(r"[a-z_][a-z_0-9]*(\.[a-z_][a-z_0-9]*)+", value),
                "rls_subject_setting")
    require(isinstance(spec["rls_policy_reviews"], dict), "rls_policy_reviews")
    for target, reviews in spec["rls_policy_reviews"].items():
        require(target in spec["rls"] and isinstance(reviews, dict), "rls_policy_reviews")
        for policy_name, entry in reviews.items():
            keys(entry, {"fingerprint", "reason"}, "rls_policy_reviews")
            require(name(policy_name) and reason(entry["reason"])
                    and isinstance(entry["fingerprint"], str)
                    and re.fullmatch(r"[0-9a-f]{64}", entry["fingerprint"]), "rls_policy_reviews")
    strings(spec["password_roles"], ROLE_KINDS.__contains__, "password_roles")
    require(positive_int(spec["max_password_days"]) and spec["max_password_days"] <= 3650,
            "max_password_days")
    for field, expected in (("connection_limits", RUNTIME_ROLES), ("timeouts_ms", TIMEOUTS)):
        keys(spec[field], expected, field)
        require(all(positive_int(v) for v in spec[field].values()), field)
    require(isinstance(spec["access"], dict), "access")
    for target, grants in spec["access"].items():
        require(scoped_object(target) and target not in spec["audit"], "access")
        require(isinstance(grants, dict) and set(grants) <= RUNTIME_ROLES, "access")
        for privileges in grants.values():
            strings(privileges, PRIVILEGES.__contains__, "access")
    require(isinstance(spec["definers"], dict), "definers")
    for target, role_names in spec["definers"].items():
        match = OBJECT.match(target)
        require(match and object_schema(match) in spec["schemas"]
                and target[match.end():].startswith("(") and target.endswith(")"), "definers")
        strings(role_names, name, "definers")
    strings(spec["hba_cidrs"], lambda v: bool(ipaddress.ip_network(v)) and "/" in v, "hba_cidrs")
    strings(spec["hba_methods"], {"peer", "scram-sha-256", "cert", "gss", "sspi", "ident",
                                  "ldap", "pam", "bsd", "radius", "oauth"}.__contains__, "hba_methods")
    return spec


def query(filename, spec):
    sql = (ROOT / filename).read_text(encoding="utf-8")
    command = PSQL + ["-v", "policy=" + json.dumps(spec, ensure_ascii=True, separators=(",", ":"))]
    # Let libpq read its own connection settings. Do not echo them or psql stderr.
    result = subprocess.run(command, input=(
        "BEGIN ISOLATION LEVEL REPEATABLE READ READ ONLY;\n"
        "SET LOCAL search_path = pg_catalog;\n"
        "SET LOCAL statement_timeout = '10s';\n"
        "SET LOCAL lock_timeout = '2s';\n" + sql + "\nROLLBACK;\n"
    ), text=True, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, timeout=15)
    if result.returncode:
        raise ValueError("psql の接続、権限または SQL 実行")
    return json.loads(result.stdout)


def item_result(item, evidence=None, missing="対象ゼロまたは証拠なし", incomplete=False):
    if evidence is None:
        return {"item": item, "status": STATUS[2], "checked": 0,
                "violations": [], "unknown": [missing]}
    violations = evidence["violations"]
    unknown = evidence["unknown"]
    checked = evidence["checked"]
    facts = evidence.get("evidence", [])
    require(type(checked) is int and checked >= 0, "照合数")
    for entries in (violations, unknown, facts):
        require(isinstance(entries, list) and all(isinstance(entry, str) for entry in entries),
                "検査結果")
    unknown = unknown + (["検査対象の不足"] if incomplete else [])
    status = (1 if violations else 2 if unknown else 0 if checked
              else 3 if evidence.get("exempt") else 2)
    return {"item": item, "status": STATUS[status], "checked": checked,
            "violations": violations, "unknown": unknown or ([missing] if status == 2 else []),
            "evidence": facts}


def observations():
    return {"checked": 0, "violations": [], "unknown": [], "evidence": []}


def role_results(roles, spec, coverage):
    limits = {role: [] for role in spec["roles"].values()}
    limits.update({role: entry["allow_power"] for role, entry in spec["login_roles"].items()})
    result = observations()
    seen = set()
    for role in sorted(roles, key=lambda row: row["name"]):
        name, powers = role["name"], role["powers"]
        seen.add(name)
        if name not in limits:
            label = f"ログインロール {name}、強い権限 {', '.join(powers) or 'なし'}"
            coverage["unknown"].append(label)
            result["unknown"].append(label)
            continue
        result["checked"] += 1
        result["violations"].extend(f"{name}: {power}" for power in sorted(set(powers) - set(limits[name])))
    missing = [f"宣言したロールを確認できない {role}" for role in sorted(limits.keys() - seen)]
    coverage["unknown"].extend(missing)
    result["unknown"].extend(missing)
    return result


def rls_results(inventory, spec, coverage):
    modes, policies = observations(), observations()
    tables = {row["target"]: row for row in inventory["tables"]}
    current = {target: {} for target in tables}
    for row in inventory["policies"]:
        current[row["target"]][row["name"]] = row
    reviews = spec["rls_policy_reviews"]
    unclassified = [f"RLS の分類・理由が未宣言 {target}" for target in sorted(tables)
                    if not spec["rls"].get(target, {}).get("reason")]
    missing = [f"宣言した表が見つからない {target}" for target in sorted(spec["rls"].keys() - tables)]
    coverage["unknown"].extend(unclassified + missing)
    modes["unknown"].extend(unclassified + missing)
    policies["unknown"].extend(unclassified + missing)
    for target, table in sorted(tables.items()):
        entry = spec["rls"].get(target, {})
        definition = current[target]
        expected = reviews.get(target, {})
        if entry.get("mode") == "required":
            modes["checked"] += 1
            if not table["forced"]:
                modes["violations"].append(f"{target}: ENABLE と FORCE が必要")
            if not definition:
                policies["violations"].append(f"{target}: ポリシーがない")
        elif entry.get("mode") == "exempt":
            modes["exempt"] = True
            policies["exempt"] = True
        for policy_name in sorted(expected.keys() - definition):
            policies["violations"].append(f"{target}/{policy_name}: 宣言したポリシーがない")
        for policy_name, row in sorted(definition.items()):
            label = f"{target}/{policy_name}"
            policies["evidence"].append(policy_facts(label, row, spec.get("rls_subject_setting")))
            if policy_name not in expected:
                policies["unknown"].append(f"{label}: 定義のレビューが未宣言")
            else:
                policies["checked"] += 1
                if expected[policy_name]["fingerprint"] != row["fingerprint"]:
                    policies["violations"].append(f"{label}: 宣言した定義と不一致")
    return modes, policies


def policy_facts(label, row, subject):
    command = {"*": "ALL", "r": "SELECT", "a": "INSERT", "w": "UPDATE", "d": "DELETE"}[row["command"]]
    mode = "PERMISSIVE" if row["permissive"] else "RESTRICTIVE"
    facts = [f"{label} {command} {mode} TO {', '.join(row['roles'])}"]
    for clause, key in (("USING", "using"), ("WITH CHECK", "check")):
        if row[f"{key}_true"] is not None:
            if row[f"{key}_true"]:
                facts.append(f"{clause} は無条件に真（定数または省略時の既定値）")
            if subject and not row[f"{key}_subject"]:
                facts.append(f"{clause} に current_setting({subject}) の直接参照なし")
    if not subject:
        facts.append("主体設定名が未指定")
    facts.append(f"fingerprint={row['fingerprint']}")
    return " / ".join(facts)


def catalog_results(report):
    require(type(report["coverage_complete"]) is bool, "対象範囲")
    spec = report["declarations"]
    catalog = report["catalog"].copy()
    inventory = report["inventory"]
    coverage = {**catalog["coverage"], "unknown": list(catalog["coverage"]["unknown"])}
    catalog["coverage"] = coverage
    coverage["unknown"].extend(f"スキーマが未分類 {name}"
                               for name in sorted(set(inventory["schemas"]) - set(spec["schemas"])))
    catalog["role-power"] = role_results(inventory["roles"], spec, coverage)
    catalog["rls-mode"], catalog["rls-policy"] = rls_results(inventory, spec, coverage)
    return [
        item_result(item, catalog.get(item), incomplete=not report["coverage_complete"])
        for item in CATALOG
    ]


def exit_code(items):
    if not items or any(row["status"] == STATUS[2] or row["unknown"] for row in items):
        return 20
    if any(row["status"] == STATUS[1] for row in items):
        return 10
    return 0


def print_results(items, version, output, scope):
    code = exit_code(items)
    status = SUMMARY_STATUS[code]
    if output == "json":
        print(json.dumps({"server_major": version, "scope": scope, "status": status,
                          "exit_code": code, "items": items}, ensure_ascii=False, indent=2))
    else:
        print(f"PostgreSQL {version or '?'} | {scope} | {status}")
        print("| 項目 | 判定 | 照合数 | 違反 | 未確認 | 観測 |\n|---|---|---:|---|---|---|")
        for row in items:
            cells = []
            for entries in (row["violations"], row["unknown"], row.get("evidence", [])):
                message = ", ".join(entries) or "—"
                cells.append(message.replace("|", r"\|").replace("\n", " ").replace("\r", " "))
            print(f"| {row['item']} | {row['status']} | {row['checked']} | {' | '.join(cells)} |")
    return code


class ArgumentParser(argparse.ArgumentParser):
    def error(self, _message):
        self.exit(20, "引数が不正です。使い方は --help で確認してください。\n")


def main(argv=None):
    parser = ArgumentParser(description=__doc__)
    parser.add_argument("policy", type=Path, help="検査対象と期待を記録した JSON")
    parser.add_argument("--format", choices=("table", "json"), default="table")
    scope = parser.add_mutually_exclusive_group()
    scope.add_argument("--catalog-only", action="store_true", help="カタログ項目だけを判定")
    scope.add_argument("--hba", action="store_true", help="カタログに加え、HBA ファイルを検査")
    args = parser.parse_args(argv)
    version = None
    catalog_complete = False
    items = []
    try:
        spec = load_policy(args.policy)
    except (OSError, ValueError, TypeError, OverflowError):
        # Invalid input may contain a credential. Return a fixed diagnostic.
        missing = "設定ファイルを読めないか、形式が不正"
    else:
        try:
            report = query("check.sql", spec)
            require(type(report["server_major"]) is int, "PostgreSQL の版")
            items = catalog_results(report)
            version = report["server_major"]
            catalog_complete = report["coverage_complete"]
        except (OSError, ValueError, TypeError, KeyError, AttributeError, subprocess.TimeoutExpired):
            missing = "接続不可、権限不足、カタログ照合エラー、または時間切れ"
    if not items:
        items = [item_result(item, missing=missing) for item in CATALOG]
    if args.hba:
        missing_hba = "HBA の参照不可または対応ルールなし"
        try:
            hba = query("check-hba.sql", spec) if version is not None else {}
            hba_items = [item_result(item, hba.get(item), missing_hba,
                                     incomplete=not catalog_complete) for item in HBA]
        except (OSError, ValueError, TypeError, KeyError, AttributeError, subprocess.TimeoutExpired):
            hba_items = [item_result(item, missing=missing_hba) for item in HBA]
        items.extend(hba_items)
    elif not args.catalog_only:
        items.extend(item_result(item, missing="HBA の証拠なし") for item in HBA)
        items.extend(item_result(item, missing="実行試験、コード、または外部の証拠が必要")
                     for item in EXTERNAL)
    return print_results(items, version, args.format,
                         "カタログ" if args.catalog_only else "カタログと HBA" if args.hba else "全項目")


if __name__ == "__main__":
    raise SystemExit(main())
