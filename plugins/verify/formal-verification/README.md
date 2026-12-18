# formal-verification

**業務や保存の決まりを小さなモデルで表し、状態や実行順序の組み合わせから反例を探す。**

## 適用する問い

破れたときの影響が大きく、レビューや個別のテストで組み合わせを追い切れない性質には、形式検証を使う。

- 「この保存設計で形式検証すべき性質と、使う道具を選んで」なら `choose-formal-method`。
- 「拠点間の委任をたどったとき、許されない権限が生まれないか Alloy で確かめて」なら `verify-with-alloy`。
- 「長い再試行で、送る側と受ける側の処理済み件数がずれないか Quint で確かめて」なら `verify-with-quint`。
- 「今の検査は遅いので、探索範囲と期待結果を保ったまま速くして」なら `speed-up-formal-verification`。

## 何ができるか

| 入口 | 受け取るもの | 返すもの |
|---|---|---|
| [`choose-formal-method`](skills/choose-formal-method/SKILL.md) | 守りたい性質、判断の根拠、業務・保存・対応づけの資料 | 問いごとの形式検証の要否、手法の選択と理由、決められない論点 |
| [`speed-up-formal-verification`](skills/speed-up-formal-verification/SKILL.md) | 既存モデル、実行する検査コマンド、現在の所要時間 | 高速化したモデルや実行方法、同じ答えになる根拠、同条件での計測 |
| [`verify-with-alloy`](skills/verify-with-alloy/SKILL.md) | 守る性質、根拠資料、前提、モデルの置き場 | 根拠を注記した Alloy モデル（`.als`）、検査ごとの例・反例、探索範囲と結果 |
| [`verify-with-quint`](skills/verify-with-quint/SKILL.md) | 守る性質、根拠資料、前提、モデルの置き場 | 根拠を注記した Quint モデル（`.qnt`）、検査ごとの結果と、得られた反例の実行の流れ |

手法は [反例を生む条件で道具を選ぶ](skills/choose-formal-method/SKILL.md#反例を生む条件で道具を選ぶ) に従って選ぶ。

## 判断を返す先

反例は、破れた性質と探索範囲を添えて、その判断の持ち主に返す。実装や運用で守る結果には、モデルの前提や省いた条件も引き継ぐ。

## 導入

[リポジトリの導入と更新](https://github.com/naaaa0nn/harness-pluginsv2#導入と更新)で、plugin 名に `formal-verification` を指定する。以下は現在の checkout から導入する。

```bash
repo=$(git rev-parse --show-toplevel)
bash "$repo/install-plugins.sh" --local --plugin formal-verification
```

片方の runtime だけを対象にするには、`--runtime claude` または `--runtime codex` を追加する。
