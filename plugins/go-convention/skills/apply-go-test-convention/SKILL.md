---
name: apply-go-test-convention
description: Go のテストを、層を問わない共通の形（Go での赤と緑の観測、対象一つにテスト関数一つ、テーブル駆動、id / name / description と資料の BDD の転記、差し替えてよい境界、決定的な Builder と持ち主の書き込み経路、dockertest の実物の DB、遷移の列の不変条件を確かめるステートフル PBT）で書く・直す。「テストを書いて」「何を mock にしてよいか」「テストデータの作り方を決めて」「BDD の網羅を確かめて」と言われたとき、また層の skill が土台にするときに使う。
---

# apply-go-test-convention

初めに[勧める形の使い方](../../internal/using-recommendations/SKILL.md)を読む。

**テストが本番の組み立てを通ること**、**失敗したテストを同じ値で再現できること**、**資料の一つの BDD を一つのテストだけが名乗ること**。完全な例は [例](references/examples.md) にあり、形に迷ったら読む。

対象の振る舞いと観測する境界を特定し、[テストの共通規約](../../internal/test-conventions/SKILL.md) でケースの識別、前提の作り方、差し替える境界を決める。確かめる結果に応じて、テーブル駆動のケースや遷移の列を検証するテストを実装する。

## 照合コマンド

[機械検査の判定と入力](../../internal/test-conventions/SKILL.md#機械検査) に従い、配布されたこの入口のディレクトリを基準にスクリプトの実ファイルを指定する。

```bash
python3 scripts/check-cases.py <テストのあるディレクトリ>
python3 scripts/check-bdd-coverage.py [--stopped <止めた BDD の一覧>] <repository root> <資料.md>...
```

## 止まるとき

対象が公開 API から観測できないとき、内部の部品を差し替えないと書けないとき（ポートの切り方か組み立ての関数の不足）、前提を持ち主の書き込み経路で作れず例外にも当たらないとき、対象の repository にある道具でも、足してよい依存でも、結果を観測できないときは、書かずに不足を返す。ケースの名前や並びの揺れでは止まらず、資料の順と語に最も近い形を採る。
