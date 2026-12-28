---
name: apply-crosscutting-contracts
description: Go の横断的関心事（トランザクション、再送、DB 接続、時計と ID、エラー分類の参照）の定義と振る舞いを一か所で定め、それに沿って置く・使う。「横断的関心事の package を作って」「tx の張り方を知りたい」「Translate の契約は」と言われたとき、また層の skill がこれらを使うときに使う。
---

# apply-crosscutting-contracts

初めに[勧める形の使い方](../../internal/using-recommendations/SKILL.md)を読む。

[横断契約](../../internal/runtime-contracts/SKILL.md) を対象コードの定義と利用箇所に適用する。複数の層が共有する型は、同じ契約を参照できるように横断の package で実装する。pgx のエラーを写すときは、対象の制約と確定した公開結果を確認する。

実装後は、確定と取り消し、再試行で維持する値、再送で業務変更が重複しないこと、分類表に無い失敗の扱いを、変更が影響する境界で確かめる。再送の同一性、公開結果が未決なら、影響する箇所を保留して不足と理由を返す。
