#!/usr/bin/env python3
"""技術設計の形式検証の資料が、機能の一枚と全体の一枚の壊れ方を漏れなく扱っているかの検査を確かめる。

資料の形とモデルとの対応は業務コアと同じ部品が判定するので、その網羅は業務コアのテストが持つ。
"""

import shutil
import socket
import subprocess
import sys
import tempfile
import unittest
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from design_set import FEATURE, FORMAL_CHECK, NOTICE, RECORD, SYSTEM, WHOLE, changed, run, write  # noqa: E402

EXAMPLES = Path(__file__).resolve().parents[5] / "plugins/product-development/technical-design/skills/formulate-formal-verification/assets/examples"
# 権限の期限と失効の見本で、守りを外すと違反が出る性質。asDesigned は、どの守りも外さない設計である。
TIMED = {
    "emergency": ["offExpiry", "offCheckAtCommit", "offApprovedExtend"],
    "revocation": ["offShortToken", "offStopReissue", "offCutConnection", "offRecheckJob"],
    "rotation": ["offAddFirst", "offWaitAll", "offStopOld"],
}


@unittest.skipUnless(shutil.which("quint") and shutil.which("java"), "quint と java が無いので、見本のモデルを動かさない")
class TimedAuthorityExampleTest(unittest.TestCase):
    def quint(self, *args):
        with tempfile.TemporaryDirectory() as work:
            shutil.copy(EXAMPLES / "権限の期限と失効.qnt", work)
            result = subprocess.run(["quint", args[0], "権限の期限と失効.qnt", *args[1:]], cwd=work, capture_output=True, text=True)
        return result.returncode, result.stdout + result.stderr

    def verify(self, module, kind, name, violated):
        # 並べて動かしても、ほかの quint と同じ port を取り合わないようにする。
        with socket.socket() as free:
            free.bind(("127.0.0.1", 0))
            port = free.getsockname()[1]
        status, output = self.quint("verify", "--backend=tlc", f"--server-endpoint=localhost:{port}", f"--main={module}", kind, name)
        self.assertIn("[violation]" if violated else "[ok] No violation found", output, f"{module} {name}")
        self.assertEqual(status, int(violated))

    def test_removing_each_guard_is_detected(self):
        for module in TIMED:
            status, output = self.quint("test", f"--main={module}")
            self.assertEqual(status, 0, output)
        checks = [(module, "--invariant", "asDesigned", False) for module in TIMED]
        checks += [(module, "--invariant", name, True) for module, broken in TIMED.items() for name in broken]
        checks += [("rotation", "--temporal", "finishes", False), ("rotation", "--temporal", "finishesWithoutResume", True)]
        with ThreadPoolExecutor(3) as pool:
            list(pool.map(lambda check: self.verify(*check), checks))


class FormalVerificationTest(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.root = Path(work.name).resolve()
        write(self.root)

    def expect(self, status, message="", files=None):
        write(self.root, files or {})
        result = run(FORMAL_CHECK, "check", self.root)
        self.assertEqual(result.returncode, status, result.stderr)
        self.assertIn(message, result.stderr)

    def record(self, old, new):
        return {"形式検証/検証の記録.md": changed(RECORD, old, new)}

    def test_every_page_with_failures_must_be_listed(self):
        self.expect(0)
        self.expect(1, "通知.md の「壊れ方の全部」", self.record(NOTICE, "通知の壊れ方"))
        self.expect(1, "全体.md の「壊れ方の全部」", self.record(WHOLE, "全体が止まったとき"))
        self.expect(1, "別の機能.md の「壊れ方の全部」", {"形式検証/検証の記録.md": RECORD, "機能/別の機能.md": FEATURE})

    def test_every_failure_needs_how_it_is_checked(self):
        self.expect(1, "通知.md の「送る前に止まる」", {"機能/通知.md": changed(FEATURE, "確かめていない。公開の前に、担当が処理を止めて試す", "")})
        self.expect(1, "全体.md の「データベースが止まる」", {"機能/通知.md": FEATURE, "全体.md": changed(SYSTEM, "[下の「どう確かめたか」](#どう確かめたか)", "試す")})

    def test_record_form_is_checked(self):
        self.expect(1, "「前提に置いたこと」の欄が無い", self.record("- **前提に置いたこと**：無い。\n", ""))
        self.expect(1, "モデルに無い: lost", self.record("届いた例**：`lostTest`", "届いた例**：`lost`"))

    def test_run_record_needs_example_agreement(self):
        self.expect(1, "「資料の例と同じ答えか」の欄が無い",
                    self.record("- **資料の例と同じ答えか**：応答喪失の例は `lostTest` で一致した。\n", ""))

    def test_omission_needs_who_accepted_what(self):
        accepted, loss = "省いた：遠野が2026年11月2日に引き受けた。自分だけが使う。", "一日分のメモが消える"
        head = "# 予約の検証の記録\n\n## 未検証の範囲\n\n| 確かめていないこと | 対象の決まり | 確かめない根拠 | 分からないまま残ること |\n|---|---|---|---|\n"
        self.root.joinpath("形式検証/予約の形式検証.md").unlink()

        def check(reason, loss, status, message=""):
            self.expect(status, message, {"形式検証/検証の記録.md": f"{head}| すべての失敗 | {NOTICE}と{WHOLE} | {reason} | {loss} |\n"})

        check(accepted, loss, 1, "どの検証にも挙がっていないモデル")
        self.root.joinpath("形式検証/再送.qnt").unlink()
        check(accepted, loss, 0)
        check("順序でも組み合わせでも変わらない：どちらの失敗も、読むだけで、何も変えない。", "無い", 0)
        check("小さい道具である", loss, 1, "の節が無い")
        check("省いた：小さい道具である", loss, 1, "省いた根拠が")
        check("省いた：<だれ>が2026年11月2日に引き受けた。急ぐ。", loss, 1, "書かれていない")
        check(accepted, "無い", 1, "引き受けた損が書かれていない")
        self.root.joinpath("形式検証/検証の記録.md").unlink()
        self.expect(1)

    def test_omission_beside_a_run_verification(self):
        self.expect(0, "", self.record("一つのトランザクションで確定する | 無い", "省いた：遠野が2026年11月2日に引き受けた。件数が少ない。 | 席が一つ余る"))
        self.expect(1, "省いた根拠が", self.record("一つのトランザクションで確定する", "省いた：件数が少ない"))


if __name__ == "__main__":
    unittest.main()
