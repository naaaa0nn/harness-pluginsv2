# react-convention

**画面は、いまの状態を映したものである。** 同じ状態からは、操作の履歴にかかわらず同じ画面を描画する。ブラウザ専用アプリとサーバーを持つアプリを対象に、React の実装、静的検査、テストの方法を推奨する。

**推奨する方法を採るか、変えるか、採らないかは、導入先の開発者が決める。** 手段を替えても、利用者が操作の対象と結果を見分けられ、同じ操作の結果は一度だけ確定し、権限はサーバーで判定する。

## 使い方

画面や操作の実装・修正には [`develop-react-frontend`](skills/develop-react-frontend/SKILL.md) を使う。一覧に不正なレコードが混じっても残りを使えるようにする修正や、二重送信の防止、`useEffect` の要否の判断、React の lint の整備も対象にする。

依頼者は対象の画面や操作、既存の実行環境とコード、API 仕様、表示と操作の要件を示す。状態ごとのワイヤーフレームと、番号のある一日があれば添える。実装者は React の実装と、確認した挙動、未確認の項目、未決事項を返す。

## 実装方針

| 選ぶ方針 | 防ぐ問題 |
|---|---|
| [同じ事実は、一か所だけが持つ](skills/develop-react-frontend/SKILL.md#1-同じ事実は一か所だけが持つ) | 元の値が変わり、複製が stale になる |
| [変更は人の操作から始まり、描画は何も変えない](skills/develop-react-frontend/SKILL.md#2-変更は人の操作から始まり描画は何も変えない) | 画面を開き直すだけで注文が送信される |
| [矛盾する状態を表現できなくする](skills/develop-react-frontend/SKILL.md#3-矛盾する状態を表現できなくする) | リセット漏れで成功とエラーが同時に出る |
| [外部入力は受け取る側が検証し、認可はサーバーで行う](skills/develop-react-frontend/SKILL.md#4-外部入力の検証とサーバーでの認可) | 型が合っていても不正値が届く。画面を経由せず要求を送信できる |
| [結果が確定するまで成否を断定しない](skills/develop-react-frontend/SKILL.md#5-送信中拒否成否不明の表示) | 利用者が誤った結果を前提に動く |
| [同じ理由で変わるコードをまとめ、機能の内部を公開しない](skills/develop-react-frontend/SKILL.md#6-機能単位の配置と公開範囲) | 機能の内部を変えると別の機能が壊れる |
| [利用者が目的を果たせることを画面で確かめる](skills/develop-react-frontend/SKILL.md#7-利用者の操作と表示を検証する) | 部品が正しくても、利用者が注文できないことがある |

結果の表示は確定を待つ。ロールバックしても利用者が困らない操作では、楽観的更新を使ってよい。

Vite+、oxlint、oxfmt、React Compiler を推奨する。違反を早く止められるなら、実験段階のツールも採る。[推奨ツール](skills/develop-react-frontend/SKILL.md#推奨ツール)

## ほかの plugin と組み合わせる

- `user-experience` から状態ごとのワイヤーフレーム（届くもの）と、番号のある一日（終わりまでの一日）を受け取り、各状態の表示と操作を合意した画面に合わせ、番号の付いた場面を E2E で確かめる。利用できなければ、実装者は依頼と現在の画面に合わせる。
- `development-core` から API スキーマと実装対象のシナリオを受け取り、実装とテストを返す。サーバーと画面は同じ API スキーマに基づく。利用できなければ、実装者は既存 API の応答と合意済みの画面仕様に従う。
- `security-convention` に、React の実装と検査で覆う範囲を渡す。ブラウザと他層をまたいで検査する対象と、画面の検査を補う証拠を受け取り、各層の結果を合わせて評価する。利用できなければ、実装者が React 側の実装と検査範囲を、検査を組み込む担当者に直接伝える。

## 導入

[リポジトリの導入と更新](https://github.com/naaaa0nn/harness-pluginsv2#導入と更新)に従い、`react-convention` を指定する。配布元の `harness-pluginsv2` のチェックアウト内で次を実行すると、その作業ツリーから Claude Code と Codex に導入できる。

```bash
repo=$(git rev-parse --show-toplevel)
bash "$repo/install-plugins.sh" --local --plugin react-convention
```

片方の runtime だけを対象にするには、`--runtime claude` または `--runtime codex` を追加する。
