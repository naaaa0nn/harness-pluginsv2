> 共通の規約は /Users/naoya-nakamori/Documents/Github/harness-pluginsv2/AGENTS.md にある。ここには、この repository だけの規則を置く。

# formal-verification

公開・インストール対象は package `formal-verification@formal-verification`（`./plugins/formal-verification`）一件で、公開入口は四つ、内部 skill は一つ置く。

- `choose-formal-method` は、業務の決まり、永続化、両者の対応について、問題と守る性質から形式検証の要否と問いごとの手法を決める。複数の検査の順序は問いの依存関係で決める。
- `verify-with-alloy` と `verify-with-quint` は、それぞれの道具でモデルを書いて検証する。手法を見直すときは `choose-formal-method` へ返す。Quint の一歩を実装の確定単位に合わせる判断は `verify-with-quint` が持つ。
- `speed-up-formal-verification` は、遅い検証を、範囲、検査の集合、期待、決まりの式を変えずに速くする。同値の確かめ方と、前と後の測り方はこの入口だけが持つ。
- 二つの検証の入口が共有する、性質の根拠、業務と永続化の対応、空振りと活性の判断、反例の分類と報告は、内部 skill `interpret-model-results` が持つ。
- どの入口も、利用者に尋ねない。答えで結論が変わる点に当たったら、論点、具体例、選択肢、推奨と理由を一組にした未決を返して止まる。対話でも非対話でも同じ形で終わるためである。ほかの plugin の名前と、その skill の名前は書かない。

Alloy の書き方、反例の読み方、ドメインモデリングとのつなぎ方は、書籍『形式手法によるドメインモデリングの入門と応用』に根拠を置く。Quint の文法、検査器、コマンドは、公式の文書と実物の `--help` で確かめたことだけを書き、版を添える。案件固有の名前、パス、決まりを、規約や判断例の正解にしない。
