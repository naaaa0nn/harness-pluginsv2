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
TEXT = f"""# 予約の形式検証

## 検証すること

### 検証1　応答を失っても、二重に予約しないか？

**確かめる決まり**：FAIL-1（{LINK}）

**検証する根拠**：席が無い人が来場する。

**違反とみなすこと**：一人に二件の予約がある。

**試す操作**：送り、応答を失い、送り直す。

**試す範囲**：申込者1人、送り直し2回。

**使った道具と、選んだ理由**：Quint。送り直す順序で結果が変わる。

**検証した結果**：違反は無かった（`再送.qnt`）。

**モデル自体の検証**：

- 正常な操作が成功する：`bookedTest`。
- 違反が起こりうる場面に達する：`lostTest`。
- 決まりを外すと違反が見つかる：識別子を外すと `onlyOne` に違反する。
- 前提に置いたこと：無い。

## 検証しないと決めたこと

### 途中で止まること

**対象の決まり**：{LINK} の FAIL-2

**検証しない根拠**：一つのトランザクションで確定する。

**分からないまま残ること**：無い。
"""


class FormalVerificationTest(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.root = Path(work.name).resolve()
        (self.root / "形式検証").mkdir()
        (self.root / "ソフトウェアアーキテクチャ.md").write_text(DESIGN, encoding="utf-8")
        (self.root / "形式検証/再送.qnt").write_text("run bookedTest = init\nrun lostTest = init\nval onlyOne = true\n", encoding="utf-8")

    def expect(self, text, status, message=""):
        (self.root / "形式検証/予約の形式検証.md").write_text(text, encoding="utf-8")
        result = subprocess.run([sys.executable, "-I", str(CHECK), "check", str(self.root)], capture_output=True, text=True)
        self.assertEqual(result.returncode, status, result.stderr)
        self.assertIn(message, result.stderr)

    def test_every_failure_must_be_listed(self):
        self.expect(TEXT, 0)
        self.expect(TEXT.replace(" の FAIL-2", ""), 1, "「FAIL-2」")
        self.expect(TEXT.replace(f"FAIL-1（{LINK}）", "FAIL-1"), 1, "「FAIL-1」")

    def test_record_form_is_checked(self):
        self.expect(TEXT.replace("- 前提に置いたこと：無い。\n", ""), 1, "「前提に置いたこと」が書かれていない")
        self.expect(TEXT.replace("`lostTest`", "`lost`"), 1, "結果のモデルに無い: lost")


if __name__ == "__main__":
    unittest.main()
