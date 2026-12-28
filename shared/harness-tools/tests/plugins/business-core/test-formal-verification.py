#!/usr/bin/env python3
"""形式検証の資料が、決まりを漏れなく扱い、モデルと対応しているかの検査を確かめる。"""

import re
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

SKILL = Path(__file__).resolve().parents[5] / "plugins/business-core/skills/formulate-formal-verification"
CHECK = SKILL / "scripts/formal_verification.py"
EXAMPLES = SKILL.parents[1] / "internal/worked-examples/examples"
TEMPLATES = {
    "抽象モデル": SKILL / "assets/templates/abstract-model.md",
    "記録": SKILL.parents[1] / "internal/formal-model/assets/templates/verification-record.md",
}
PLACE = "業務領域/1_予約/形式検証"
DOCUMENT, RECORD = f"{PLACE}/予約の抽象モデル.md", f"{PLACE}/検証の記録.md"
KNOWLEDGE = """# 予約の業務知識

## いつも成り立つこと

- **予約の合計は、定員以下である。** 超えると、席に座れない人が出る。
- **確定した予約は、変わらない。** 変わると、来る人が分からなくなる。
"""
PERSISTENCE = """# 予約の永続化

### [BDD-BOOKING-001] 二人が同時に予約しても、定員を超えない

### 操作が重なったとき

| 判定に使った事実 | 確定するまでに変わったとき | BDD |
|---|---|---|
| 予約の合計 | 数え直して拒む | BDD-BOOKING-001 |
"""
TEXT = """# 予約の抽象モデル

予約の業務知識を、集合と操作に書き直した。定員を超えないかが分かる。

**確定する時に数え直せば、試した範囲では、定員を超えなかった。**

調べ方と結果は[検証の記録](検証の記録.md)にある。

## 決めてほしいこと

1. この決まりを採るか。

## 扱うことと、扱わないこと

| 業務にあるもの | 扱い | 扱わなくても答えが変わらない理由か、どこで確かめるか |
|---|---|---|
| 席の場所 | 扱わない | 数だけで決まる |

## 集合と関係

| 集合 | 入るもの | 入らないもの | いつ増え、変わり、消えるか |
|---|---|---|---|
| 申込み | 答えが出る前のものも含む | 見ただけのもの | 申し込むと増え、消えない |

## 導く値

該当なし。記録した値だけで決まる。

## 集合の分割

| 分けるもの | 部分 | 当てはまる条件 | 次に移れる部分 |
|---|---|---|---|
| 申込み | 予約 | 成立した | 移らない |

## 不変条件

| 記号 | 不変条件 | 破れると、業務で起きること | 元の決まり |
|---|---|---|---|
| `I1` | 予約の合計は、定員以下である | 座れない人が出る | [いつも成り立つこと](../予約の業務知識.md#いつも成り立つこと) |
| `I2` | 成立した時刻は、今より後にならない | 起きていないことが起きたことになる | 補った：次の状態を示すために要る |

```text
I1  合計(予約) ≤ 定員
I2  ∀ r ∈ 予約.  成立(r) ≤ 今
```

## 操作の答えについての約束

| 記号 | 約束 | どの時点の事実と比べるか | 破れると、業務で起きること |
|---|---|---|---|
| `A1` | 残りがあれば断らない | 確定する時点 | 空いた席に座れない |

```text
A1  残り ≥ 1  ⇒  答え = 成立
```

## 操作

| 操作 | だれが | 事後条件 | フレーム条件 | 断ったとき |
|---|---|---|---|---|
| `O1` 申し込む | 申込者 | 予約が一件増える | ほかの予約 | 何も変わらない |

## 事前条件

| 事前条件 | いつ分かるか | 外すと破れるもの | 外すと、業務で起きること |
|---|---|---|---|
| `O1` ① 残りが1以上である | 残す前に調べられる | `I1` | 二人が残り1を読み、二人とも確定する |

## 見る、確かめ直す、残す

| 操作 | 見る時点 | 確かめ直す時点 | 残す時点 | あいだに割り込みうること |
|---|---|---|---|---|
| `O1` | 申し込む時 | 確定する時 | その直後 | 確かめ直すまでに、ほかの申込み。残すまでは無い（`P1`） |

## 時刻が進むと変わること

該当なし。時刻で変わる決まりが無い。

## 前提

| 記号 | 前提 | 何を見れば確かめられるか | だれが、いつ確かめるか | 成り立たないと破れるもの |
|---|---|---|---|---|
| `P1` | 数え直してから残すまで割り込まない | 二人を同時に確定させる | 作る人が、公開の前に | `I1`。座れない人が出る |

## この決まりでも残る危険

| だれに何が起きるか | もう決まっている扱い | 何で気づくか |
|---|---|---|
| 予約した人が座れない。席が壊れると起きる | 返金する | 当日の朝の点検 |

## 確かめた範囲

| 確かめた問い | 対象の数と、含めた出来事 | 結果 | 記録 |
|---|---|---|---|
| 二人が同時でも定員を超えないか | 申込者2人、定員1人 | 超えない | [同時の予約](検証の記録.md#二人が同時に予約する) |
"""
RECORDED = """# 予約の検証の記録

**条件**：3件。見つかった1件、ほかの条件か前提が防ぐ1件、未確認1件。

## 二人が同時に予約する

- **確かめる決まり**：[予約の合計は、定員以下である。](../予約の業務知識.md#いつも成り立つこと)、[BDD-BOOKING-001](../予約の永続化.md#bdd-booking-001-二人が同時に予約しても定員を超えない)
- **検証する根拠**：席が無い人が来場する。
- **違反とみなすこと**：予約の合計が定員より多い（`withinCapacity`）。
- **道具と、選んだ理由**：Quint。読んだ後の割り込みで結果が変わる。
- **試す範囲**：申込者2人、定員1人。
- **モデル**：`定員.qnt`、条件を外したものは `定員_直す前.qnt`
- **正常に終わった例**：`bookedTest`。一人が予約を確定する。
- **違反が起こりうる場面に届いた例**：`bothReadLastTest`。二人とも残り1を読む。
- **前提に置いたこと**：無い。
- **省いたこと**：支払い。残りの数え方に使わない。

```sh
quint verify "定員.qnt" --backend=tlc --invariants withinCapacity
```

| 条件 | 外したモデル | 落ちた性質 | 外すと起きたこと | 結果 |
|---|---|---|---|---|
| 確定する時に数え直す | `stepAsRead` | `withinCapacity` | 二人とも残り1を読み、二人とも確定した | 見つかった |
| 一人が二度申し込まない | `stepTwice` | ― | ― | ほかの条件か前提が防ぐ：数え直しが断る |
| 前提：定員は変わらない | ― | ― | ― | 未確認：変える操作をモデルに入れていない |

## 確かめていないこと

| 確かめていないこと | 対象の決まり | 確かめない根拠 | 分からないまま残ること |
|---|---|---|---|
| 確定した予約が変わらないこと | [確定した予約は、変わらない。](../予約の業務知識.md#いつも成り立つこと) | 変える操作が一つも無い | 無い |
"""
PENDING = "- **モデル**：まだ検証していない。\n"
RUNS = "run bookedTest = init\nrun bothReadLastTest = init\nval withinCapacity = true\n"
MODEL = "// I1 I2 A1\n" + RUNS
MUTANT = RUNS + "  action stepAsRead = step\n  action stepTwice = step\n  action stepBy(r: bool): bool = step\n"


class FormalVerificationTest(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.root = Path(work.name).resolve()
        self.write("業務領域/1_予約/予約の業務知識.md", KNOWLEDGE)
        self.write("業務領域/1_予約/予約の永続化.md", PERSISTENCE)
        self.write(f"{PLACE}/定員.qnt", MODEL)
        self.write(f"{PLACE}/定員_直す前.qnt", MUTANT)
        self.write(DOCUMENT, TEXT)
        self.write(RECORD, RECORDED)

    def write(self, name, text):
        path = self.root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8")
        return path

    def expect(self, status, message="", root=None):
        result = subprocess.run([sys.executable, "-I", str(CHECK), "check", str(root or self.root)], capture_output=True, text=True)
        self.assertEqual(result.returncode, status, result.stderr)
        self.assertIn(message, result.stderr)

    def expect_changed(self, name, original, old, new, message):
        """一か所を壊すと落ち、戻すと通ることを確かめる。"""
        self.assertIn(old, original)
        self.write(name, original.replace(old, new, 1))
        self.expect(1, message)
        self.write(name, original)

    def expect_text(self, old, new, message):
        self.expect_changed(DOCUMENT, TEXT, old, new, message)

    def expect_record(self, old, new, message):
        self.expect_changed(RECORD, RECORDED, old, new, message)

    def planned(self):
        """動かす前の記録。モデルより下の欄と、コマンドと、条件の表が無い。"""
        head, rest = RECORDED.split("- **モデル**：")
        return head.replace("**条件**：3件。見つかった1件、ほかの条件か前提が防ぐ1件、未確認1件。\n\n", "") + PENDING + "\n## " + rest.split("\n## ", 1)[1]

    def test_written_documents_are_accepted(self):
        self.expect(0)

    def test_example_of_the_abstract_model_is_accepted(self):
        self.expect(0, root=EXAMPLES / "レンタルスペース/業務領域/1_予約")

    def test_bundled_examples_are_accepted(self):
        self.assertTrue(list(EXAMPLES.rglob("*の抽象モデル.md")))
        self.expect(0, root=EXAMPLES)

    def test_untouched_templates_are_rejected(self):
        for name, original, template in ((DOCUMENT, TEXT, "抽象モデル"), (RECORD, RECORDED, "記録")):
            with self.subTest(template):
                self.write(name, TEMPLATES[template].read_text(encoding="utf-8"))
                self.expect(1, "が書かれていない")
                self.write(name, original)

    def test_overlap_without_a_scenario_is_still_listed(self):
        """BDD にしない重なりの行も、検証するかしないかから漏れない。"""
        name = "業務領域/1_予約/予約の永続化.md"
        row = "| 受付を止めているか | 確定の時点で見直す | {} |\n"
        missing = "検証するとも、しないとも書かれていないものがある: 予約の永続化.md の「受付を止めているか」"
        link = "、[{}](../予約の永続化.md#操作が重なったとき)\n"
        field = next(line for line in RECORDED.splitlines(True) if line.startswith("- **確かめる決まり**："))
        for cell in ("—", ""):
            with self.subTest(cell=cell):
                self.write(name, PERSISTENCE + row.format(cell))
                self.write(RECORD, RECORDED)
                self.expect(1, missing)
                self.write(RECORD, RECORDED.replace(field, field.rstrip("\n") + link.format("操作が重なったとき")))
                self.expect(1, missing)
                self.write(RECORD, RECORDED.replace(field, field.rstrip("\n") + link.format("受付を止めているか")))
                self.expect(0)
        self.write(name, PERSISTENCE + row.format("未決"))
        self.write(RECORD, RECORDED)
        self.expect(0)

    def test_model_needs_a_record_and_a_document(self):
        for name in ("業務領域/2_返金/形式検証/返金.als", "業務連携/形式検証/行き違い/core.qnt"):
            with self.subTest(name):
                model = self.write(name, "")
                self.expect(1, "形式モデルか資料があるのに")
                model.unlink()
        (self.root / RECORD).unlink()
        self.expect(1, "検証の記録.md が無い")
        self.write(RECORD, RECORDED)
        (self.root / DOCUMENT).unlink()
        self.expect(1, "検証があるのに")

    def test_document_with_everything_in_one_file_is_rejected(self):
        """記録を分けず、一つの資料に検証の欄を並べた形は通らない。"""
        (self.root / RECORD).unlink()
        self.write(DOCUMENT, "# 予約の抽象モデル\n\n## 検証すること\n\n### 検証1　定員を超えないか？\n\n**検証した結果**：違反は無かった（`定員.qnt`）。\n\n## 検証しないと決めたこと\n\n該当なし。すべて検証する。\n")
        self.expect(1, "検証の記録.md が無い")
        self.write(RECORD, RECORDED)
        self.expect(1, "「不変条件」の節が無い")

    def test_split_model_uses_the_record_of_its_directory(self):
        self.write(f"{PLACE}/定員の部品/core.qnt", "")
        self.expect(0)

    def test_two_documents_are_rejected(self):
        self.write(f"{PLACE}/定員の抽象モデル.md", TEXT)
        self.expect(1, "「<名前>の抽象モデル.md」が二つ以上ある")

    def test_planned_record_is_accepted_without_models(self):
        """動かす前も、抽象モデルは要る。モデルは要らない。"""
        for path in (self.root / PLACE).iterdir():
            path.unlink()
        self.write(RECORD, self.planned())
        self.expect(1, "検証があるのに")
        self.write(DOCUMENT, TEXT)
        self.expect(0)
        self.write(f"{PLACE}/定員.qnt", MODEL)
        self.expect(1, "どの検証にも挙がっていないモデルがある: 定員.qnt")

    def test_every_field_of_the_record_is_required(self):
        for line in RECORDED.splitlines():
            if not line.startswith("- **"):
                continue
            name = line[4:].split("**")[0]
            with self.subTest(name):
                self.expect_record(line + "\n", "", f"「{name}」の欄が無い")
                for blank in ("", "—", "<後で書く>", "<!-- 後で書く -->"):
                    self.expect_record(line, f"- **{name}**：{blank}", f"「{name}」が書かれていない")

    def test_a_verification_is_named_by_its_scene(self):
        heading = "## 二人が同時に予約する"
        self.expect_record(heading, "## <困ることが起こりうる場面>", "場面の名前でない")
        self.expect_record(heading, "## 検証1", "場面の名前でない")
        self.expect_record(heading, "## 検証1　二人が同時に予約する", "場面の名前でない")

    def test_every_rule_must_be_linked(self):
        for link, name in (
            ("[予約の合計は、定員以下である。](../予約の業務知識.md#いつも成り立つこと)", "予約の合計は、定員以下である。"),
            ("[BDD-BOOKING-001](../予約の永続化.md#bdd-booking-001-二人が同時に予約しても定員を超えない)", "BDD-BOOKING-001"),
            ("[確定した予約は、変わらない。](../予約の業務知識.md#いつも成り立つこと)", "確定した予約は、変わらない。"),
        ):
            with self.subTest(name):
                self.expect_record(link, name, f"「{name}」")

    def test_rules_between_domains_must_be_linked(self):
        source = "業務連携/取消の業務連携.md"
        for name, text in (("定員.qnt", MODEL), ("定員_直す前.qnt", MUTANT), ("取消の抽象モデル.md", TEXT)):
            self.write(f"業務連携/形式検証/{name}", text)
        record = "業務連携/形式検証/検証の記録.md"
        field = "- **確かめる決まり**："
        for body, name, fragment in (
            ("- **片方だけが残らない。** 残ると困る。\n", "片方だけが残らない。", "いつも成り立つこと"),
            ("**片方だけが残らない。** 残ると困る。\n", "片方だけが残らない。", "いつも成り立つこと"),
            ("次が成り立つ。\n\n### 許さない組み合わせ\n\n**片方だけは無い。**\n", "許さない組み合わせ", "許さない組み合わせ"),
        ):
            with self.subTest(body):
                self.write(source, f"# 取消\n\n## いつも成り立つこと\n\n{body}")
                self.write(record, RECORDED)
                self.expect(1, f"取消の業務連携.md の「{name}」")
                self.write(record, RECORDED.replace(field, f"{field}[{name}](../取消の業務連携.md#{fragment})、", 1))
                self.expect(0)

    def test_rules_that_cannot_be_read_are_reported(self):
        """節の名前か項目の書き方が違っても、候補が無いとはみなさない。"""
        for source in ("業務領域/1_予約/予約の業務知識.md", "業務領域/1_予約/予約の業務連携.md"):
            before = (self.root / source).read_text(encoding="utf-8") if (self.root / source).exists() else None
            for body in ("", "## 別の名前\n\n- **変わらない。**\n", "## いつも成り立つこと\n\n変わらない。\n"):
                with self.subTest(source=source, body=body):
                    self.write(source, "# 題\n\n" + body)
                    self.expect(1, "「いつも成り立つこと（節が無いか")
            self.write(source, "# 題\n\n## いつも成り立つこと\n\n該当なし。変わるものが無い。\n")
            self.expect(0)
            if before:
                self.write(source, before)

    def test_record_and_models_must_agree(self):
        self.expect_record("`定員.qnt`、", "`残り.qnt`、", "挙げるモデルが無い: 残り.qnt")
        self.expect_record("`定員.qnt`、", "", "どの検証にも挙がっていないモデルがある: 定員.qnt")
        self.expect_record("`定員.qnt`、条件を外したものは `定員_直す前.qnt`", "作った", "モデルのファイル名が無い")
        self.expect_record("：Quint。", "：Alloy。", "選んだ道具でないモデル")
        self.expect_record("：Quint。", "：手計算。", "Alloy でも Quint でもない")
        self.expect_record("（`withinCapacity`）", "", "「違反とみなすこと」に、実行例か性質の名前が無い")
        self.expect_record("`bookedTest`", "確かめた", "「正常に終わった例」に、実行例か性質の名前が無い")
        self.expect_record("`bothReadLastTest`", "`bothRead`", "モデルに無い: bothRead")

    def test_commands_must_run_what_exists(self):
        command = 'quint verify "定員.qnt" --backend=tlc --invariants withinCapacity\n'
        self.expect_record(command, "", "もう一度動かすコマンドが無い")
        self.expect_record(command, command.replace("定員", "残り"), "コマンドが使うモデルが無い: 残り.qnt")
        self.expect_record(command, command.replace("withinCapacity", "withinLimit"), "モデルに無い: withinLimit")

    def test_every_condition_needs_its_evidence(self):
        found = "| 確定する時に数え直す | `stepAsRead` | `withinCapacity` | 二人とも残り1を読み、二人とも確定した | 見つかった |"
        self.expect_record("| `stepAsRead` |", "| ― |", "外したモデルの名前が無い")
        self.expect_record("| `stepAsRead` |", "| `stepRead` |", "モデルに無い: stepRead")
        self.expect_record("| `withinCapacity` |", "| ― |", "落ちた性質の名前が無い")
        self.expect_record("二人とも残り1を読み、二人とも確定した", "―", "外すと起きたことが無い")
        for old, new in (("| 見つかった |", "|  |"), ("| 見つかった |", "| 違反なし |"), ("防ぐ：数え直しが断る", "防ぐ"), ("未確認：変える操作をモデルに入れていない", "未確認：<理由>")):
            self.expect_record(old, new, "のどれでもない")
        self.expect_record(found + "\n", "", "外すと違反が見つかった条件が無い")
        self.expect_record("| 条件 | 外したモデル |", "| 決まり | 外したモデル |", "外した条件の表が一つだけあり")

    def test_condition_left_out_of_the_record_is_reported(self):
        self.expect_changed(f"{PLACE}/定員_直す前.qnt", MUTANT, "stepTwice", "stepThrice", "定員_直す前.qnt の stepThrice が、記録に無い")
        self.expect_record("見つかった1件", "見つかった2件", "件数が、表の 3件")
        self.expect_record("**条件**：3件。見つかった1件、ほかの条件か前提が防ぐ1件、未確認1件。\n", "", "件数が、表の 3件")

    def test_unchecked_table_is_required(self):
        head, table = RECORDED.split("## 確かめていないこと\n\n")
        rule = "[確定した予約は、変わらない。](../予約の業務知識.md#いつも成り立つこと)"
        linked = head.replace("**確かめる決まり**：", f"**確かめる決まり**：{rule}、")
        self.expect_record("## 確かめていないこと\n", "", "「確かめていないこと」の節が無い")
        for column in ("確定した予約が変わらないこと", rule, "変える操作が一つも無い"):
            self.expect_record(f"| {column} |", "| ― |", "が書かれていない")
        for body, status in (("該当なし。すべての決まりを検証する。\n", 0), ("", 1), ("該当なし。\n", 1), ("該当なし。<理由>\n", 1)):
            with self.subTest(body):
                self.write(RECORD, linked + "## 確かめていないこと\n\n" + body)
                self.expect(status, "" if status == 0 else "の一行も無い")

    def test_every_section_of_the_document_is_required(self):
        sections = re.split(r"(?m)^(?=## )", TEXT)
        self.assertEqual(len(sections), 15)
        for section in sections[1:]:
            title = section.splitlines()[0][3:]
            with self.subTest(title):
                self.expect_text(section, "", f"「{title}」の節が無い")
                self.expect_text(section, f"## {title}\n\n", "書かれていない" if title == "決めてほしいこと" else "の一行も無い")
                self.expect_text(section, f"## {title}\n\n該当なし。\n\n", "書かれていない" if title == "決めてほしいこと" else "の一行も無い")
        self.expect_text(sections[1], "", "の節が無い")
        self.write(DOCUMENT, "".join([sections[0], sections[2], sections[1], *sections[3:]]))
        self.expect(1, "決めた順に並んでいない")
        self.write(DOCUMENT, TEXT + "\n" + sections[-1])
        self.expect(1, "決めた順に並んでいない")

    def test_unneeded_sections_give_a_reason(self):
        table = TEXT.split("## この決まりでも残る危険\n\n")[1].split("\n\n## ")[0]
        self.write(DOCUMENT, TEXT.replace(table, "該当なし。どの危険も、決まりが防ぐ。").replace("1. この決まりを採るか。", "該当なし。どの決まりも答えを出す。"))
        self.expect(0)

    def test_opening_says_what_was_found(self):
        opening = TEXT.split("# 予約の抽象モデル\n\n")[1].split("\n\n## ")[0]
        self.expect_text(opening, "", "結論が書かれていない")
        self.expect_text("**確定する時に数え直せば、試した範囲では、定員を超えなかった。**", "**<結論>**", "結論が書かれていない")

    def test_no_cell_is_blank(self):
        """どの節の表も、一つの欄でも空けば落ちる。"""
        seen = 0
        for line in TEXT.splitlines():
            if not line.startswith("| ") or f"{line}\n|---" in TEXT:
                continue
            row = line.strip("|").split("|")
            for index in range(len(row)):
                for blank in (" ", " ― ", " <後で書く> "):
                    with self.subTest(line=line, index=index, blank=blank):
                        self.expect_text(line, "|" + "|".join([*row[:index], blank, *row[index + 1:]]) + "|", "が書かれていない")
                seen += 1
        self.assertGreater(seen, 40)

    def test_columns_cannot_be_dropped(self):
        for old, new in (("外すと破れるもの", "備考"), ("フレーム条件", "備考"), ("だれが |", "担当 |"), ("どの時点の事実と比べるか", "備考")):
            with self.subTest(old):
                self.expect_text(old, new, "の表が一つだけあり")

    def test_symbols_are_defined_written_and_modelled(self):
        self.expect_text("I2  ∀ r ∈ 予約.  成立(r) ≤ 今\n", "", "「不変条件」に、I2 の式が無い")
        self.expect_text("A1  残り ≥ 1  ⇒  答え = 成立", "A1", "「操作の答えについての約束」に、A1 の式が無い")
        self.expect_text("| `I2` |", "| `I3` |", "I1 からの連番でない")
        self.expect_text("| `I1` | 予約の合計", "| 定員 | 予約の合計", "記号で始まっていない")
        self.expect_text("| `I1` | 二人が残り1を読み", "| `I9` | 二人が残り1を読み", "表に無い記号がある: I9")
        self.expect_text("無い（`P1`）", "無い（`P2`）", "表に無い記号がある: P2")
        self.expect_text("| `O1` ① 残り", "| 残り", "「事前条件」に、O1 の行が無い")
        self.expect_text("| `O1` | 申し込む時", "| 申込み | 申し込む時", "「見る、確かめ直す、残す」に、O1 の行が無い")
        for name in ("I2", "A1"):
            self.expect_changed(f"{PLACE}/定員.qnt", MODEL, f" {name}", "", f"{name} が、どのモデルにも無い")

    def test_invariants_come_from_a_rule_or_say_why(self):
        self.expect_text("| [いつも成り立つこと](../予約の業務知識.md#いつも成り立つこと) |", "| 業務知識 |", "元の決まりへのリンクも")
        self.expect_text("補った：次の状態を示すために要る", "補った", "元の決まりへのリンクも")

    def test_range_links_every_verification(self):
        link = "[同時の予約](検証の記録.md#二人が同時に予約する)"
        self.expect_text(link, "記録", "検証の見出しへのリンクが無い")
        self.expect_text(link, "[記録](検証の記録.md)", "検証の見出しへのリンクが無い")
        self.expect_text(link, "記録", "リンクされていない検証が、記録にある: 二人が同時に予約する")
        self.expect_text("#二人が同時に予約する", "#一人が予約する", "リンクする検証が、記録に無い: 一人が予約する")
        self.expect_text(link, link + "（検証1）", "読む文に、検証の番号がある: 検証1")
        self.expect_text("[同時の予約]", "[検証1]", "読む文に、検証の番号がある: 検証1")

    def test_document_leaves_models_to_the_record(self):
        self.expect_text("[検証の記録](検証の記録.md)", "検証の記録", "検証の記録.md へのリンクが無い")
        self.expect_text("申込者2人、定員1人 |", "申込者2人（`定員.qnt`） |", "モデルのファイル名がある: 定員.qnt")

    def test_nothing_to_check_is_not_accepted(self):
        empty = self.root / "空"
        empty.mkdir()
        self.expect(1, "形式モデルも、形式検証の資料も無い", empty)
        self.expect(2, "ディレクトリが無い", self.root / "無い")


    def test_omission_needs_who_accepted_what(self):
        reason, accepted = "変える操作が一つも無い | 無い", "省いた：槙野が2026年11月2日に引き受けた。件数が少ない。 | 席が一つ余る"
        self.assertIn(reason, RECORDED)
        self.write(RECORD, RECORDED.replace(reason, accepted))
        self.expect(0)
        self.expect_record(reason, "省いた：件数が少ない | 席が一つ余る", "省いた根拠が")
        self.expect_record(reason, accepted.replace("席が一つ余る", "無い"), "引き受けた損が書かれていない")

    def test_record_without_verifications_explains_every_rule(self):
        """検証が一つも無い記録は、どの候補にも、順序でも組み合わせでも変わらない理由か、引き受けた人があれば通る。"""
        links = RECORDED.split("- **確かめる決まり**：", 1)[1].split("\n", 1)[0]
        head, table = RECORDED.split("\n**条件**", 1)[0], RECORDED.split("## 確かめていないこと", 1)[1]
        row = f"| 重なり | {links} | REASON | 席が無い人が来場する |\n"
        for name in (DOCUMENT, f"{PLACE}/定員.qnt", f"{PLACE}/定員_直す前.qnt"):
            (self.root / name).unlink()
        self.assertIn("変える操作が一つも無い", table)
        accepted, excluded = "省いた：槙野が2026年11月2日に引き受けた。件数が少ない。", "順序でも組み合わせでも変わらない：定員を読むだけで、変える操作が一つも無い。"
        for first, second, status, message in (
            (excluded, excluded, 0, ""), (excluded, accepted, 0, ""), (accepted, accepted, 0, ""),
            (excluded, "手間が損失に見合わない", 1, "の節が無い"), (excluded, "順序は二つだけで、例で書き尽くせる", 1, "の節が無い"), (excluded, "BDD で足りる", 1, "の節が無い"), ("変える操作が一つも無い", accepted, 1, "の節が無い"),
            (excluded, "順序でも組み合わせでも変わらない", 1, "の節が無い"), (excluded, "順序でも組み合わせでも変わらない：", 1, "の節が無い"),
            (excluded, "順序でも組み合わせでも変わらない：<理由>", 1, "書かれていない"), (excluded, "省いた：件数が少ない", 1, "省いた根拠が"),
        ):
            with self.subTest(first=first, second=second):
                loss = "席が一つ余る" if first == accepted else "無い"
                rows = table.replace("変える操作が一つも無い | 無い", f"{first} | {loss}") + row.replace("REASON", second)
                self.write(RECORD, head + "\n## 確かめていないこと" + rows)
                self.expect(status, message)
        self.write(RECORD, head + "\n## 確かめていないこと" + table.replace("変える操作が一つも無い", excluded))
        self.expect(1, "検証するとも、しないとも書かれていないものがある")
        (self.root / RECORD).unlink()
        self.expect(1)


if __name__ == "__main__":
    unittest.main()
