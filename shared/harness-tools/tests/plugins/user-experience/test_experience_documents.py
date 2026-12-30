import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

PACKAGE = Path(__file__).resolve().parents[5] / "plugins/product-development/user-experience"
DOCUMENTS = PACKAGE / "internal/experience-documents"
CHECK = DOCUMENTS / "scripts/check-experience-doc.py"
USERS = PACKAGE / "internal/wireframe-figure/scripts/list-wireframe-users.py"

KINDS = {
    "終わりまでの一日.md": "day",
    "届くもの.md": "touchpoint",
    "賭けと反例.md": "evidence",
}
TOUCHPOINT = """# 届けるもの

## 届くもの

### [T01] 先に知る
"""


def run(script, *args):
    return subprocess.run([sys.executable, script, *args], capture_output=True, text=True)


class ExperienceDocumentsTest(unittest.TestCase):
    def test_example_sets_use_the_same_checker_as_readers(self):
        examples = DOCUMENTS / "examples"
        for name in ("短い投稿のSNS", "ネット通販"):
            for filename, kind in KINDS.items():
                with self.subTest(example=name, document=filename):
                    result = run(CHECK, examples / name / filename, "--kind", kind)
                    self.assertEqual(result.returncode, 0, result.stderr)

    def test_wording_and_figures_can_vary(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "紙.svg").write_text("<svg/>", encoding="utf-8")
            document = root / "題材.md"
            document.write_text(TOUCHPOINT + "\n![控え](紙.svg)\n\n" + """別の名前でもよい。 [先の場面](#t01-先に知る)

```md
### [T01] コードの内側
![説明](無い図.svg)
```
""", encoding="utf-8")
            result = run(CHECK, document, "--kind", "touchpoint")
            self.assertEqual(result.returncode, 0, result.stderr)

    def test_missing_section_duplicate_number_and_missing_targets_fail(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "ディレクトリ.svg").mkdir()
            document = root / "題材.md"
            document.write_text("""# 服を交換する

```md
## 届くもの
```

### [T01] 先に知る

### [T01] 後で知る

![図](無い.drawio.svg)
![別の図](ディレクトリ.svg)
[資料](無い.md)
""", encoding="utf-8")
            result = run(CHECK, document, "--kind", "touchpoint")
            self.assertEqual(result.returncode, 1)
            for failure in ("節が無い", "T01 が重複", "無い.drawio.svg", "ディレクトリ.svg", "無い.md"):
                self.assertIn(failure, result.stderr)

    def test_figure_users_include_documents_referencing_its_display(self):
        sample = DOCUMENTS / "examples/短い投稿のSNS/.assets/絞った.drawio.svg"
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            figure = root / "画面.drawio.svg"
            shutil.copyfile(sample, figure)
            screen = root / "画面.md"
            screen.write_text("![状態](画面.drawio.svg)\n", encoding="utf-8")
            day = root / "一日.md"
            day.write_text("[決めた時](画面.md#状態)\n", encoding="utf-8")
            ignored = root / "他の話.md"
            ignored.write_text("```md\n![画面](画面.drawio.svg)\n```\n", encoding="utf-8")
            result = run(USERS, figure, root)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(set(result.stdout.splitlines()), {f"資料: {screen}", f"資料: {day}"})


if __name__ == "__main__":
    unittest.main()
