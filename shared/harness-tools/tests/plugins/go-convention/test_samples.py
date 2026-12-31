#!/usr/bin/env python3
"""見本の Go プロジェクトが、規約の検査をすべて通り、資料のコードと一致することを確かめる。

見本が使わないコード（外部への送信、直列化、当番の例など）は、見本の複製に資料と samples/ のファイルを重ねて検査する。
見本に同じファイルがあれば、重ねずに一致を確かめる。差し込み先の無いコードを資料へ足すと落ちる。
"""
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from typing import NamedTuple

from test_lint_config import lint

TESTS = Path(__file__).resolve().parent
SKILLS = TESTS.parents[4] / "plugins/product-development/go-convention/skills"
PROJECT = SKILLS / "implement-in-go/assets/examples"
MODULE = "example.com/library"
CROSS, SHARED = f"{MODULE}/internal/crosscutting", f"{MODULE}/internal"
API = f"{MODULE}/api/internal"
ITEM, MEMBER = f"{API}/lending/item", f"{API}/lending/member"

# 差し込む時に足す import。資料の中で使う名前から選ぶ。
IMPORTS = {
    "itemvo": f"{ITEM}/domain/vo", "membervo": f"{MEMBER}/domain/vo", "itemdomain": f"{ITEM}/domain", "memberdomain": f"{MEMBER}/domain",
    "itemrepository": f"{ITEM}/repository", "memberrepository": f"{MEMBER}/repository", "orchestration": f"{API}/lending/orchestration/usecase/command",
    "domain": f"{ITEM}/domain", "command": f"{ITEM}/usecase/command",
    "readusecase": f"{ITEM}/usecase/query", "repository": f"{ITEM}/repository", "builders": f"{ITEM}/repository/builders",
    "marshaller": f"{ITEM}/repository/marshaller", "handler": f"{ITEM}/handler", "dto": f"{ITEM}/handler/dto",
    "testsqlcgen": f"{ITEM}/testsqlcgen", "vo": f"{SHARED}/shared/vo", "contract": f"{SHARED}/contracts/notice",
    "lendingv1": f"{MODULE}/gen/lending/v1", "lendingv1connect": f"{MODULE}/gen/lending/v1/lendingv1connect",
    "commonv1": f"{MODULE}/gen/common/v1", "authorization": f"{API}/authorization", "authn": f"{API}/authn",
    "app": f"{API}/app", "process": f"{API}/process", "rpcerr": f"{API}/rpcerr",
    "integrationtest": f"{CROSS}/integrationtest", "dockertest": f"{CROSS}/dockertest", "dbassert": f"{CROSS}/integrationtest/dbassert",
    "tx": f"{CROSS}/tx", "rdb": f"{CROSS}/rdb", "errors": f"{CROSS}/errors", "log": f"{CROSS}/log", "failure": f"{CROSS}/failure",
    "clock": f"{CROSS}/clock", "idgen": f"{CROSS}/idgen",
    "connect": "connectrpc.com/connect", "protoreflect": "google.golang.org/protobuf/reflect/protoreflect", "wrapperspb": "google.golang.org/protobuf/types/known/wrapperspb",
    "pgx": "github.com/jackc/pgx/v5", "pgconn": "github.com/jackc/pgx/v5/pgconn", "pgxpool": "github.com/jackc/pgx/v5/pgxpool",
    "assert": "github.com/stretchr/testify/assert", "require": "github.com/stretchr/testify/require",
    "query": f"{ITEM}/query", "usecase": f"{API}/lending/notices/usecase", "mail": f"{API}/external/mail",
    "bytes": "bytes", "io": "io", "strconv": "strconv", "context": "context", "fmt": "fmt", "slog": "log/slog", "http": "net/http", "httptest": "net/http/httptest", "httptrace": "net/http/httptrace", "atomic": "sync/atomic",
    "json": "encoding/json/v2", "net": "net", "slices": "slices", "os": "os", "regexp": "regexp", "signal": "os/signal", "strings": "strings", "syscall": "syscall",
    "testing": "testing", "time": "time", "uuid": "uuid",
}


class Sample(NamedTuple):
    doc: str
    mark: str  # その資料の、このコードだけにある文字列
    file: str  # 差し込み先。空なら、理由を reason に書いて除く
    before: str = ""
    after: str = ""
    names: dict[str, str] = {}  # IMPORTS と違う package を指す名前
    reason: str = ""
    overlay: bool = False  # 見本と違う所があると分かっていて、資料の側を重ねる


CONTRACTS = "implement-in-go/references/crosscutting/contracts.md"
SERIALIZABLE = "implement-in-go/references/crosscutting/serializable.md"
NOTICES = "implement-in-go/assets/snippets/overdue-notices.md"
LIMIT = "playbook/assets/examples/borrow-limit.md"
LOGS = "implement-in-go/references/failures/log-attributes.md"
L = "api/internal/lending/item"
READ_SQLC = {"sqlcgen": f"{ITEM}/query/sqlcgen"}
SAMPLES = [
    Sample(CONTRACTS, "type Options struct", "internal/crosscutting/tx/contract.go"),
    Sample(CONTRACTS, "type Executor interface", "internal/crosscutting/rdb/executor.go"),
    Sample(SERIALIZABLE, "package rdb", "internal/crosscutting/rdb/serializable_contract.go"),
    Sample(CONTRACTS, "type Constraints map", "internal/crosscutting/rdb/translate.go", "package rdb\n"),
    Sample(CONTRACTS, "type Clock interface", "internal/crosscutting/clock/clock.go"),
    Sample(CONTRACTS, "type Generator interface", "internal/crosscutting/idgen/idgen.go"),
    Sample("implement-in-go/references/failures/kinds.md", "package errors", "internal/crosscutting/errors/errors.go"),
    Sample("implement-in-go/references/failures/tables.md", "package failure", "internal/crosscutting/failure/failure.go", overlay=True),
    Sample("implement-in-go/references/failures/tables.md", "func sendFailure", "api/internal/external/mail/failure.go", "// Package mail は、通知を送る。\npackage mail\n\n", "\nfunc WithConnected(ctx context.Context) (context.Context, *atomic.Bool) { return withConnected(ctx) }\n\nfunc SendFailure(err error, connected bool) error { return sendFailure(err, connected) }\n"),
    Sample("implement-in-go/references/failures/errors.md", "errors.Stored(err", "", reason="利用者のリポジトリの例から、保存値の拒否だけを抜き出している"),
    Sample("implement-in-go/SKILL.md", "func ParseStatus", "internal/shared/vo/status.go",
           'package vo\n\nvar ErrUnknownStatus = errors.Define(errors.ErrInvalidInput, "status_unknown", "知らない状態")\n\n'),
    Sample("implement-in-go/references/model/domain-model.md", "type Item interface", "", reason="下の貸出の例から、返却の可否だけを抜き出している"),
    Sample(LOGS, "type Operation struct", "internal/crosscutting/log/operation.go", "package log\n\n"),
    Sample(LOGS, "delivery := ", "api/internal/lending/notices/handler/receive.go",
           "package handler\n\nfunc recordReceived(ctx context.Context, logger *slog.Logger, senderID, requestID, noticeID string, operationID log.OperationID, elapsed time.Duration) {\n",
           "}\n\nvar _ = recordReceived\n"),
    Sample(LOGS, "sweep := ", "api/internal/lending/notices/handler/sweep.go",
           "package handler\n\ntype sweeper interface {\n\tExecute(ctx context.Context, operationID log.OperationID) (usecase.SweepResult, error)\n}\n\n"
           "func recordSweep(ctx context.Context, logger *slog.Logger, publisher sweeper, sweepID string, operationID log.OperationID, elapsed time.Duration) {\n",
           "}\n\nvar _ = recordSweep\n", {"usecase": f"{API}/lending/notices/usecase"}),
    Sample("implement-in-go/references/usecase/usecase.md", "item.IsOnLoan()", "", reason="破る例を並べる。成り立つ例は、下の貸出の例と同じ形である"),
    Sample(NOTICES, "type PublishOverdueNoticesUsecase struct", "api/internal/lending/notices/usecase/publish.go", "package usecase\n\n",
           "\nfunc NewPublishOverdueNoticesUsecase(m *tx.Manager, r OverdueNoticeRepository, p NoticePublisher, l *slog.Logger, relay contract.RelayID, batch contract.BatchSize) *PublishOverdueNoticesUsecase {\n"
           "\treturn &PublishOverdueNoticesUsecase{tx: m, requests: r, publisher: p, logger: l, relay: relay, batch: batch}\n}\n"),
    Sample("implement-in-go/references/query/query-service.md", "failure.GaveUp", f"{L}/query/exclude_broken.go",
           "package query\n\nfunc excludeBroken(ctx context.Context, logger *slog.Logger, rows []sqlcgen.ListBorrowedItemsRow) ([]readusecase.BorrowedItem, error) {\n\tvar items []readusecase.BorrowedItem\n",
           "\treturn items, nil\n}\n\nvar _ = excludeBroken\n", READ_SQLC),
    Sample(NOTICES, "type Publisher struct", "api/internal/external/mail/publisher.go", "package mail\n\n"),
    Sample(NOTICES, "func TestPublisherPublish", "api/internal/external/mail/publisher_test.go"),
    Sample("verify-in-go/references/database-tests.md", "ContainerAttach", "", reason="見本の dockertest.go から抜き出している。止まり方ごとに container が残らないことは、手元で動かして確かめる"),
    Sample("verify-in-go/references/database-tests.md", "dockertest.Retry", "internal/crosscutting/integrationtest/open.go",
           "package integrationtest\n\ntype pinger interface{ Ping(ctx context.Context) error }\n\nfunc wait(ctx context.Context, database pinger) (err error) {\n",
           "\treturn err\n}\n\nvar _ = wait\n", {"dockertest": "github.com/ory/dockertest/v4"}),
    Sample("verify-in-go/assets/examples/domain-test.md", "package lending_test", "", reason="test-go-convention.sh が、examples/ のコードとして検査する"),
    Sample("verify-in-go/references/model-based-testing.md", "func TestRestoreBorrower", "", reason="貸出・返却と復元を持つ別の module と、形式モデルが生成したトレースが要る"),
    Sample("verify-in-go/assets/examples/concurrency-tools.md", "func WaitBlocked", "internal/crosscutting/integrationtest/concurrency.go"),
    Sample("verify-in-go/assets/examples/concurrency-duty.md", "func TestLeaveShiftPreservesOnDuty", f"{L}/usecase/command/duty_concurrency_test.go"),
    Sample("verify-in-go/references/stateful-pbt.md", "package lending_test", "", reason="rapid と、別の module の被験体が要る"),
    Sample(LIMIT, 'id: "BDD-LENDING-002"', "", reason="テストの表の行だけを示す"),
    Sample(LIMIT, "const loanLimit = 10", "", reason="見本の member.go から抜き出している"),
    Sample(LIMIT, "var borrowTxOptions", "", reason="見本の borrow_item.go から抜き出している"),
    Sample(LIMIT, "integrationtest.Receive(t, ctx", "", reason="見本の borrow_concurrency_test.go から抜き出している"),
    Sample("playbook/assets/examples/membership-change.md", "func (m Membership) LoanLimit", "", reason="種類をわざと書き忘れ、closedtypes が落とすことを示す例である"),
]


def blocks(doc: str, language: str = "go") -> list[str]:
    """コードを package の宣言ごとに分けて返す。"""
    found = re.findall(rf"```{language}\n(.*?)```", (SKILLS / doc).read_text(), re.S)
    return [part for block in found for part in re.split(r"\n\n(?=package \w+\n)", block)]


def with_imports(code: str, names: dict[str, str]) -> str:
    """package の宣言の後に、使っている名前の import を足す。宣言済みなら変えない。"""
    if re.search(r"^import ", code, re.M):
        return code
    head = re.search(r"^package (\w+)\n", code, re.M)
    assert head is not None, code
    groups: list[list[str]] = [[], [], []]
    for name, path in {**IMPORTS, **names}.items():
        if name == head[1] or not re.search(rf"(?<![\w.]){name}\.[A-Z]", re.sub(r"//.*", "", code)):
            continue
        base = path.rsplit("/", 1)[-1]
        alias = "" if base == name or path.endswith("json/v2") else f"{name} "
        groups[2 if path.startswith(MODULE) else 1 if "." in path else 0].append(f'\t{alias}"{path}"')
    lines = "\n\n".join("\n".join(sorted(group, key=lambda line: line.split('"')[1])) for group in groups if group)
    return f"{code[:head.end()]}\nimport (\n{lines}\n)\n{code[head.end():]}" if lines else code


def bodies(code: str, module: Path, file: str) -> str:
    """本体を省いた関数は、同じ宣言が同じ package にあることを確かめて外す。"""
    def supplied(match: re.Match[str]) -> str:
        package = "".join(path.read_text() for path in sorted((module / file).parent.glob("*.go")))
        assert match[1] + " {" in package, f"{file} の宣言が、本体と違う: {match[1]}"
        return ""
    return re.sub(r"(?:^//.*\n)*^(func [^\n]*[^{}\n])\n(?=\n|func |\Z)", supplied, code, flags=re.M)


def formatted(code: str) -> str:
    return subprocess.run(["gofmt"], input=code, check=True, capture_output=True, text=True).stdout


class Samples(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        temporary = tempfile.TemporaryDirectory()
        cls.addClassCleanup(temporary.cleanup)
        cls.module = Path(temporary.name).resolve() / "library"
        shutil.copytree(PROJECT, cls.module)
        shutil.copytree(TESTS / "samples", cls.module, dirs_exist_ok=True)
        (migration,) = blocks("verify-in-go/assets/examples/concurrency-duty.md", "sql")
        tables = re.findall(r"CREATE TABLE (\w+)", migration)
        (cls.module / "db/migrations/0003_duty.sql").write_text(f"{migration}\nGRANT SELECT, INSERT, UPDATE, DELETE ON {', '.join(tables)} TO library_app;\n")
        cls.different: list[str] = []
        for sample in SAMPLES:
            if not sample.file:
                continue
            (code,) = [block for block in blocks(sample.doc) if sample.mark in block] or [""]
            code = formatted(with_imports(sample.before + bodies(code, cls.module, sample.file) + sample.after, sample.names))
            original, path = PROJECT / sample.file, cls.module / sample.file
            if original.exists() and not sample.overlay:
                if original.read_text() != code:
                    cls.different.append(f"{sample.doc} と {sample.file}")
                continue
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(code)

    def run_go(self, *command: str) -> None:
        result = subprocess.run(["go", *command], cwd=self.module, capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_every_block_has_a_place(self) -> None:
        for path in sorted(SKILLS.rglob("*.md")):
            doc = path.relative_to(SKILLS).as_posix()
            for block in blocks(doc):
                marks = [sample for sample in SAMPLES if sample.doc == doc and sample.mark in block]
                self.assertEqual(len(marks), 1, f"{doc} のコードの差し込み先が一つに決まらない:\n{block[:200]}")
                self.assertTrue(marks[0].file or marks[0].reason)

    def test_documents_match_the_project(self) -> None:
        self.assertEqual(self.different, [])
        config = re.search(r"```yaml\n(.*?)```", (SKILLS / "implement-in-go/references/code/tooling.md").read_text(), re.S)
        assert config is not None
        # 見本には手書きの SQL があるので、資料のとおり sqlclosecheck を足している。
        want = config[1].replace("rowserrcheck, sloglint", "rowserrcheck, sqlclosecheck, sloglint").replace("手書きの SQL がある場合は sqlclosecheck、OpenTelemetry", "OpenTelemetry")
        self.assertEqual((PROJECT / ".golangci.yml").read_text(), want)

    def test_bdd_is_covered_once(self) -> None:
        """問題設定の BDD が、見本のテストに一度ずつ、見出しも本文もそのまま現れる。"""
        scripts = SKILLS / "verify-in-go/scripts"
        commands = [["check-bdd-coverage.py", str(PROJECT), "docs/lending/問題設定.md"]]
        packages = {path.parent for path in PROJECT.rglob("*_test.go") if path.parent.name != "tx"}
        commands += [["check-cases.py", str(package)] for package in sorted(packages)]
        for name, *arguments in commands:
            result = subprocess.run([sys.executable, str(scripts / name), *arguments], capture_output=True, text=True)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_verification_record(self) -> None:
        script = TESTS.parents[4] / "plugins/shared-knowledge/formal-model/scripts/verification_record.py"
        result = subprocess.run([sys.executable, "-I", str(script), "check", str(PROJECT / "docs/lending/形式検証")], capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    @unittest.skipUnless(shutil.which("alloy") and shutil.which("java"), "alloy と java が無いので、Alloy のモデルを動かさない")
    def test_alloy_model_gives_the_recorded_results(self) -> None:
        """どの check と run も、expect に書いた結果になる。"""
        model = PROJECT / "docs/lending/形式検証/貸出の記録の食い違い.als"
        with tempfile.TemporaryDirectory() as out:
            result = subprocess.run(["alloy", "exec", "-t", "none", "-o", out, str(model)], capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        commands = re.findall(r"^(?:check|run) ", model.read_text(), re.M)
        self.assertEqual(len(commands), len(re.findall(r" expect [01]$", model.read_text(), re.M)), "expect の無いコマンドがある")
        self.assertEqual(len(commands), len(re.findall(r"^\d+\. (?:check|run) .*SAT", result.stdout + result.stderr, re.M)))

    def test_traces_reach_every_answer(self) -> None:
        traces = json.loads((PROJECT / "api/internal/lending/orchestration/usecase/command/testdata/traces.json").read_text())
        answers = {(step["op"], step.get("reason", "")) for trace in traces for step in trace["steps"]}
        self.assertEqual(answers, {("borrow", ""), ("borrow", "loan_limit"), ("borrow", "item_on_loan"), ("return", ""), ("return", "item_not_on_loan")})

    def test_table_is_the_shared_one(self) -> None:
        """対応表のコードが、共通の知識の表と、種類の順、応答、既定のレベルまで一致する。"""
        shared = (SKILLS.parent / "internal/failure-kinds/SKILL.md").read_text()
        want = re.findall(r"^\| (\S+) \|.*\| (\d{3})[^|]*\| `(\w+)` \| `(\w+)` \|$", shared, re.M)
        kinds = dict(re.findall(r'(Err\w+) += Kind\{(\d+),', (self.module / "internal/crosscutting/errors/errors.go").read_text()))
        names = dict(re.findall(r'(Err\w+) += Kind\{.*"([^"]+)"\}', (self.module / "internal/crosscutting/errors/errors.go").read_text()))
        rows = re.findall(r"errors\.(Err\w+): +\{connect\.Code(\w+), (\S+), slog\.Level(\w+),", (self.module / "internal/crosscutting/failure/failure.go").read_text())
        status = {"statusClientClosedRequest": "499", "http.StatusUnauthorized": "401", "http.StatusForbidden": "403", "http.StatusBadRequest": "400",
                  "http.StatusNotFound": "404", "http.StatusConflict": "409", "http.StatusTooManyRequests": "429", "http.StatusGatewayTimeout": "504",
                  "http.StatusServiceUnavailable": "503", "http.StatusInternalServerError": "500"}
        self.assertEqual(len(want), 12)
        got = [(names[kind].removesuffix("が発生した"), status[http], code, level.upper()) for kind, code, http, level in sorted(rows, key=lambda row: int(kinds[row[0]]))]
        self.assertEqual(got, want)

    def test_closedtypes(self) -> None:
        self.run_go("run", "./tools/closedtypes", "./...")

    def test_layers(self) -> None:
        self.run_go("run", "./tools/layers", "./...")

    def test_lint(self) -> None:
        self.assertEqual(lint(self.module), {})

    def test_only_the_manager_can_join(self) -> None:
        misuses = {
            "use of internal package": ("api/internal/lending/item/repository", "repository"),
            "missing method": ("internal/crosscutting/tx", "tx"),
        }
        for expected, (directory, package) in misuses.items():
            path = self.module / directory / "misuse.go"
            path.write_text(f'package {package}\n\nimport (\n\t"context"\n\n\t"github.com/jackc/pgx/v5/pgxpool"\n\n\t"{CROSS}/internal/txcontext"\n)\n\n'
                            f"func misuse(ctx context.Context, pool *pgxpool.Pool) context.Context {{\n\treturn txcontext.With(ctx, pool)\n}}\n")
            try:
                result = subprocess.run(["go", "build", f"./{directory}"], cwd=self.module, capture_output=True, text=True)
            finally:
                path.unlink()
            self.assertNotEqual(result.returncode, 0)
            self.assertIn(expected, result.stdout + result.stderr)

    def test_vet(self) -> None:
        """DB を使うテストも、コンパイルできることを確かめる。"""
        self.run_go("vet", "./...")

    def test_tests_without_database_pass(self) -> None:
        self.run_go("test", f"./{L}/domain/...", "./api/internal/lending/member/domain/...", "./api/internal/app", "./api/internal/rpcerr",
                    "./api/internal/external/...", "./internal/crosscutting/errors", "./internal/crosscutting/failure")

    @unittest.skipUnless(os.environ.get("SAMPLE_DB"), "SAMPLE_DB=1 で、Docker の PostgreSQL を使うテストも走らせる")
    def test_all_tests_pass(self) -> None:
        self.run_go("test", "-count=1", "-shuffle=on", "./...")


if __name__ == "__main__":
    unittest.main()
