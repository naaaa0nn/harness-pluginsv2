#!/usr/bin/env python3
"""リンク先の検査が、切れたリンクを落とし、生きたリンクと対象外の書き方を通すことを確かめる。"""
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

CHECKER = Path(__file__).resolve().parents[1] / "tools/check-links.py"
TARGET = """---
name: 見本
---
# 資料

## 目的1　成立した version では、最後まで進める

## 時計と ID ジェネレーター

## 同じ名前

## 同じ名前

## `develop-usecase` を使う（任意）

下線の見出し
---

> ### 引用の中の見出し
>
> 本文

<a id="明示した位置"></a>

<!--
## コメントの見出し
-->

```markdown
## コードの見出し
```
"""


class LinkTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name).resolve()
        subprocess.run(["git", "init", "-q", str(self.root)], check=True)
        self.write("docs/先.md", TARGET)
        self.write("README.md", "# 入口\n\n## 導入と更新\n")
        self.write("docs/図 1.svg", "<svg/>")

    def write(self, name, content, *, track=True):
        path = self.root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(content, encoding="utf-8")
        if track:
            subprocess.run(["git", "-C", str(self.root), "add", "-f", "--", name], check=True)

    def check(self, content, expected=None, name="docs/元.md"):
        self.write(name, content)
        result = subprocess.run([sys.executable, str(CHECKER), str(self.root)], text=True, capture_output=True)
        self.assertEqual(result.returncode, 1 if expected else 0, result.stdout + result.stderr)
        if expected:
            self.assertIn(expected, result.stderr)
        return result

    def test_living_links(self):
        for link in (
            "先.md", "先.md#資料", "../docs/", "/docs/先.md#資料", "#元", "<図 1.svg>", "図%201.svg",
            "先.md#目的1成立した-version-では最後まで進める", "先.md#時計と-id-ジェネレーター",
            "先.md#同じ名前", "先.md#同じ名前-1", "先.md#develop-usecase-を使う任意", "先.md#下線の見出し", "先.md#引用の中の見出し",
            "先.md#明示した位置", "先.md#%E8%B3%87%E6%96%99", '先.md#資料 "題"',
            "https://example.com/無い.md#無い", "https://github.com/naaaa0nn/harness-pluginsv2#導入と更新",
            "https://github.com/naaaa0nn/harness-pluginsv2/blob/main/docs/先.md#資料",
        ):
            with self.subTest(link=link):
                self.check(f"# 元\n\n[言葉]({link})\n")

    def test_broken_links(self):
        for link, expected in (
            ("無い.md", "指す先のファイルが無い"), ("無い.svg", "指す先のファイルが無い"),
            ("../../外.md", "指す先がリポジトリの外"), ("#無い", "指す先に見出しが無い"),
            ("先.md#無い", "指す先に見出しが無い"),
            ("先.md#目的1成立したversionでは最後まで進める", "指す先に見出しが無い"),
            ("先.md#時計とidジェネレーター", "指す先に見出しが無い"),
            ("先.md#同じ名前-2", "指す先に見出しが無い"),
            ("先.md#コメントの見出し", "指す先に見出しが無い"), ("先.md#コードの見出し", "指す先に見出しが無い"),
            ("https://github.com/naaaa0nn/harness-pluginsv2#無い", "指す先に見出しが無い"),
        ):
            with self.subTest(link=link):
                self.check(f"# 元\n\n[言葉]({link})\n", f"元.md:3: {expected}: {link}")

    def test_places_that_hold_links(self):
        for place in (
            "| 表 | [言葉]({}) |", "[`名前`]({})", "![図]({})", "[言葉][印]\n\n[印]: {}",
            "```gherkin\nThen: 終わる\n  NOTE: Rule: [決まり]({})\n```", "<!-- [言葉]({}) に従う -->",
            "<!-- 一行目\n     共通の記録（./{}）に従う。 -->",
        ):
            with self.subTest(place=place):
                self.check(place.format("先.md#資料"))
                self.check(place.format("先.md#無い"), "指す先に見出しが無い")

    def test_text_that_is_not_a_link(self):
        for text in (
            "`[言葉](無い.md)`", "```go\nfunc AsType[T error](err error)\n```", "[資料](<業務知識の資料への相対パス>)",
            "![図](<<資料名>.assets/<名前>.svg>)", "<!-- README.md を書く -->",
        ):
            with self.subTest(text=text):
                self.check(text + "\n")

    def test_every_failure_is_reported(self):
        result = self.check("[一](無い.md) と [二](先.md#無い)\n", "リンク: 2 件が不合格")
        self.assertEqual(result.stderr.count("FAIL:"), 2)

    def test_ignored_target(self):
        self.write(".gitignore", "手元.md\n")
        self.write("docs/手元.md", "# 手元\n", track=False)
        self.check("[言葉](手元.md)\n", "Git が無視している")

    def test_no_document_is_not_success(self):
        self.check("# 元\n")
        subprocess.run(["git", "-C", str(self.root), "rm", "-rqf", "."], check=True)
        result = subprocess.run([sys.executable, str(CHECKER), str(self.root)], text=True, capture_output=True)
        self.assertEqual(result.returncode, 1, result.stdout)
        self.assertIn("検査する資料が無い", result.stderr)

    def test_shared_source_is_checked_where_it_is_distributed(self):
        shared, copy = "plugins/shared-knowledge/k/SKILL.md", "plugins/foundations/p/internal/k/SKILL.md"
        self.write("plugins/foundations/p/internal/other/SKILL.md", "# 別\n")
        text = "[別](../../internal/other/SKILL.md)\n"
        self.check(text, "指す先のファイルが無い", name=shared)
        self.write(copy, text)
        self.check(text, name=shared)
        self.write(copy, "[別](../other/無い.md)\n")
        self.check(text, "指す先のファイルが無い", name=shared)


if __name__ == "__main__":
    unittest.main()
