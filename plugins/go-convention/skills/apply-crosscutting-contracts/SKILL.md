---
name: apply-crosscutting-contracts
description: トランザクション、再送、DB 接続、時計と ID、エラー分類の参照を Go で定義し、その契約に沿って実装と呼び出しをそろえる。「横断的関心事の package を作って」「tx の張り方を知りたい」「Translate の契約は」と言われたとき、また層の skill がこれらを使うときに使う。
---

# apply-crosscutting-contracts

初めに[勧める形の使い方](../../internal/using-recommendations/SKILL.md)を読む。

[横断契約](../../internal/runtime-contracts/SKILL.md) を対象コードの定義と利用箇所に適用する。複数の層が共有する型は、同じ契約を参照できるように横断の package で実装する。pgx のエラーを翻訳するときは、対象の制約と確定した公開結果を確認する。

変更が影響する境界で、コミットとロールバック、再試行で維持する値、再送時に業務変更が一度だけ成立すること、分類表に無いエラーの扱いを確かめる。

同じリクエストとみなす条件や公開結果が未決なら、影響する箇所を保留し、不足と理由を返す。
