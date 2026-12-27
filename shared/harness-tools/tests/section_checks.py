"""ひな形の必須の節を一つずつ消した資料を、資料の検査が落とすことを確かめる部品。

どの配布物の資料かは、使う側のテストが kinds と examples で渡す。
必須の節は、検査の部品を使わずにひな形の行から読む。部品が節を読み落としても、ここで見つかる。
"""

import re
import shutil
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[3] / "plugins/shared-knowledge/document-boundaries/scripts"))
from sections import section_problems  # noqa: E402

REASON = "該当なし。この題材では起きない。"


def templates(checker):
    return sorted((checker.parents[1] / "assets/templates").glob("*.md"))


def required(template):
    """必須の行の書き出し。固定の見出し、名前を入れる見出しの決まった部分、固定の小見出し。"""
    text = re.sub(r"<!--.*?-->|^```.*?^```", "", template.read_text(encoding="utf-8"), flags=re.DOTALL | re.MULTILINE)
    starts = []
    for line in text.splitlines():
        if re.match(r"#{1,6} ", line):
            start = re.split(r"[0-9]*[\s`]*<", line)[0].split(" — ")[0].rstrip()
            if start.strip("# "):
                starts.append(start)
        elif match := re.match(r"\*\*[^*<`]+\*\*(?=\s*$|\s*<)|- [^：*<`]+：", line):
            starts.append(match[0])
    return list(dict.fromkeys(starts))


def matches(line, start):
    return line == start or line.startswith(start) and (start.endswith(("*", "：", "[BDD-")) or re.match(r"[ 　0-9:]", line[len(start):]))


def ends(line, start):
    """小見出しで始まる節が、この行の手前で終わるか。箇条書きの小見出しは、太字の小見出しの中にある。"""
    if match := re.match(r"\*\*(?!所与)[^`*]+\*\*", line):
        return bool(match)
    return start.startswith("- ") and bool(re.match(r"- [^：]+：", line))


def without(text, start, *, body):
    """start で始まる節を消す。body が真なら、次の節までの中身も消す。"""
    lines, removing, fenced = [], False, False
    level = len(re.match(r"#*", start)[0])
    for line in text.splitlines():
        if not fenced and matches(line, start):
            removing = True
            continue
        heading = re.match(r"(#+) ", line)
        if removing and not fenced and (heading and (not level or len(heading[1]) <= level) or not level and ends(line, start)):
            removing = False
        fenced ^= line.startswith("```")
        if not (removing and body):
            lines.append(line)
    return "\n".join(lines) + "\n"


class SectionChecks:
    """unittest.TestCase と一緒に継承する。"""

    kinds = {}  # 名前: (検査, 当てるひな形, 見本)
    examples = None  # 見本を置いたディレクトリ

    def sources(self):
        for kind, (checker, template, path) in self.kinds.items():
            chosen = checker.parents[1] / "assets/templates" / template
            yield kind, checker, path, path.read_text(encoding="utf-8"), required(chosen)

    def test_each_missing_section_is_rejected_by_each_checker(self):
        with tempfile.TemporaryDirectory() as folder, ThreadPoolExecutor(4) as pool:
            # 置き場とリンクをそのまま保ち、節の抜けだけを違いにする。
            root = Path(folder)
            shutil.copytree(self.examples, root / "examples")
            jobs = []
            for kind, checker, path, text, starts in self.sources():
                self.assertTrue(starts, kind)
                place = root / "examples" / path.parent.relative_to(self.examples)
                intact = subprocess.run([sys.executable, "-I", str(checker), "check", str(place / path.name)], capture_output=True, text=True)
                self.assertEqual(intact.returncode, 0, intact.stdout + intact.stderr)
                for start in starts:
                    for body in (False, True):
                        broken = without(text, start, body=body)
                        self.assertNotEqual(broken, text, (kind, start))
                        variant = place / f"{len(jobs)}-{path.name}"
                        variant.write_text(broken, encoding="utf-8")
                        command = [sys.executable, "-I", str(checker), "check", str(variant)]
                        jobs.append((kind, start, body, pool.submit(subprocess.run, command, capture_output=True, text=True)))
            for kind, start, body, job in jobs:
                with self.subTest(kind, start=start, body=body):
                    result = job.result()
                    self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
                    name = start.strip("#*-： ")
                    self.assertTrue(any(name in line and ("が無い" in line or "が一つも無い" in line) for line in (result.stdout + result.stderr).splitlines()), result.stdout + result.stderr)

    def test_not_applicable_differs_from_missing_and_empty(self):
        for kind, checker, _, text, starts in self.sources():
            used = templates(checker)
            self.assertEqual(section_problems(used, text), [], kind)
            for start in starts:
                heading = next(line for line in text.splitlines() if matches(line, start))
                if start.startswith("#") and not heading.split(" — ")[0] == start:
                    continue
                for body, message in ((REASON, None), ("", "中身が無い"), ("該当なし", "理由が無い"), ("該当なし。", "理由が無い"), ("該当なし。<理由>", "理由が無い")):
                    with self.subTest(kind, start=start, body=body):
                        # 同じ名前の節が何度もある資料では、最初の一つだけを書き換える。
                        original = text.splitlines()
                        place = original.index(heading)
                        level = len(re.match(r"#*", start)[0])
                        following = [i for i in range(place + 1, len(original)) if (h := re.match(r"(#+) ", original[i])) and (not level or len(h[1]) <= level)
                                     or not level and ends(original[i], start)]
                        end = following[0] if following else len(original)
                        # 中に固定の節を持つ節は、その節を残す。
                        inner = next((i for i in range(place + 1, end) if re.match(r"#+ ", original[i])), end) if level else end
                        lead = [start + body] if not level else [original[place], "", body]
                        kept = original[inner:end] if any(s.startswith("#" * (level + 1)) for s in starts) and level else []
                        lines = original[:place] + lead + [""] + kept + original[end:]
                        problems = [issue for _, issue in section_problems(used, "\n".join(lines) + "\n")]
                        if message is None:
                            self.assertEqual(problems, [])
                        elif not (message == "中身が無い" and kept):
                            self.assertTrue(any(message in issue for issue in problems), problems)
