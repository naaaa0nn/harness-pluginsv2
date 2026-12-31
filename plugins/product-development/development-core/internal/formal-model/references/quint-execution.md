# Quint の検査を実行する

## 検査を実行する

Quint は npm の `@informalsystems/quint` で入れる。対象の Quint の version は 0.35.0 である。`typecheck`、`test`、`run`（既定は Rust の評価器）、`verify`（Apalache または TLC）を使う。`verify` は JDK を要し、`JAVA_HOME` の JDK を使う。Apalache は初回に自動で取得される。引数と既定値は Quint の version で変わるので、`quint <command> --help` で確かめる。`quint run` と `quint verify` は、違反を見つけると 0 以外で終わる。

`--temporal` は、扱う時相式に対応する検査器で実行する。Apalache が扱える時相式には制限がある。有限の状態を扱う時相検査は TLC を使い、指定した性質が実際に検査されたことを出力で確認する。

0.35.0 の `typecheck` は、`any` の枝で代入先の変数の集合が違うと失敗する。どの枝でも代入されない変数は、`typecheck` だけでは検出できず、シミュレーションの状態から欠落する。[全変数の代入漏れを検出する方法](quint.md#環境の非決定を操作として書く)で確かめる。

`typecheck` と `run` が通っても、`verify` で止まる書き方がある。どちらも決まりへの違反ではないので、反例に数えない。

- **`init` と `step` で同じ action を使わない。** TLA+ に変換できず、`QNT409` で止まる。`init` で使う方を、別の名前で書く。
- **操作の条件の `or` で、短絡評価に頼らない。** TLC は、左側が真でも右側を評価する。`or { not(m.keys().contains(k)), m.get(k) == 0 }` は、`k` が無いときに `m.get(k)` で止まる。`m.keys().contains(k) implies m.get(k) == 0` か `if` で書く。

分割したモデルでは[実際に走った検査の確認](model-split.md#quint-の状態機械と検査を分ける)に従う。実装へ渡す場合は、[トレースを書き出す手順](model-based-testing.md#quint-で操作を重ねた列を生成する)を使う。
