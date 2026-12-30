"""業務コアが、README.md のほかでユースケースに触れていないかを確かめる。

業務コアは、一つだけでも導入される。ここに無い資料へ判断を渡す文が残ると、作業者はその判断を落とす。
"""

import re
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from validation_cases import staged  # noqa: E402

PACKAGE = Path(__file__).resolve().parents[5] / "plugins/product-development/business-core"
MENTION = re.compile(r"ユース[・ ]?ケース|(?<![a-z])use[-_ ]?cases?(?![a-z])|user[-_ ]?journey|(?<![A-Za-z])(?-i:UJ)(?![A-Za-z])|体験の資料", re.IGNORECASE)


def mentions(package):
    """一番上の README.md のほかで、ユースケースに触れる行とファイル名。"""
    for path in sorted(package.rglob("*")):
        name = path.relative_to(package)
        if not path.is_file() or name == Path("README.md") or "__pycache__" in name.parts:
            continue
        if MENTION.search(str(name)):
            yield str(name)
        try:
            lines = path.read_text(encoding="utf-8").splitlines()
        except UnicodeDecodeError:
            continue
        yield from (f"{name}:{number}" for number, line in enumerate(lines, 1) if MENTION.search(line))


class NoUseCaseTest(unittest.TestCase):
    def test_package_has_no_mention(self):
        self.assertTrue((PACKAGE / "skills").is_dir(), PACKAGE)
        self.assertEqual(list(mentions(PACKAGE)), [], "業務コアの言葉で言い切るか、消す。共通の知識なら plugins/shared-knowledge/ を直す")

    def test_validation_cases_have_no_mention(self):
        self.assertEqual(list(mentions(staged("business-core"))), [])

    def test_mention_is_reported_except_in_the_top_readme(self):
        with tempfile.TemporaryDirectory() as work:
            root = Path(work)
            (root / "skills").mkdir()
            (root / "README.md").write_text("ユースケースは書かない\n", encoding="utf-8")
            (root / "skills/SKILL.md").write_text("決まり\nBECAUSE CASE\n", encoding="utf-8")
            self.assertEqual(list(mentions(root)), [])
            (root / "skills/README.md").write_text("一\nユースケースに渡す\n", encoding="utf-8")
            (root / "skills/user-journey.py").write_text('KINDS = {"UJ"}\n', encoding="utf-8")
            self.assertEqual(list(mentions(root)), ["skills/README.md:2", "skills/user-journey.py", "skills/user-journey.py:1"])


if __name__ == "__main__":
    unittest.main()
