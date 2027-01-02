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
LENDING = f"{MODULE}/internal/contexts/lending"
ITEM, BORROWER = f"{LENDING}/domain/item", f"{LENDING}/domain/borrower"

# 差し込む時に足す import。資料の中で使う名前から選ぶ。
IMPORTS = {
    "item": ITEM, "borrower": BORROWER, "event": f"{LENDING}/domain/event", "vo": f"{LENDING}/domain/vo", "sharedvo": f"{SHARED}/shared/vo",
    "orchestration": f"{LENDING}/usecase/orchestration", "command": f"{LENDING}/usecase/command", "readusecase": f"{LENDING}/usecase/query",
    "repository": f"{LENDING}/repository", "builders": f"{LENDING}/repository/builders", "marshaller": f"{LENDING}/repository/marshaller",
    "lending": f"{API}/handler/lending", "dto": f"{API}/handler/lending/dto", "testsqlcgen": f"{LENDING}/testsqlcgen", "contract": f"{SHARED}/contracts/notice",
    "lendingv1": f"{MODULE}/gen/lending/v1", "lendingv1connect": f"{MODULE}/gen/lending/v1/lendingv1connect",
    "commonv1": f"{MODULE}/gen/common/v1", "interceptor": f"{API}/interceptor", "authn": f"{API}/authn",
    "app": f"{API}/app", "process": f"{API}/process", "rpcerr": f"{API}/rpcerr",
    "integrationtest": f"{CROSS}/integrationtest", "dockertest": f"{CROSS}/dockertest", "dbassert": f"{CROSS}/integrationtest/dbassert",
    "tx": f"{CROSS}/tx", "rdb": f"{CROSS}/rdb", "errors": f"{CROSS}/errors", "log": f"{CROSS}/log", "failure": f"{CROSS}/failure",
    "clock": f"{CROSS}/clock", "idgen": f"{CROSS}/idgen",
    "connect": "connectrpc.com/connect", "protoreflect": "google.golang.org/protobuf/reflect/protoreflect", "wrapperspb": "google.golang.org/protobuf/types/known/wrapperspb",
    "pgx": "github.com/jackc/pgx/v5", "pgconn": "github.com/jackc/pgx/v5/pgconn", "pgxpool": "github.com/jackc/pgx/v5/pgxpool",
    "assert": "github.com/stretchr/testify/assert", "require": "github.com/stretchr/testify/require",
    "query": f"{LENDING}/query", "notices": f"{LENDING}/usecase/procedure/notices", "mail": f"{LENDING}/external/mail",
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


TRANSACTIONS = "implement-in-go/references/crosscutting/start-and-join-transactions.md"
TIME_AND_ID = "implement-in-go/references/crosscutting/operation-time-and-id.md"
SERIALIZABLE = "implement-in-go/references/crosscutting/serializable.md"
NOTICES = "implement-in-go/assets/snippets/overdue-notices.md"
LIMIT = "playbook/assets/examples/borrow-limit.md"
LOGS = "implement-in-go/references/failures/log-attributes.md"
L = "internal/contexts/lending"
READ_SQLC = {"sqlcgen": f"{LENDING}/query/sqlcgen"}
SAMPLES = [
    Sample(TRANSACTIONS, "type Options struct", "internal/crosscutting/tx/contract.go"),
    Sample(TRANSACTIONS, "type Executor interface", "internal/crosscutting/rdb/executor.go"),
    Sample(SERIALIZABLE, "package rdb", "internal/crosscutting/rdb/serializable_contract.go"),
    Sample("implement-in-go/references/failures/translate-postgresql-errors.md", "type Constraints map", "internal/crosscutting/rdb/translate.go", "package rdb\n"),
    Sample(TIME_AND_ID, "type Clock interface", "internal/crosscutting/clock/clock.go"),
    Sample(TIME_AND_ID, "type Generator interface", "internal/crosscutting/idgen/idgen.go"),
    Sample("implement-in-go/references/failures/kinds.md", "package errors", "internal/crosscutting/errors/errors.go"),
    Sample("implement-in-go/references/failures/failure-responses.md", "package failure", "internal/crosscutting/failure/failure.go", overlay=True),
    Sample("implement-in-go/references/failures/http-change-outcome.md", "func sendFailure", "internal/contexts/lending/external/mail/failure.go", "// Package mail は、通知を送る。\npackage mail\n\n", "\nfunc WithConnected(ctx context.Context) (context.Context, *atomic.Bool) { return withConnected(ctx) }\n\nfunc SendFailure(err error, connected bool) error { return sendFailure(err, connected) }\n"),
    Sample("implement-in-go/references/failures/errors.md", "errors.Stored(err", "", reason="利用者のリポジトリの例から、保存値の拒否だけを抜き出している"),
    Sample("implement-in-go/references/model/types-and-judgement.md", "func ParseStatus", "internal/contexts/lending/domain/vo/status.go",
           'package vo\n\nvar ErrUnknownStatus = errors.Define(errors.ErrInvalidInput, "status_unknown", "知らない状態")\n\n'),
    Sample("implement-in-go/references/model/domain-model.md", "borrower.Borrow(itemID", "", reason="見本の borrow_item.go から、二つのコマンドの呼び出しだけを抜き出している"),
    Sample("implement-in-go/references/model/domain-model.md", "type Hold interface", "", reason="次の状態を保存する集約の例である。見本の業務に取り置きが無い"),
    Sample(LOGS, "type Operation struct", "internal/crosscutting/log/operation.go", "package log\n\n"),
    Sample(LOGS, "delivery := ", "api/internal/handler/lending/receive.go",
           "package lending\n\nfunc recordReceived(ctx context.Context, logger *slog.Logger, senderID, requestID, noticeID string, operationID log.OperationID, elapsed time.Duration) {\n",
           "}\n\nvar _ = recordReceived\n"),
    Sample(LOGS, "sweep := ", "api/internal/handler/lending/sweep.go",
           "package lending\n\ntype sweeper interface {\n\tExecute(ctx context.Context, operationID log.OperationID) (notices.SweepResult, error)\n}\n\n"
           "func recordSweep(ctx context.Context, logger *slog.Logger, publisher sweeper, sweepID string, operationID log.OperationID, elapsed time.Duration) {\n",
           "}\n\nvar _ = recordSweep\n"),
    Sample("implement-in-go/assets/examples/docs/静的検査.md", "package command", "", reason="layers が止めることを示す違反の例である。止まることは test_layers.py が確かめる"),
    Sample("implement-in-go/references/usecase/usecase.md", "current.IsOnLoan()", "", reason="破る例を並べる。成り立つ例は、下の貸出の例と同じ形である"),
    Sample(NOTICES, "type PublishOverdueNoticesUsecase struct", "internal/contexts/lending/usecase/procedure/notices/publish.go", "package notices\n\n",
           "\nfunc NewPublishOverdueNoticesUsecase(m *tx.Manager, r OverdueNoticeRepository, p NoticePublisher, l *slog.Logger, relay contract.RelayID, batch contract.BatchSize) *PublishOverdueNoticesUsecase {\n"
           "\treturn &PublishOverdueNoticesUsecase{tx: m, requests: r, publisher: p, logger: l, relay: relay, batch: batch}\n}\n"),
    Sample("implement-in-go/references/query/query-service.md", "failure.GaveUp", f"{L}/query/exclude_broken.go",
           "package query\n\nfunc excludeBroken(ctx context.Context, logger *slog.Logger, rows []sqlcgen.ListBorrowedItemsRow) ([]readusecase.BorrowedItem, error) {\n\tvar items []readusecase.BorrowedItem\n",
           "\treturn items, nil\n}\n\nvar _ = excludeBroken\n\n"
           "func listBorrowedItemsRowToBorrowedItem(row sqlcgen.ListBorrowedItemsRow) (readusecase.BorrowedItem, error) {\n"
           "\tif row.Title == \"\" {\n\t\treturn readusecase.BorrowedItem{}, errors.Stored(nil, \"restore_borrowed_item\")\n\t}\n"
           "\treturn readusecase.BorrowedItem{Item: sharedvo.NewItemIDFromUUID(row.ItemID.Bytes), Title: row.Title, Due: vo.NewDue(row.DueOn)}, nil\n}\n", READ_SQLC),
    Sample(NOTICES, "type Publisher struct", "internal/contexts/lending/external/mail/publisher.go", "package mail\n\n"),
    Sample(NOTICES, "func TestPublisherPublish", "internal/contexts/lending/external/mail/publisher_test.go"),
    Sample("verify-in-go/references/database-tests.md", "ContainerAttach", "", reason="見本の dockertest.go から抜き出している。止まり方ごとに container が残らないことは、手元で動かして確かめる"),
    Sample("verify-in-go/references/database-tests.md", "dockertest.Retry", "internal/crosscutting/integrationtest/open.go",
           "package integrationtest\n\ntype pinger interface{ Ping(ctx context.Context) error }\n\nfunc wait(ctx context.Context, database pinger) (err error) {\n",
           "\treturn err\n}\n\nvar _ = wait\n", {"dockertest": "github.com/ory/dockertest/v4"}),
    Sample("verify-in-go/assets/examples/domain-test.md", "package lending_test", "", reason="test-go-convention.sh が、examples/ のコードとして検査する"),
    Sample("verify-in-go/assets/examples/model-based-test.md", "func TestRestoreBorrower", "", reason="貸出・返却と復元を持つ別の module と、形式モデルが生成したトレースが要る"),
    Sample("verify-in-go/references/concurrency-tests.md", "second.WaitsFor(first)", "", reason="見本の borrow_concurrency_test.go を短くした抜粋である"),
    Sample("verify-in-go/references/concurrency-tests.md", "interleave.Explore", "", reason="見本の borrow_concurrency_test.go を短くした抜粋である"),
    Sample("verify-in-go/assets/examples/concurrency-duty.md", "func TestLeaveShiftPreservesOnDuty", f"{L}/usecase/command/duty_concurrency_test.go"),
    Sample("verify-in-go/assets/examples/recorded-run-test.md", "func TestBorrowRecorded", "", reason="test_recorded_run.py が、貸出とモデルを添えて動かす"),
    Sample("change-in-go/references/compare-old-and-new-rules.md", "func TestMembershipLoanLimitChange", f"{L}/domain/vo/membership_change_test.go", "package vo_test\n\n"),
    Sample("verify-in-go/assets/examples/stateful-pbt.md", "package lending_test", "", reason="rapid と、別の module の被験体が要る"),
    Sample(LIMIT, 'id: "BDD-LENDING-002"', "", reason="テストの表の行だけを示す"),
    Sample(LIMIT, "const loanLimit = 10", "", reason="見本の borrower.go から抜き出している"),
    Sample(LIMIT, "var borrowTxOptions", "", reason="見本の borrow_item.go から抜き出している"),
    Sample(LIMIT, "interleave.New(t, db)", "", reason="見本の borrow_concurrency_test.go から抜き出している"),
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
        # SERIALIZABLE の資料のとおり、Serializable の時だけ、処理の失敗をコミットで確かめる。
        manager = cls.module / "internal/crosscutting/tx/manager.go"
        refusal = "\tcase err != nil:\n\t\treturn zero, err\n"
        text = manager.read_text()
        assert text.count(refusal) == 1
        manager.write_text(text.replace(refusal, "\tcase err != nil && how.level == Serializable:\n\t\treturn zero, confirm(ctx, conn, logger, err)\n" + refusal))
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

    def test_traces_reach_every_answer(self) -> None:
        traces = json.loads((PROJECT / "internal/contexts/lending/usecase/orchestration/testdata/traces.json").read_text())
        answers = {(step["op"], step.get("reason", "")) for trace in traces for step in trace["steps"]}
        self.assertEqual(answers, {
            ("borrow", ""), ("borrow", "overdue"), ("borrow", "member_suspended"), ("borrow", "loan_limit"), ("borrow", "item_on_loan"),
            ("return", ""), ("return", "item_not_on_loan"), ("return", "item_changed"), ("advance", ""),
        })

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
            "use of internal package": ("internal/contexts/lending/repository", "repository"),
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
        self.run_go("test", f"./{L}/domain/...", f"./{L}/external/...", "./internal/shared/...", "./api/internal/app", "./api/internal/process", "./api/internal/rpcerr",
                    "./internal/crosscutting/errors", "./internal/crosscutting/failure")

    @unittest.skipUnless(os.environ.get("SAMPLE_DB"), "SAMPLE_DB=1 で、Docker の PostgreSQL を使うテストも走らせる")
    def test_all_tests_pass(self) -> None:
        self.run_go("test", "-count=1", "-shuffle=on", "./...")


if __name__ == "__main__":
    unittest.main()
