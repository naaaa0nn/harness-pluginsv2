#!/usr/bin/env python3
"""形式検証の資料が、決まりを漏れなく扱い、モデルと対応しているかの検査を確かめる。"""

import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

SKILL = Path(__file__).resolve().parents[5] / "plugins/business-core/skills/formulate-formal-verification"
CHECK = SKILL / "scripts/formal_verification.py"
EXAMPLES = SKILL.parents[1] / "internal/worked-examples/examples"
TEMPLATES = SKILL.parents[1] / "internal/formal-model/assets/templates"
PLACE = "業務領域/1_予約/形式検証"
DOCUMENT, RECORD = f"{PLACE}/予約の形式検証.md", f"{PLACE}/検証の記録.md"
KNOWLEDGE = """# 予約の業務知識

### 状態不変条件1　予約の合計は、定員以下である

### 遷移制約
"""
PERSISTENCE = """# 予約の永続化

### [BDD-BOOKING-001] 二人が同時に予約しても、定員を超えない

### 操作が重なったとき

| 判定に使った事実 | 確定するまでに変わったとき | BDD |
|---|---|---|
| 予約の合計 | 数え直して拒む | BDD-BOOKING-001 |
"""
TEXT = """# 予約の形式検証

予約の決まりに、定員を超える順序が無いかを、コンピューターで全部試した。実機では試していない。

**確定する時に数え直せば、試した範囲では、定員を超えなかった。**

## 決めてほしいこと

1. この決まりを採るか。

## 決まりと、その理由

### 確定する時に、残りを数え直す

**変えると**：二人が残り1を読み、二人とも確定する。

**確かめた範囲**：申込者2人、定員1人。（[記録](検証の記録.md#検証1二人が同時に予約する)）

## この決まりでも残る危険

| だれに何が起きるか | もう決まっている扱い | 何で気づくか |
|---|---|---|
| 予約した人が座れない。席が壊れると起きる | 返金する | 当日の朝の点検 |

## 始める前に確かめること

| 前提にしたこと | 何を見れば確かめられるか | だれが、いつ確かめるか | 成り立たないと起きること |
|---|---|---|---|
| 席の数が定員と同じである | 席を数える | 係が、初日の朝に | 座れない |

## この資料で調べていないこと

- **待つ時間。** 負荷をかけて測る。

確かめ直す時は、[検証の記録](検証の記録.md)を使う。
"""
RECORDED = """# 予約の検証の記録

**条件**：3件。見つかった1件、ほかの条件か前提が防ぐ1件、未確認1件。

## 検証1　二人が同時に予約する

- **確かめる決まり**：[状態不変条件1](../予約の業務知識.md#状態不変条件1予約の合計は定員以下である)、[BDD-BOOKING-001](../予約の永続化.md#bdd-booking-001-二人が同時に予約しても定員を超えない)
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
| 確定した予約が変わらないこと | [遷移制約](../予約の業務知識.md#遷移制約) | 変える操作が一つも無い | 無い |
"""
PENDING = "- **モデル**：まだ検証していない。\n"
MODEL = "run bookedTest = init\nrun bothReadLastTest = init\nval withinCapacity = true\n"
MUTANT = MODEL + "  action stepAsRead = step\n  action stepTwice = step\n  action stepBy(r: bool): bool = step\n"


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

    def test_bundled_examples_are_accepted(self):
        self.assertTrue(list(EXAMPLES.rglob("*の形式検証.md")))
        self.expect(0, root=EXAMPLES)

    def test_untouched_templates_are_rejected(self):
        for name, original, template in ((DOCUMENT, TEXT, "formal-verification.md"), (RECORD, RECORDED, "verification-record.md")):
            with self.subTest(template):
                self.write(name, (TEMPLATES / template).read_text(encoding="utf-8"))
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
        self.expect(1, "動かした検証があるのに")

    def test_document_with_everything_in_one_file_is_rejected(self):
        """記録を分けず、一つの資料に検証の欄を並べた形は通らない。"""
        (self.root / RECORD).unlink()
        self.write(DOCUMENT, "# 予約の形式検証\n\n## 検証すること\n\n### 検証1　定員を超えないか？\n\n**検証した結果**：違反は無かった（`定員.qnt`）。\n\n## 検証しないと決めたこと\n\n該当なし。すべて検証する。\n")
        self.expect(1, "検証の記録.md が無い")
        self.write(RECORD, RECORDED)
        self.expect(1, "「決まりと、その理由」の節が無い")

    def test_split_model_uses_the_record_of_its_directory(self):
        self.write(f"{PLACE}/定員の部品/core.qnt", "")
        self.expect(0)

    def test_two_documents_are_rejected(self):
        self.write(f"{PLACE}/定員の形式検証.md", TEXT)
        self.expect(1, "形式検証の資料が二つ以上ある")

    def test_planned_record_is_accepted_without_models_and_document(self):
        for path in (self.root / PLACE).iterdir():
            path.unlink()
        self.write(RECORD, self.planned())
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

    def test_verifications_are_numbered(self):
        heading = "## 検証1　二人が同時に予約する"
        self.expect_record(heading, "## 検証1", "「検証N　<場面>」でない")
        self.expect_record(heading, heading.replace("検証1", "検証2"), "連番でない")
        self.expect_record(heading, "## 二人が同時に予約する", "の節が無い")

    def test_every_rule_must_be_linked(self):
        for link, name in (
            ("[状態不変条件1](../予約の業務知識.md#状態不変条件1予約の合計は定員以下である)", "状態不変条件1"),
            ("[BDD-BOOKING-001](../予約の永続化.md#bdd-booking-001-二人が同時に予約しても定員を超えない)", "BDD-BOOKING-001"),
            ("[遷移制約](../予約の業務知識.md#遷移制約)", "遷移制約"),
        ):
            with self.subTest(name):
                self.expect_record(link, name, f"「{name}")

    def test_rules_between_domains_must_be_linked(self):
        self.write("業務連携/取消の業務連携.md", "# 取消\n\n## 業務領域間で満たす不変条件\n\n### 許さない組み合わせ\n")
        for name, text in (("定員.qnt", MODEL), ("定員_直す前.qnt", MUTANT), ("取消の形式検証.md", TEXT), ("検証の記録.md", RECORDED)):
            self.write(f"業務連携/形式検証/{name}", text)
        self.expect(1, "取消の業務連携.md の「許さない組み合わせ」")
        self.write("業務連携/形式検証/検証の記録.md", RECORDED.replace("[遷移制約](../予約の業務知識.md#遷移制約)", "[許さない組み合わせ](../取消の業務連携.md#許さない組み合わせ)"))
        self.expect(0)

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
        rule = "[遷移制約](../予約の業務知識.md#遷移制約)"
        linked = head.replace("**確かめる決まり**：", f"**確かめる決まり**：{rule}、")
        self.expect_record("## 確かめていないこと\n", "", "「確かめていないこと」の節が無い")
        for column in ("確定した予約が変わらないこと", rule, "変える操作が一つも無い"):
            self.expect_record(f"| {column} |", "| ― |", "が書かれていない")
        for body, status in (("該当なし。すべての決まりを検証する。\n", 0), ("", 1), ("該当なし。\n", 1), ("該当なし。<理由>\n", 1)):
            with self.subTest(body):
                self.write(RECORD, linked + "## 確かめていないこと\n\n" + body)
                self.expect(status, "" if status == 0 else "の一行も無い")

    def test_every_section_of_the_document_is_required(self):
        for line in TEXT.splitlines():
            if line.startswith("## "):
                with self.subTest(line):
                    self.expect_text(line + "\n", "", f"「{line[3:]}」の節が無い")
        self.expect_text("1. この決まりを採るか。\n", "", "「決めてほしいこと」が書かれていない")
        self.expect_text("- **待つ時間。** 負荷をかけて測る。\n", "", "「この資料で調べていないこと」が書かれていない")

    def test_every_decided_rule_shows_what_breaks_and_the_range(self):
        for name in ("変えると", "確かめた範囲"):
            line = next(line for line in TEXT.splitlines() if line.startswith(f"**{name}**"))
            with self.subTest(name):
                self.expect_text(line, "", f"「{name}」の欄が無い")
                self.expect_text(line, f"**{name}**：", f"「{name}」が書かれていない")
        link = "（[記録](検証の記録.md#検証1二人が同時に予約する)）"
        self.expect_text(link, "", "検証の見出しへのリンクが無い")
        self.expect_text(link, "（[記録](検証の記録.md)）", "検証の見出しへのリンクが無い")
        self.expect_text(link, "", "リンクされていない検証が、記録にある: 検証1")
        self.expect_text("検証1二人が同時に予約する", "検証1一人が予約する", "資料がリンクする検証が、記録に無い: 検証1一人が予約する")
        self.expect_text(link, link + "（検証1）", "読む文に、検証の番号がある: 検証1")
        self.expect_text("[記録]", "[検証1]", "読む文に、検証の番号がある: 検証1")

    def test_risks_and_checks_have_no_blank(self):
        for cell in ("予約した人が座れない。席が壊れると起きる", "返金する", "当日の朝の点検", "席を数える", "係が、初日の朝に", "座れない |\n\n## この"):
            with self.subTest(cell):
                for blank in ("", "―", "決まっていない"):
                    self.expect_text(f"| {cell}", f"| {blank}" + (" |\n\n## この" if "##" in cell else ""), "が書かれていない")
        table = TEXT.split("## この決まりでも残る危険\n\n")[1].split("\n\n## ")[0]
        self.expect_text(table, "", "表も「該当なし。<理由>」の一行も無い")
        self.write(DOCUMENT, TEXT.replace(table, "該当なし。どの危険も、決まりが防ぐ。"))
        self.expect(0)

    def test_document_leaves_models_to_the_record(self):
        self.expect_text("[検証の記録](検証の記録.md)", "検証の記録", "検証の記録.md へのリンクが無い")
        self.expect_text("申込者2人、定員1人。", "申込者2人（`定員.qnt`）。", "モデルのファイル名がある: 定員.qnt")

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
