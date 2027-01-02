#!/usr/bin/env python3
"""実行記録をモデルに照らす例を、資料から取り出して動かす。

守りのある貸出は説明でき、守りの無い貸出は説明できず、壊れたモデルは照合できないことを確かめる。
Quint の無い環境では、Go の部分だけを確かめる。
"""
import os
import re
import shutil
import subprocess
import tempfile
import unittest
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

TESTS = Path(__file__).resolve().parent
PLUGINS = TESTS.parents[4] / "plugins"
EXAMPLE = PLUGINS / "product-development/go-convention/skills/verify-in-go/assets/examples/recorded-run-test.md"
MODEL = PLUGINS / "shared-knowledge/formal-model/references/check-recorded-run.md"


def block(path: Path, language: str) -> str:
    found = re.search(rf"```{language}\n(.*?)```", path.read_text(), re.S)
    assert found is not None, f"{path} に {language} のコードが無い"
    return found[1]


class RecordedRun(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        temporary = tempfile.TemporaryDirectory()
        cls.addClassCleanup(temporary.cleanup)
        cls.module = Path(temporary.name).resolve() / "library"
        shutil.copytree(TESTS / "recorded-run", cls.module)
        (cls.module / "lending/testdata").mkdir()
        (cls.module / "lending/recorded_test.go").write_text(block(EXAMPLE, "go"))
        (cls.module / "lending/testdata/observed.qnt.tmpl").write_text(block(EXAMPLE, "text"))
        (cls.module / "check.sh").write_text(block(EXAMPLE, "bash"))
        model = block(MODEL, "quint")
        (cls.module / "lending.qnt").write_text(model)
        (cls.module / "broken.qnt").write_text(model.replace("giveBack", "giveback"))

    def run_command(self, *command: str, **environment: str) -> subprocess.CompletedProcess[str]:
        return subprocess.run(command, cwd=self.module, env=os.environ | environment, capture_output=True, text=True)

    def test_go_records_the_overlap(self) -> None:
        self.assertEqual(self.run_command("gofmt", "-l", ".").stdout, "")
        for command in (["go", "vet", "./..."], ["go", "test", "-race", "-count=20", "./..."]):
            result = self.run_command(*command)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    @unittest.skipUnless(shutil.which("quint"), "Quint があれば、記録をモデルに照らす所まで確かめる")
    def test_model_judges_the_records(self) -> None:
        def check(model: str, **environment: str) -> tuple[int, str]:
            result = self.run_command("bash", "check.sh", model, "./lending", **environment)
            return result.returncode, result.stdout + result.stderr

        with ThreadPoolExecutor() as pool:
            guarded = pool.submit(check, "lending.qnt")
            unguarded = pool.submit(check, "lending.qnt", WITHOUT_GUARD="1")
            broken = pool.submit(check, "broken.qnt")
        for (code, output), want, word in ((guarded.result(), 0, "説明できる"), (unguarded.result(), 3, "説明できない"), (broken.result(), 2, "照合できない")):
            self.assertEqual(code, want, output)
            self.assertIn(word, output)


if __name__ == "__main__":
    unittest.main()
