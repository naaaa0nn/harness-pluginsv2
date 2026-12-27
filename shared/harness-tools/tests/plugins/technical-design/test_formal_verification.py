#!/usr/bin/env python3
"""技術設計の形式検証の資料が、「壊れ方」の FAIL-<番号> を漏れなく扱っているかの検査を確かめる。

資料の形とモデルとの対応は業務コアと同じ部品が判定するので、その網羅は業務コアのテストが持つ。
"""

import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

PACKAGE = Path(__file__).resolve().parents[5] / "plugins/technical-design"
CHECK = PACKAGE / "skills/formulate-formal-verification/scripts/formal_verification.py"
DESIGN = "# 予約\n\n## 壊れ方\n\n| 壊れる場面 | 取り返せないこと |\n|---|---|\n| `FAIL-1` 応答を失う | 席。FAIL-9 は別の行の例 |\n| `FAIL-2` 途中で止まる | 席 |\n"
LINK = "[壊れ方](../ソフトウェアアーキテクチャ.md#壊れ方)"
TEXT = """# 予約の形式検証

応答を失っても、二重に予約しないかを、コンピューターで全部試した。

**識別子を付ければ、試した範囲では、二重にならなかった。**

## 決めてほしいこと

1. この設計を採るか。

## 決まりと、その理由

### 頼みごとに識別子を付ける

**変えると**：応答を失い、送り直した予約が二件になる。

**確かめた範囲**：申込者1人、送り直し2回。（[記録](検証の記録.md#検証1応答を失う)）

## この決まりでも残る危険

該当なし。試した失敗は、どれも識別子が防ぐ。

## 始める前に確かめること

該当なし。実物に頼る前提が無い。

## この資料で調べていないこと

- **待ち時間。** 負荷をかけて測る。

確かめ直す時は、[検証の記録](検証の記録.md)を使う。
"""
RECORDED = f"""# 予約の検証の記録

**条件**：1件。見つかった1件、ほかの条件か前提が防ぐ0件、未確認0件。

## 検証1　応答を失う

- **確かめる決まり**：FAIL-1（{LINK}）
- **検証する根拠**：席が無い人が来場する。
- **違反とみなすこと**：一人に二件の予約がある（`onlyOne`）。
- **道具と、選んだ理由**：Quint。送り直す順序で結果が変わる。
- **試す範囲**：申込者1人、送り直し2回。
- **モデル**：`再送.qnt`
- **正常に終わった例**：`bookedTest`。
- **違反が起こりうる場面に届いた例**：`lostTest`。
- **前提に置いたこと**：無い。
- **省いたこと**：料金。件数に関わらない。

```sh
quint verify "再送.qnt" --invariants onlyOne
```

| 条件 | 外したモデル | 落ちた性質 | 外すと起きたこと | 結果 |
|---|---|---|---|---|
| 識別子を付ける | `noKey` | `onlyOne` | 送り直した予約が二件になった | 見つかった |

## 確かめていないこと

| 確かめていないこと | 対象の決まり | 確かめない根拠 | 分からないまま残ること |
|---|---|---|---|
| 途中で止まること | {LINK} の FAIL-2 | 一つのトランザクションで確定する | 無い |
"""


class FormalVerificationTest(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.root = Path(work.name).resolve()
        (self.root / "形式検証").mkdir()
        (self.root / "ソフトウェアアーキテクチャ.md").write_text(DESIGN, encoding="utf-8")
        (self.root / "形式検証/再送.qnt").write_text("run bookedTest = init\nrun lostTest = init\nval onlyOne = true\naction noKey = step\n", encoding="utf-8")

    def expect(self, record, status, message=""):
        (self.root / "形式検証/予約の形式検証.md").write_text(TEXT, encoding="utf-8")
        (self.root / "形式検証/検証の記録.md").write_text(record, encoding="utf-8")
        result = subprocess.run([sys.executable, "-I", str(CHECK), "check", str(self.root)], capture_output=True, text=True)
        self.assertEqual(result.returncode, status, result.stderr)
        self.assertIn(message, result.stderr)

    def test_every_failure_must_be_listed(self):
        self.expect(RECORDED, 0)
        self.expect(RECORDED.replace(" の FAIL-2", ""), 1, "「FAIL-2」")
        self.expect(RECORDED.replace(f"FAIL-1（{LINK}）", "FAIL-1"), 1, "「FAIL-1」")

    def test_record_form_is_checked(self):
        self.expect(RECORDED.replace("- **前提に置いたこと**：無い。\n", ""), 1, "「前提に置いたこと」の欄が無い")
        self.expect(RECORDED.replace("`lostTest`", "`lost`"), 1, "モデルに無い: lost")


    def test_omission_needs_who_accepted_what(self):
        row = "| 二つの失敗 | {link} の FAIL-1、FAIL-2 | {reason} | {loss} |"
        accepted, loss = "省いた：遠野が2026年11月2日に引き受けた。自分だけが使う。", "一日分のメモが消える"
        head = "# 予約の検証の記録\n\n## 確かめていないこと\n\n| 確かめていないこと | 対象の決まり | 確かめない根拠 | 分からないまま残ること |\n|---|---|---|---|\n"

        def check(reason, loss, status, message=""):
            (self.root / "形式検証/検証の記録.md").write_text(head + row.format(link=LINK, reason=reason, loss=loss) + "\n", encoding="utf-8")
            result = subprocess.run([sys.executable, "-I", str(CHECK), "check", str(self.root)], capture_output=True, text=True)
            self.assertEqual(result.returncode, status, result.stderr)
            self.assertIn(message, result.stderr)

        check(accepted, loss, 1, "どの検証にも挙がっていないモデル")
        (self.root / "形式検証/再送.qnt").unlink()
        check(accepted, loss, 0)
        check("順序でも組み合わせでも変わらない：どちらの失敗も、読むだけで、何も変えない。", "無い", 0)
        check("小さい道具である", loss, 1, "の節が無い")
        check("省いた：小さい道具である", loss, 1, "省いた根拠が")
        check("省いた：<だれ>が2026年11月2日に引き受けた。急ぐ。", loss, 1, "書かれていない")
        check(accepted, "無い", 1, "引き受けた損が書かれていない")
        (self.root / "形式検証/検証の記録.md").unlink()
        result = subprocess.run([sys.executable, "-I", str(CHECK), "check", str(self.root)], capture_output=True, text=True)
        self.assertEqual(result.returncode, 1, result.stderr)

    def test_omission_beside_a_run_verification(self):
        self.expect(RECORDED.replace("一つのトランザクションで確定する | 無い", "省いた：遠野が2026年11月2日に引き受けた。件数が少ない。 | 席が一つ余る"), 0)
        self.expect(RECORDED.replace("一つのトランザクションで確定する", "省いた：件数が少ない"), 1, "省いた根拠が")


if __name__ == "__main__":
    unittest.main()
