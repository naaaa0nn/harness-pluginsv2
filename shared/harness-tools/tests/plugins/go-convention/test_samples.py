#!/usr/bin/env python3
"""規約の資料にある Go のコードが、規約の構成に置くとコンパイルでき、同梱の検査と lint をすべて通ることを確かめる。

資料のコードを samples/ の module へ差し込んで検査する。資料が省いた型と関数は、samples/ の support.go などが補う。
差し込み先の無いコードを資料へ足すと落ちる。
"""
import os
import re
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path
from typing import NamedTuple

from test_lint_config import lint

TESTS = Path(__file__).resolve().parent
SKILLS = TESTS.parents[4] / "plugins/product-development/go-convention/skills"
MODULE = "example.com/library"
CROSS, SHARED = f"{MODULE}/internal/crosscutting", f"{MODULE}/internal"
API, LOAN = f"{MODULE}/api/internal", f"{MODULE}/api/internal/lending/loan"

# 差し込む時に足す import。資料の中で使う名前から選ぶ。
IMPORTS = {
    "loanvo": f"{LOAN}/domain/vo", "domain": f"{LOAN}/domain", "command": f"{LOAN}/usecase/command",
    "readusecase": f"{LOAN}/usecase/query", "repository": f"{LOAN}/repository", "builders": f"{LOAN}/repository/builders",
    "marshaller": f"{LOAN}/repository/marshaller", "handler": f"{LOAN}/handler", "dto": f"{LOAN}/handler/dto",
    "testsqlcgen": f"{LOAN}/testsqlcgen", "vo": f"{SHARED}/shared/vo", "contract": f"{SHARED}/contracts/notice",
    "loanv1": f"{MODULE}/gen/lending/v1", "loanv1connect": f"{MODULE}/gen/lending/v1/loanv1connect",
    "commonv1": f"{MODULE}/gen/common/v1", "authorization": f"{API}/authorization", "authn": f"{API}/authn",
    "app": f"{API}/app", "process": f"{API}/process", "rpcerr": f"{API}/rpcerr",
    "integrationtest": f"{CROSS}/integrationtest", "dockertest": f"{CROSS}/dockertest", "dbassert": f"{CROSS}/integrationtest/dbassert",
    "tx": f"{CROSS}/tx", "rdb": f"{CROSS}/rdb", "errors": f"{CROSS}/errors", "log": f"{CROSS}/log", "failure": f"{CROSS}/failure",
    "clock": f"{CROSS}/clock", "idgen": f"{CROSS}/idgen",
    "connect": "connectrpc.com/connect", "protoreflect": "google.golang.org/protobuf/reflect/protoreflect", "wrapperspb": "google.golang.org/protobuf/types/known/wrapperspb",
    "pgx": "github.com/jackc/pgx/v5", "pgconn": "github.com/jackc/pgx/v5/pgconn", "pgxpool": "github.com/jackc/pgx/v5/pgxpool",
    "assert": "github.com/stretchr/testify/assert", "require": "github.com/stretchr/testify/require",
    "bytes": "bytes", "context": "context", "fmt": "fmt", "slog": "log/slog", "http": "net/http", "httptest": "net/http/httptest", "httptrace": "net/http/httptrace", "atomic": "sync/atomic",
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
    swap: tuple[str, str] = ("", "")  # 資料が文章で省いた所を、宣言に置き換える
    reason: str = ""


CONTRACTS = "implement-in-go/references/crosscutting/contracts.md"
SERIALIZABLE = "implement-in-go/references/crosscutting/serializable.md"
HANDLER = "implement-in-go/assets/examples/handler.md"
REPOSITORY = "implement-in-go/assets/examples/repository.md"
USECASE = "implement-in-go/assets/examples/usecase.md"
QUERY = "implement-in-go/assets/examples/query-service.md"
LIMIT = "playbook/assets/examples/borrow-limit.md"
LOGS = "implement-in-go/references/failures/log-attributes.md"
L = "api/internal/lending/loan"
SQLC = {"sqlcgen": f"{LOAN}/repository/sqlcgen"}
READ_SQLC = {"sqlcgen": f"{LOAN}/query/sqlcgen"}
SAMPLES = [
    Sample(CONTRACTS, "type Options struct", "internal/crosscutting/tx/contract.go"),
    Sample(CONTRACTS, "type Executor interface", "internal/crosscutting/rdb/executor.go"),
    Sample(SERIALIZABLE, "package rdb", "internal/crosscutting/rdb/serializable_contract.go"),
    Sample(CONTRACTS, "type Constraints map", "internal/crosscutting/rdb/translate.go", "package rdb\n"),
    Sample(CONTRACTS, "type Clock interface", "internal/crosscutting/clock/clock.go"),
    Sample(CONTRACTS, "type Generator interface", "internal/crosscutting/idgen/idgen.go"),
    Sample("implement-in-go/references/failures/kinds.md", "package errors", "internal/crosscutting/errors/errors.go"),
    Sample("implement-in-go/references/failures/tables.md", "package failure", "internal/crosscutting/failure/failure.go"),
    Sample("implement-in-go/references/failures/tables.md", "func sendFailure", "api/internal/external/mail/failure.go", "// Package mail は、通知を送る。\npackage mail\n\n", "\nfunc WithConnected(ctx context.Context) (context.Context, *atomic.Bool) { return withConnected(ctx) }\n\nfunc SendFailure(err error, connected bool) error { return sendFailure(err, connected) }\n"),
    Sample("implement-in-go/references/failures/errors.md", "errors.Stored(err", f"{L}/repository/marshaller/stored.go",
           "package marshaller\n\nfunc restoreBorrower(user vo.UserID, book vo.BookID, row sqlcgen.GetUserLoanStandingRow) (domain.Borrower, error) {\n",
           "\treturn domain.NewBorrower(user, book, loanvo.NewStanding(lent, loanvo.NoOverdue)), nil\n}\n\nvar _ = restoreBorrower\n", SQLC),
    Sample("implement-in-go/SKILL.md", "func ParseStatus", "internal/shared/vo/status.go",
           'package vo\n\nvar ErrUnknownStatus = errors.Define(errors.ErrInvalidInput, "status_unknown", "知らない状態")\n\n'),
    Sample("implement-in-go/references/model/domain-model.md", "type Loan interface", f"{L}/domain/loan.go", "package domain\n\n"),
    Sample(LOGS, "type Operation struct", "internal/crosscutting/log/operation.go", "package log\n\n"),
    Sample(LOGS, "delivery := ", "api/internal/lending/notices/handler/receive.go",
           "package handler\n\nfunc recordReceived(ctx context.Context, logger *slog.Logger, senderID, requestID, noticeID string, operationID log.OperationID, elapsed time.Duration) {\n",
           "}\n\nvar _ = recordReceived\n"),
    Sample(LOGS, "sweep := ", "api/internal/lending/notices/handler/sweep.go",
           "package handler\n\ntype sweeper interface {\n\tExecute(ctx context.Context, operationID log.OperationID) (usecase.SweepResult, error)\n}\n\n"
           "func recordSweep(ctx context.Context, logger *slog.Logger, publisher sweeper, sweepID string, operationID log.OperationID, elapsed time.Duration) {\n",
           "}\n\nvar _ = recordSweep\n", {"usecase": f"{API}/lending/notices/usecase"}),
    Sample("implement-in-go/references/usecase/usecase.md", "loan.IsReturned()", "", reason="破る例を並べる。成り立つ例は、下の貸出の例と同じ形である"),
    Sample(USECASE, "type BorrowBook struct", f"{L}/usecase/command/borrow_book.go", "package command\n\n"),
    Sample(USECASE, "type ViewMyLoans struct", f"{L}/usecase/query/view_my_loans.go", "package query\n\n"),
    Sample(USECASE, "type PublishOverdueNotices struct", "api/internal/lending/notices/usecase/publish.go", "package usecase\n\n",
           "\nfunc NewPublishOverdueNotices(m *tx.Manager, r OverdueNoticeRequests, p NoticePublisher, l *slog.Logger, relay contract.RelayID, batch contract.BatchSize) *PublishOverdueNotices {\n"
           "\treturn &PublishOverdueNotices{tx: m, requests: r, publisher: p, logger: l, relay: relay, batch: batch}\n}\n"),
    Sample(USECASE, "type fixedClock struct", f"{L}/repository/fixed_test.go", "package repository_test\n\n"),
    Sample(USECASE, "sut := command.NewBorrowBook", f"{L}/repository/sut_test.go",
           "package repository_test\n\nfunc newBorrowBook(now time.Time, loanID uuid.UUID, calendar loanvo.LibraryCalendar) *command.BorrowBook {\n",
           "\treturn sut\n}\n\nvar _ = newBorrowBook\n"),
    Sample(REPOSITORY, "loanConstraints = ", f"{L}/repository/find.go", "package repository\n\n", names=SQLC),
    Sample(REPOSITORY, "package marshaller", f"{L}/repository/marshaller/loan.go", names=SQLC),
    Sample(REPOSITORY, "func (r *LoanRepository) ApplyLent", f"{L}/repository/apply.go", "package repository\n\n"),
    Sample(REPOSITORY, "func TestLoanRepositoryApplyReturned", f"{L}/repository/loan_repository_test.go", "package repository_test\n\n"),
    Sample(QUERY, "CountActive(", f"{L}/query/count_active.go", "package query\n\n", names=READ_SQLC),
    Sample(QUERY, "for _, row := range rows", f"{L}/query/summaries.go",
           "package query\n\nfunc (q *LoanQuery) summaries(ctx context.Context, rows []sqlcgen.ListDueSoonestRow) ([]readusecase.DueLoan, error) {\n\tvar items []readusecase.DueLoan\n",
           "\treturn items, nil\n}\n", READ_SQLC),
    Sample(HANDLER, "func (s *LoanServer) BorrowBook", f"{L}/handler/borrow_book.go", "package handler\n\n"),
    Sample(HANDLER, "package dto", f"{L}/handler/dto/loan.go", names={"query": f"{LOAN}/usecase/query"}),
    Sample(HANDLER, "func OperationLogger", f"{L}/handler/interceptor.go", "package handler\n\n"),
    Sample(HANDLER, "package rpcerr", "api/internal/rpcerr/new.go"),
    Sample(HANDLER, "func main()", "api/cmd/api/main.go", "package main\n\n", "\t_ = mux\n\treturn ctx.Err()\n}\n",
           swap=("// run の中で", "func run(ctx context.Context, logger *slog.Logger) error {\n\tpool, readPool, ids, cfg := (*pgxpool.Pool)(nil), (*pgxpool.Pool)(nil), idgen.NewV7(), struct{ Issuer string }{}\n// run の中で")),
    Sample(HANDLER, "type fixedTokenVerifier struct", f"{L}/handler/verifier_test.go", "package handler_test\n\n"),
    Sample(HANDLER, "server := httptest.NewServer", f"{L}/handler/server_test.go",
           "package handler_test\n\nfunc newClient(t *testing.T, suite integrationtest.Suite, clk clock.Clock, ids idgen.Generator, subjectUserA authn.Subject) loanv1connect.LoanServiceClient {\n\tt.Helper()\n",
           "\treturn client\n}\n\nvar _ = newClient\n"),
    Sample(HANDLER, "path, handler := ", "api/internal/app/server.go",
           "package app\n\nfunc NewServer(service loanv1connect.LoanServiceHandler, interceptors []connect.Interceptor) *http.Server {\n\tmux := http.NewServeMux()\n",
           "\treturn server\n}\n"),
    Sample(HANDLER, "func TestWithReadMaxBytes", f"{L}/handler/read_max_bytes_test.go", "package handler_test\n\n"),
    Sample(HANDLER, "func TestOperationLogger", f"{L}/handler/operation_logger_test.go", "package handler_test\n\n"),
    Sample("verify-in-go/references/database-tests.md", "ContainerAttach", "", reason="Docker と dockertest の module が要る。止まり方ごとに container が残らないことは、手元で動かして確かめる"),
    Sample("verify-in-go/references/database-tests.md", "dockertest.Retry", "internal/crosscutting/integrationtest/open.go",
           "package integrationtest\n\ntype pinger interface{ Ping(ctx context.Context) error }\n\nfunc wait(ctx context.Context, database pinger) (err error) {\n",
           "\treturn err\n}\n\nvar _ = wait\n"),
    Sample("verify-in-go/assets/examples/domain-test.md", "package lending_test", "", reason="test-go-convention.sh が、examples/ のコードとして検査する"),
    Sample("verify-in-go/references/model-based-testing.md", "func TestRestoreBorrower", "", reason="貸出・返却と復元を持つ別の module と、形式モデルが生成したトレースが要る"),
    Sample("verify-in-go/assets/examples/concurrency-tools.md", "func WaitBlocked", "internal/crosscutting/integrationtest/concurrency.go"),
    Sample("verify-in-go/assets/examples/concurrency-borrow.md", "func TestBorrowBookRejectsConcurrentDuplicate", f"{L}/usecase/command/borrow_concurrency_test.go"),
    Sample("verify-in-go/assets/examples/concurrency-loans.md", "func TestLoanRepositoryFindBorrowerWaitsForCommittedCount", f"{L}/repository/loan_concurrency_test.go"),
    Sample("verify-in-go/assets/examples/concurrency-duty.md", "func TestLeaveShiftPreservesOnDuty", f"{L}/usecase/command/duty_concurrency_test.go"),
    Sample("verify-in-go/references/stateful-pbt.md", "package lending_test", "", reason="rapid と、別の module の被験体が要る"),
    Sample(LIMIT, 'id: "BDD-LENDING-002"', "", reason="テストの表の行だけを示す"),
    Sample(LIMIT, "const loanLimit = 5", "", reason="補う側の Borrow と同じ名前になる。例の全体は、別の module と実物の DB で動かして確かめる"),
    Sample(LIMIT, "var borrowTxOptions", "", reason="usecase の例と同じ名前になる。コミットの範囲だけを抜き出している"),
    Sample(LIMIT, "integrationtest.Receive(t, ctx", "", reason="競合のテストの途中だけを示す。全体の形は concurrency-borrow.md のコードで検査する"),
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
    """本体を省いた関数は、同じ宣言が補う側にあることを確かめて外す。"""
    def supplied(match: re.Match[str]) -> str:
        support = "".join(path.read_text() for name in ("support.go", "serializable.go") for path in (module / file).parent.glob(name))
        assert match[1] + " {" in support, f"{file} の宣言が、補う側と違う: {match[1]}"
        return ""
    return re.sub(r"(?:^//.*\n)*^(func [^\n]*[^{}\n])\n(?=\n|func |\Z)", supplied, code, flags=re.M)


class Samples(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        temporary = tempfile.TemporaryDirectory()
        cls.addClassCleanup(temporary.cleanup)
        cls.module = Path(temporary.name).resolve() / "library"
        shutil.copytree(TESTS / "samples", cls.module)
        shutil.copytree(SKILLS / "implement-in-go/assets", cls.module / "tools")
        (migration,) = blocks("verify-in-go/assets/examples/concurrency-duty.md", "sql")
        (cls.module / "db/migrations/2.sql").write_text(migration)
        for sample in SAMPLES:
            if not sample.file:
                continue
            (code,) = [block for block in blocks(sample.doc) if sample.mark in block] or [""]
            code = sample.before + bodies(code, cls.module, sample.file) + sample.after
            if sample.swap[0]:
                assert sample.swap[0] in code, sample.mark
                code = code.replace(sample.swap[0], sample.swap[1], 1)
            path = cls.module / sample.file
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(with_imports(code, sample.names))
            subprocess.run(["gofmt", "-w", str(path)], check=True)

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

    def test_schema_is_the_documented_one(self) -> None:
        supplied = "".join(path.read_text() for path in sorted((self.module / "db").rglob("*.sql")))
        for block in blocks(REPOSITORY, "sql"):
            self.assertIn(block, supplied)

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
            "use of internal package": ("api/internal/lending/loan/repository", "repository"),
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

    def test_tests_without_database_pass(self) -> None:
        self.run_go("test", "-skip", "^Test(ManagerRun(Outcome|Database|Deadlock|Isolation|HiddenConflict|OpenRows|BeforeCommit|ParseDeadlock|Swallowed|DoesNotRetryNonRetryable|StopsAfterRepeatedSerializationFailure)|ManagerFixesGuarantee|Manager(OwnsTransaction|IgnoresSessionDefaults)|PostgresIsolationObservesAnomalies|ReadManagerReadDatabase|Serializable(Read(ReadOnly)?|Isolation|MixedControl|UniqueKey|IgnoresSessionDefaults)|Executor(HidesTransaction|Accepts|Expires)|SerializableExecutorFromContext)$", f"./{L}/handler", "./internal/crosscutting/...", "./api/internal/external/...")

    @unittest.skipUnless(os.environ.get("DSN"), "DSN に、手元の一時の PostgreSQL を指定すると確かめる")
    def test_tests_with_database_pass(self) -> None:
        self.run_go("test", "-count=1", "-p=1", f"./{L}/repository", f"./{L}/usecase/command", "./internal/crosscutting/tx")


if __name__ == "__main__":
    unittest.main()
