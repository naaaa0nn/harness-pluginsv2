# react-convention

**画面は、いまの値から毎回描画する。値を state に写して同期するコードを書かない。** この立場から、React の画面と操作の作り方、静的検査、テストを推奨する。ブラウザ専用アプリと、サーバーを持つアプリを対象にする。

## どういう時に使うか

「一覧の一件を読み取れなくても、ほかの項目を使えるようにして」「このフォームで二重に送信されるのを直して」「この `useEffect` は要る？」「React の lint を整えて」と頼むときに使う。

| 入口 | 受け取るもの | 返すもの |
|---|---|---|
| [`develop-react-frontend`](skills/develop-react-frontend/SKILL.md) | 直す画面や操作、既存の実行環境とコード、API 仕様、表示・操作に関わる要件。あれば、画面のワイヤーフレームと動線 | React の実装、観測した結果、未確認の結果と未決事項 |

## 何を推奨するか

理由と、引き受けること、捨てるものは、リンク先にある。

| 迷う場面 | 推奨 |
|---|---|
| `useEffect` を必要な時だけ使うか、禁止するか | [画面コードでは禁止し、外部との同期だけを専用の Hook に置く](skills/develop-react-frontend/SKILL.md#1-画面コードに-useeffect-を書かない) |
| 取得した値をストアに入れて配るか、取得元から読むか | [写さず、URL、取得キャッシュ、フォーム、コンポーネントのどれか一つが持つ](skills/develop-react-frontend/SKILL.md#2-取得した値を-state-やストアに写さない) |
| 遅い所に `useMemo` を書くか、初めから Compiler を入れるか | [React Compiler を標準にする](skills/develop-react-frontend/SKILL.md#3-メモ化は-react-compiler-に任せる) |
| 二重送信は `disabled` で足りるか | [ref のフラグで止め、冪等キーで確定を一度にする](skills/develop-react-frontend/SKILL.md#4-二重送信は-disabled-でなく-ref-で止める) |
| `isLoading` と `isError` を並べるか、`status` で分けるか | [判別可能な union にし、読み取りと送信を分ける](skills/develop-react-frontend/SKILL.md#5-同時に成り立たない状態は判別可能な-union-で表す) |
| 型を生成していれば、実行時の検証を省けるか | [省かず、不正な一件だけを隔離する](skills/develop-react-frontend/SKILL.md#6-型を生成していても届いた値を実行時に検証する) |
| 種類で分けるか、機能で分けるか | [機能で分け、外には `index.ts` だけを見せる](skills/develop-react-frontend/SKILL.md#7-機能ごとに置き機能の外には-indexts-だけを見せる) |
| 認可は画面やルートで済ませてよいか | [Server Function の呼び出しごとに認可する](skills/develop-react-frontend/SKILL.md#8-server-function-は公開-api-として扱う) |
| 実績のある道具を組み合わせるか、統合ツールに乗るか | [Vite+、oxlint、oxfmt にそろえ、実験段階の道具も採る](skills/develop-react-frontend/SKILL.md#9-道具は-vite-にそろえ実験段階のものも採る) |
| Hook を試すか、画面を操作するか | [画面を操作し、HTTP の応答だけを差し替える](skills/develop-react-frontend/SKILL.md#10-hook-や-state-でなく画面を操作して確かめる) |

**採るか、変えるか、採らないかは、導入先の repository が決める。** どの方法に替えても、次の三つは満たす。利用者が操作の対象と結果を見分けられる。同じ操作は一度だけ確定する。権限はサーバーで判定する。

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
