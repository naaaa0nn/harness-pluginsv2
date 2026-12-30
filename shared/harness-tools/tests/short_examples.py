"""スキルに置いた短い例が、ひな形の節と表の形を持ち、一枚で読める長さで、選ぶ案内から届くことを確かめる部品。

どの例がどのひな形に従うかは、使う側のテストが documents（例、ひな形、例を選ぶ案内の組）で渡す。
"""

import re

from section_checks import fixed_rows, section_problems

LIMIT = 4000
PLACEHOLDER = re.compile(r"<(?!br/>|!--)[^<>\n]*[ぁ-んァ-ヶ一-龠][^<>\n]*>")


def chapters(text):
    return [line for line in re.sub(r"^```.*?^```", "", text, flags=re.DOTALL | re.MULTILINE).splitlines() if line.startswith("## ")]


def table_heads(text):
    return {row for row in fixed_rows(text) if row.startswith("|")}


def problems(text, template):
    source = re.sub(r"<!--.*?-->", "", template.read_text(encoding="utf-8"), flags=re.DOTALL)
    yield from (issue for _, issue in section_problems([template], text))
    if chapters(text) != chapters(source):
        yield "章の名前か順が、ひな形と違う"
    for head in sorted(table_heads(text) - table_heads(source)):
        yield f"表の列が、ひな形に無い: {head}"
    if found := PLACEHOLDER.search(text):
        yield f"ひな形の書き込み欄が残っている: {found[0]}"
    if len(text) > LIMIT:
        yield f"{LIMIT}字を超えている: {len(text)}字"


class ShortExampleChecks:
    documents = ()

    def test_examples_follow_the_template(self):
        self.assertTrue(self.documents)
        for example, template, _ in self.documents:
            with self.subTest(example.name):
                self.assertEqual(list(problems(example.read_text(encoding="utf-8"), template)), [])

    def test_each_example_is_offered_once(self):
        """例を選ぶ案内が一か所だけにあり、置いた例がすべてそこから届く。"""
        for example, _, guide in self.documents:
            with self.subTest(example.name):
                self.assertEqual(guide.read_text(encoding="utf-8").count(f"](assets/examples/{example.name})"), 1)
                self.assertEqual(guide.parent / "assets/examples" / example.name, example)

    def test_broken_example_is_rejected(self):
        for example, template, _ in self.documents:
            text = example.read_text(encoding="utf-8")
            names = chapters(text)
            for broken in (
                text.replace(names[-1] + "\n", "", 1),
                text.replace(names[0] + "\n", "## 入れ替え\n", 1).replace(names[1] + "\n", names[0] + "\n", 1).replace("## 入れ替え\n", names[1] + "\n", 1),
                re.sub(r"^\| ", "| 足した列 | ", text, count=1, flags=re.MULTILINE),
                text + "\n<だれが何をするか>\n",
                text + "長" * LIMIT,
            ):
                with self.subTest(example.name):
                    self.assertNotEqual(broken, text)
                    self.assertTrue(list(problems(broken, template)))
