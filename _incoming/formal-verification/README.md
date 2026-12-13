# formal-verification

設計の問いを Alloy 6 と Quint に振り分け、モデルを書いて反例を探し、結果を設計と業務の決まりへ戻す、Claude Code と Codex の両方で使える plugin です。公開するのは `formal-verification@formal-verification` の一つの package で、入口は四つあります。

| 入口 | 扱う問い |
|---|---|
| `choose-formal-method` | 問題と守る性質から、形式検証の要否と問いごとの手法を選ぶ |
| `verify-with-alloy` | データの関係や状態の移り変わりで表せる性質を確かめる |
| `verify-with-quint` | 並行実行、配送の揺れ、数値の進み方、長い実行が結果を左右する性質を確かめる |
| `speed-up-formal-verification` | 遅い検証を、範囲、検査の集合、期待、決まりの式を変えずに速くする |

業務の決まり、永続化、両者の対応はそれぞれ独立に検査できます。対応の検査では、復元した状態と操作の結果が業務の決まりに合い、必要な操作に届くかを確かめます。手法は反例を生む条件で選び、検査の順序は問いの依存関係に合わせます。

Alloy の書き方、反例の読み方、ドメインモデリングとのつなぎ方は、書籍『形式手法によるドメインモデリングの入門と応用』から取っています。Quint の文法とコマンドは、公式の文書と Quint 0.35.0 の実物で確かめています。確かめる性質は受け取った資料の決まりから導きます。どの入口も利用者に尋ねず、資料から決まらず答えで結論が変わる点は、論点、具体例、選択肢、推奨と理由を一組にした未決として返して止まります。反例は、モデルの誤り、設計の欠陥、根拠を示せる資料の記載漏れ、判断を要する未決に分けて返します。

## 配布構造

Codex の marketplace は `.agents/plugins/marketplace.json`、Claude Code の marketplace は `.claude-plugin/marketplace.json`、配布する package は `plugins/formal-verification` です。二つの検証の入口が共有する、モデルの結果の読み方は、内部 skill の `internal/interpret-model-results` にあります。

## 検証

`bash scripts/validate.sh` は、兄弟 checkout の `../harness-tools` による package の構造検査と CI workflow の検査を実行します。harness-tools の checkout が無ければ止まります。
