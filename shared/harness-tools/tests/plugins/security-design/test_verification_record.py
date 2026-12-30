"""単独で配布した権限設計の記録を検査する。"""

import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path


PACKAGE = Path(__file__).resolve().parents[5] / "plugins/product-development/security-design"
RECORD = """\
# 権限の検証の記録

## 閲覧する範囲

- **確かめる決まり**：運用担当が、自社の行だけを閲覧できる。
- **検証する根拠**：別の会社の行を閲覧すると、情報を取り戻せない。
- **違反とみなすこと**：運用担当に別の会社の行が返る。
- **道具と、選んだ理由**：Alloy。許可の関係を調べる。
- **試す範囲**：二社に対して運用担当が一人ずつ。
- **モデル**：まだ検証していない。`閲覧範囲.als`

## 未検証の範囲

該当なし。調べる予定の問いは上に記録した。
"""


class StandaloneVerificationRecordTest(unittest.TestCase):
    def test_security_package_can_check_without_design_pages(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            package = root / PACKAGE.name
            shutil.copytree(PACKAGE, package)
            checker = package / "internal/formal-model/scripts/verification_record.py"
            work = root / "資料"
            formal = work / "形式検証"
            formal.mkdir(parents=True)
            (formal / "検証の記録.md").write_text(RECORD, encoding="utf-8")
            model = formal / "閲覧範囲.als"
            model.write_text("module examples", encoding="utf-8")

            def check(path):
                return subprocess.run([sys.executable, "-I", str(checker), "check", str(path)],
                                      capture_output=True, text=True)

            result = check(work)
            self.assertEqual(result.returncode, 0, result.stderr)

            model.unlink()
            result = check(work)
            self.assertEqual(result.returncode, 1, result.stderr)
            self.assertIn("モデルが無い: 閲覧範囲.als", result.stderr)

            result = check(root / "存在しない資料")
            self.assertEqual(result.returncode, 2, result.stderr)
            self.assertIn("ディレクトリが無い", result.stderr)


if __name__ == "__main__":
    unittest.main()
