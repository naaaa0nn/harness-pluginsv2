# react-convention

**React の画面と操作を実装・修正し、配布された画面で利用者が操作の対象と結果を確かめられるようにする。** ブラウザ専用アプリとサーバーを持つアプリを対象に、外部入力、読み取りと更新の状態、テストを扱う。

## どういう時に使うか

「一覧の一件を読み取れなくても、ほかの項目を使えるようにして」「このフォームで二重に送信されるのを直して」「どの項目の更新に失敗したか分かるようにして」と頼むときに使う。

## 何ができるか

| 入口 | 受け取るもの | 返すもの |
|---|---|---|
| [`develop-react-frontend`](skills/develop-react-frontend/SKILL.md) | 直す画面や操作、既存の実行環境とコード、API 仕様、表示・操作に関わる要件。あれば、画面のワイヤーフレームと動線 | React の実装、観測した結果、未確認の結果と未決事項 |

## この plugin の立ち位置

**この plugin が示す React の書き方は、すべて推奨である。採るか、変えるか、採らないかは、導入先の repository が決める。** 長く残るのは次の七つの本質で、書き方や道具は取り替えられる。本質をよりよく満たす方法があれば、乗り換えてよい。

どのやり方でも、利用者が操作の対象と結果を見分けられるようにする。同じ操作の確定は一度に限り、権限はサーバーで判定する。

### 同じ事実は一か所で持つ

商品を再取得して価格が変わっても、props から最初に写した価格を state に持ち続けると、画面には古い価格が残る。合計を別の state に持つと、数量を変えたときに合計も更新しなければ、表示した数量と合計が食い違う。

- [取得元を一つ決め、表示用の値をレンダーで求める](skills/develop-react-frontend/references/side-effects-and-compiler.md#状態の持ち主)。[React Compiler](skills/develop-react-frontend/references/side-effects-and-compiler.md#react-compiler-の導入)にメモ化を任せる。無駄な再計算や再描画を減らしながら、手書きの依存漏れで古い値が残るのを防ぐ。
- 替えてよいのは、取得元が変われば表示も追従し、最適化を変えても古い結果を使い続けないとき。描画の遅さが問題になっておらず、手書きのメモ化も使っていなければ、Compiler は省ける。

### 描画は何度でも起きるので、変更は操作から始め、一度だけ確定する

React は同じコンポーネントを繰り返し描画し、ルートの StrictMode は開発時に Effect のセットアップとクリーンアップを追加で行う。Effect が購入フラグを見て注文を送ると、フラグが立ったまま画面を開き直したときに、購入ボタンを押していなくても同じ注文を送ってしまう。 [StrictMode](https://react.dev/reference/react/StrictMode) [イベントと Effect](https://react.dev/learn/separating-events-from-effects)

- [クリックイベントから送信し、冪等キーで同じ注文を一度だけ確定する](skills/develop-react-frontend/references/structure-and-lint.md#更新の受付と冪等キー)。[Effect は外部との同期に限る](skills/develop-react-frontend/references/side-effects-and-compiler.md#画面コードでの-effect-の利用制限)。
- 替えてよいのは、連打、画面の再表示、応答が途切れた後の再送でも、同じ注文が一度だけ確定するとき。

### 外から届いた値は使う前に確かめ、操作の許可はサーバーで決める

注文 API の型で金額を数値と宣言しても、実際に届いた文字列をそのまま計算に使えば合計を誤る。購入ボタンを隠しても要求を直接送れるので、画面の表示だけで購入を制限することはできない。

- [受信した値を実行時に検証し](skills/develop-react-frontend/references/structure-and-lint.md#画面の状態と実行時の検証)、[サーバーで要求ごとに認可する](skills/develop-react-frontend/references/structure-and-lint.md#ブラウザとサーバーの境界)。
- 替えてよいのは、不正な値が使われる前に止まり、画面を経由しない要求にも同じ認可が働くとき。

### 起こりうる状態をすべて表し、失敗を隠さない

再送時に前回の成功を示すフラグを残すと、今回のエラーと成功が同時に表示される。応答が途切れたときに失敗と決めつけると、サーバーではすでに成立した注文を利用者が送り直しかねない。

- [判別可能な union で成功・拒否・成否不明を区別し、状態に合う案内を表示する](skills/develop-react-frontend/references/structure-and-lint.md#画面の状態と実行時の検証)。
- 替えてよいのは、相容れない状態を同時に表せず、成否不明のときに利用者が結果を確認できるとき。

### 一緒に変わるものをまとめ、変更が及ぶ範囲を絞る

注文履歴の画面、Hook、テストが別々の場所にあると、表示条件を変える際に一緒に直す箇所を見落としやすい。検索画面が注文履歴の内部の Hook を直接使っていれば、その Hook の引数を変えただけで検索画面まで壊れる。

- [画面・Hook・テストを機能ごとに置き、機能の外からは公開モジュールを使う](skills/develop-react-frontend/references/structure-and-lint.md#機能単位の配置と-import)。
- 替えてよいのは、一緒に直す箇所が分かり、ある機能の内部だけを変えても別の機能に修正が及ばないとき。

### 違反は、人が読む前に毎回同じ答えで止める

型検査、lint、整形、テスト、ビルドを別々に導入すると、各ツールの version と設定の組み合わせを自分で確かめ続けることになる。例えば lint を更新しただけで、注文画面からサーバー専用モジュールを import しても検査が通ることがある。

- [Vite+ の一つの version で検証済みの組み合わせを固定し、手元と CI で同じ違反例が止まることを確かめる](skills/develop-react-frontend/references/structure-and-lint.md#vite-で静的検査をそろえる)。
- ツールの組み合わせを自分で確かめ続けられる場合や、Vite を使わない場合は、別の構成を選べる。現在止めている違反が新しい方法でも止まり、手元と CI で同じ結果になることを確かめる。

### 利用者が受け取る結果で確かめる

フォームの state が送信可能になっていても、キーボードで注文ボタンにフォーカスできなければ、利用者は注文できない。state の値だけを確認するテストは、その画面でも通ってしまう。

- [利用者と同じように画面を操作し、表示や操作の結果を観測する](skills/develop-react-frontend/references/verification.md#観測する結果とテストで使う実装)。
- 替えてよいのは、利用者が必要な操作を行え、成功時と失敗時の表示を見分けられることを確かめられるとき。

## ほかの plugin と組み合わせる

| 組み合わせる plugin | 受け取るもの、渡すもの | 良くなること | 無いとき |
|---|---|---|---|
| `user-experience` | ワイヤーフレームと動線を受け取る | 状態ごとの表示と操作を、合意した画面と一致させられる | 依頼と今の画面に合わせる |
| `development-core` | API スキーマと実装対象のシナリオを受け取り、実装とテストを渡す。 | 共通の考え方を参照し、サーバーと画面を同じ API 仕様に基づいて実装できる。 | 今の API の応答と合意済みの画面仕様に従う。 |

## 導入

[リポジトリの導入と更新](https://github.com/naaaa0nn/harness-pluginsv2#導入と更新)に従い、この plugin の名前を指定する。次の例をリポジトリ内で実行すると、作業ツリーから Claude Code と Codex に導入できる。

```bash
repo=$(git rev-parse --show-toplevel)
bash "$repo/install-plugins.sh" --local --plugin react-convention
```

片方の runtime だけを対象にするには、`--runtime claude` または `--runtime codex` を追加する。
