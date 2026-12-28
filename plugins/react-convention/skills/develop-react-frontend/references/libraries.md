# React で使うライブラリの選び方

同じ誤りを防ぐ仕組みが導入済みなら使う。入力、状態、操作に必要な依存だけを加える。

## 防ぐ誤りで道具を選ぶ

古い検索の応答が遅れて届くと、新しい検索結果を上書きしうる。既存の取得処理で重複や応答の競合を防いだり、再取得したりできない場合は TanStack Query などを使う。結果を変える条件をすべてキーに入れ、確定後は対象を再取得する。単発でキャッシュが不要なら `fetch` で足りる。更新の再試行は [冪等キーと成否確認の条件](structure-and-lint.md#更新の受付と冪等キー)で決める。

外部入力は `unknown` で受け、使う前に形と値を確かめ、検証後の型だけを使う。たとえば金額が文字列で届いても型宣言は検出しない。単純な値には型ガード、複数項目には Zod などが使える。公開設定とサーバー設定は別々に検証する。API 定義が画面の要件に合うかは配布前に確かめる。実際の応答は利用時にも検証する。

フォームに表示した値と送信する値を一致させる。基本的な入力と送信には HTML と `FormData` を使い、動的な項目や項目間の検証が増えたら React Hook Form などを使う。Compiler と併用する場合は `watch()` への依存を避け、`useWatch` で表示を購読して配布ビルドで連動を確認する。消した項目が送信値に残らないことは送信テストで別に確かめる。

| 領域 | 勧めるもの | 防ぐ間違いの例 | 入れる条件 | 既存の機能で足りる場合 |
|---|---|---|---|---|
| 外部 HTML | [DOMPurify](https://github.com/cure53/DOMPurify) を通す専用部品 | 外部 HTML がページの一部として解釈される。 | HTML 表示が仕様上必要なときだけ、表示直前にサニタイズする専用部品へ限定する。SSR で使う場合は、DOM 実装を含め公開元が案内する条件に従う。 | テキスト表示なら JSX の文字列で足りる。リンクは `URL` で解析し、許可した scheme と、遷移先に制約があれば origin を照合する。 |
| 日付と時刻 | [Temporal](https://developer.mozilla.org/en-US/docs/Web/JavaScript/Reference/Global_Objects/Temporal) | タイムゾーンをまたぐと、同じ瞬間でも暦日が前日にずれることがある。 | 時差をまたぐ暦計算で使う。暦日と瞬間を区別し、対象のブラウザに未対応のものがあれば [@js-temporal/polyfill](https://github.com/js-temporal/temporal-polyfill/releases) を使う。 | 表示だけなら `Intl.DateTimeFormat` で足りる。 |
| 金額 | 通貨と最小単位の整数、`Intl.NumberFormat` | 表示用の小数を加算して丸め誤差を持ち込む。 | 通貨と最小単位を一組にする。配賦や業務上の丸めはサーバーで確定する。 | 算術をせず表示するなら、サーバーの値を `Intl.NumberFormat` で整形する。 |
| 依存の脆弱性 | package manager の監査機能 | 依存を更新して既知の脆弱性が混入する。 | 依存の変更時と、毎日か毎週の定期実行で調べる。 | 既存の [GitHub Dependency Review](https://docs.github.com/en/code-security/concepts/supply-chain-security/dependency-review) と [Dependabot alerts](https://docs.github.com/en/code-security/concepts/supply-chain-security/dependabot-alerts) が両方を担えば、検査を重ねない。 |

## 標準の機能から始める領域

| 領域 | 標準の機能と見直す条件 |
|---|---|
| union の網羅性 | `switch` と `never`、または Oxlint の網羅性検査を使う。複数の型で同じ変換パターンを持ち、繰り返し誤る場合に共有方法を見直す。 |
| 状態機械 | 判別可能な union と `useReducer` を使う。並行状態やキャンセル、期限付きの遷移が組み合わさって表現を維持しづらくなったら専用ライブラリを検討する。 |
| アプリ全体の状態 | props と最小範囲の Context を使う。離れた画面で同じクライアント状態を頻繁に更新し、購読の粒度を制御する必要が生じたら見直す。 |
| URL の状態 | ルーターと `URLSearchParams` を使う。多数の画面で複雑な値の変換と履歴の扱いを共有する必要が生じたら検討する。 |
| エラー境界 | フレームワークの境界か React の Error Boundary を使う。複数の境界で共通の復帰や再試行が必要になったら共有実装を検討する。 |
