---
name: write-query-model
description: 確定した取得仕様を受け取り、読み取り元があれば照らし合わせ、期待する取得結果の BDD と、必要な事実を読めるかを照会の資料にする。「照会で何が返るかを書いて」「決めた結果を手元のデータから導けるか確かめて」に使う。
---

# 照会を書く

[共通の記録の読み方](../../internal/knowledge/SKILL.md#記録の読み方)に従って確定した取得仕様と、あれば読み取り元を受け取る。誰のどの判断に使う結果かを資料に示す。取得結果が変わる条件と読み取り元から導ける範囲は[五つの資料の境界から照会の知識](../../internal/knowledge/SKILL.md#五つの資料の境界)をたどって照合する。

## 取得の契約と導出できる範囲を確かめる

確定した取得結果の境界を BDD にし、結果を変える業務の決まりは持ち主の資料を指す。必要な事実や読み取り元の不足は[共通の記録の読み方](../../internal/knowledge/SKILL.md#記録の読み方)に従って返す。取得仕様の照合で足りるか、新たな契約が要るかは[判断が切り替わる境界](../../internal/knowledge/SKILL.md#判断が切り替わる境界)を参照する。

## 取得結果と読み取り元の書式

[テンプレート](assets/templates/query-data-model.md)と[見本](assets/examples/query-data-model.example.md)を参照する。BDD の ID は `BDD-QDM` の種別を使う。固定節、採番、図は[共通規約](../../internal/knowledge/SKILL.md#同梱書式の共通規約)に従う。

保存後は `scripts/query_model.py` に `check <資料の絶対パス>` を渡して構造を検査する。取得仕様と導出できる範囲は本文と表を読んで照合する。
