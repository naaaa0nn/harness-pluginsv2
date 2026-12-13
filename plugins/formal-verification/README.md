# formal-verification

**業務や保存の決まりを小さなモデルで表し、見落としやすい状態や実行順序の組み合わせから、決まりが破れる例を探す plugin です。**

## どういう時に使うか

レビューや個別のテストで追い切れない組み合わせがあり、破れたときの影響が大きい性質を確かめたいときに使います。このように、決まりをモデルで表して例や反例を調べる方法が形式検証です。

- 「この保存設計で形式検証すべき性質と、使う道具を選んで」なら `choose-formal-method`。
- 「復元した状態で、許されない遷移が起きないか Alloy で確かめて」なら `verify-with-alloy`。
- 「同じ依頼の再送と別の変更が重なっても二重処理しないか Quint で確かめて」なら `verify-with-quint`。
- 「今の検査は遅いので、探索範囲と期待結果を保ったまま速くして」なら `speed-up-formal-verification`。

似た依頼では、欲しい成果に応じて入口を選びます。

- 「実装の API や運用の記録を見て、変更が十分に検証されたか判定して」なら `verification-strategy`。

## 何ができるか

| 入口 | 受け取るもの | 返すもの |
|---|---|---|
| [`choose-formal-method`](skills/choose-formal-method/SKILL.md) | 守りたい性質、判断の根拠、業務・保存・対応づけの資料 | 問いごとの形式検証の要否、手法の選択と理由、決められない論点 |
| [`speed-up-formal-verification`](skills/speed-up-formal-verification/SKILL.md) | 既存モデル、実行する検査コマンド、現在の所要時間 | 高速化したモデルや実行方法、同じ答えになる根拠、同条件での計測 |
| [`verify-with-alloy`](skills/verify-with-alloy/SKILL.md) | 守る性質、根拠資料、前提、モデルの置き場 | 根拠を注記した Alloy モデル（`.als`）、検査ごとの例・反例、探索範囲と結果 |
| [`verify-with-quint`](skills/verify-with-quint/SKILL.md) | 守る性質、根拠資料、前提、モデルの置き場 | 根拠を注記した Quint モデル（`.qnt`）、検査ごとの結果と、得られた反例の実行の流れ |

データの関係や状態の移り変わりを追う問いでは Alloy が候補です。並行する変更や配送順、回数の推移が結果を変える問いでは Quint が候補です。

## 何をしないか

モデルで見つけた反例が業務の決まりを変える場合は、決まりの持ち主へ戻します。合意済みの業務資料への反映は `bdd-discovery-and-formulation` が扱います。

実装や運用で得た証拠の評価は `verification-strategy` が扱います。モデルの結果には、確認した前提と探索範囲が付きます。

## ほかの plugin との関係

`bdd-discovery-and-formulation` の業務知識や保存の保証は、モデルで守る性質の根拠になります。必要な根拠が揃っていれば、道具の選択が済んだ状態から検証を直接頼めます。

反例は、破れた決まりと結果が変わる具体例を添えて根拠資料の持ち主に渡せます。モデルの検査結果は、実装で守る箇所とテストの担当を決める `verification-strategy` の資料にも使えます。

各 plugin は個別に使えます。案件で揃えた資料も入力にでき、どの成果を次の仕事へ渡すかは案件側で決めます。

## 導入

[リポジトリの導入と更新](https://github.com/naaaa0nn/harness-pluginsv2#導入と更新)に従い、この plugin の名前を指定します。次の例は、リポジトリ内で実行すると、現在の checkout から Claude Code と Codex に導入します。

```bash
repo=$(git rev-parse --show-toplevel)
bash "$repo/install-plugins.sh" --local --plugin formal-verification
```

片方の runtime だけを対象にするには、`--runtime claude` または `--runtime codex` を追加します。
