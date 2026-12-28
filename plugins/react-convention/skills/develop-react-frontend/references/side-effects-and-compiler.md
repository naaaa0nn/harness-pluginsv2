# 副作用と React Compiler

書き方は導入先で選び、採用した規約は CI で検査する。既存の Effect は用途を見てから置き換えを判断する。

## 副作用を最小にする四原則

React は繰り返しレンダーする。開発時にルートの StrictMode が初回の Effect を再実行し、クリーンアップ漏れを見つける。描画や状態の監視を注文の起点にすると、同じ操作から二度注文しうる。

| 原則 | 違反の例 | lint で検出する範囲 |
|---|---|---|
| レンダーは純粋に保つ。 | レンダー中に乱数を引く、props を変更する、ref を読む。 | `react/purity` は既知の非純粋関数を、`react/immutability` と `react/refs` は値の変更や ref の読み書きを検出する。`react/globals` はグローバル変数の変更、`react/set-state-in-render` は無条件の state 更新を検出する。 |
| 一つの事実は一か所で持ち、派生値はレンダーで求める。 | Effect で計算した合計を state にコピーする。 | `react/set-state-in-effect` は Effect 内の同期的な state 更新を検出する。値の重複はレビューで見る。 |
| 操作に伴う変更はイベントから始める。 | 購入フラグを Effect で監視して注文する。 | 画面での Effect の直接利用を lint で止める。操作と更新の対応はレビューとテストで確かめる。 |
| 外部との同期は開始と終了を対にする。 | 接続先を変えても古い購読が残る。 | `react/exhaustive-deps` は依存の漏れを検出する。解除の有無はテストで確かめる。 |

## 状態の持ち主

同じ値を複数の state にコピーすると、更新のたびに同期が必要になる。次の取得元から読み、表示用の値はレンダーで求める。

| 状態 | 持ち主 |
|---|---|
| 共有・再訪・履歴で復元する検索条件 | URL |
| サーバーで確定した値 | サーバー。画面は取得キャッシュから読む。 |
| 未確定の入力 | フォーム。再取得した値で編集中の入力を上書きしない。 |
| 開閉や一時的な選択 | その値を使う最小範囲のコンポーネント。 |

## 画面コードでの Effect の利用制限

派生値を Effect で state に写すと同期が必要になる。更新を Effect から始めると、元の操作がなくても再実行されうる。画面での `useEffect`、`useLayoutEffect`、`useInsertionEffect` の直接利用を止め、次の方法を選ぶ。ref、タイマー、別の Hook に移しても、同じ値の複製や二重確定が残れば直っていない。

| やりたいこと | 代わりに使うもの | React・実行環境の条件 |
|---|---|---|
| 表示用の値を計算する | props と state からレンダー中に求める。 | 追加の React API は不要。 |
| 対象が変わったら初期化する | 仕様上入力を破棄するときは対象の ID を子の `key` に使う。 | 追加の React API は不要。 |
| フォームを送信する | イベントハンドラーから処理を始める。React 19 のフォーム Action は、拒否を戻り値にして正常終了すると、非制御入力を初期化する。入力を残す場合は制御入力を使うか、送信値を Action の状態に戻して再表示する。 | Server Function を渡す Action は対応するサーバー実行環境が必要。 |
| 親に操作結果を知らせる | 同じイベントで通知するか、親を state の持ち主にする。 | props とイベントで実装できる。 |
| 表示データを取得する | [表示データの取得](libraries.md#防ぐ誤りで道具を選ぶ)の条件に従って取得機構を選ぶ。 | 採用する製品の React 対応範囲に従う。 |
| 外部ストアを購読する | `useSyncExternalStore` に購読・解除とスナップショット取得を渡す。 | React 18 以降。SSR では `getServerSnapshot` がサーバーと初回 hydration で同じ値を返すようにする。 |
| DOM ノードへの接続・解除 | コールバック ref を使う。 | React 19 以降は cleanup 関数を返せる。React 18 以前は ref に渡る `null` で解除する。 |
| アプリ起動時に一度だけ初期化する | クライアントの起動処理で呼ぶ。 | ブラウザ専用の初期化はサーバーで実行しない。 |

Effect が必要な外部同期は、利用箇所を一覧できるよう `src/shared/external-sync/` に集める。WebSocket や React 外の部品との同期には、`useChatRoom(roomId)` のように用途を示す Hook を使う。描画前の DOM 計測が必要な場合だけ `useLayoutEffect` を使う。`useInsertionEffect` は CSS-in-JS ライブラリのスタイル挿入に限る。開発時はルートの StrictMode を有効にし、各 Hook の接続、解除、対象切り替えをテストする。

`useMount` や `useUpdateEffect` のように、実行時点だけを表す Hook に任意の処理を渡せるようにしない。何と同期するかが名前に表れず、画面で禁止した Effect の処理をその Hook 経由で実行できてしまう。

## Oxlint での検査

[Oxlint の設定](structure-and-lint.md#vite-で静的検査をそろえる)で画面コードからの Effect の直接利用を制限する。外部同期の例外でも、依存の向きと Hooks の規則は維持する。動的 import、`require`、ラッパー、ref やタイマーへの処理の移し替えはレビューで見る。

既存の Effect が多い場合は、新規・変更ファイルから直接利用を止める。末尾の `overrides.files` には未変更のファイルだけを列挙する。その階層の import 制約は `restrictImports` の第2引数を `true` にして再指定する。修正したファイルはリストから外す。

イベントハンドラーには同期関数を使い、開始した Promise の拒否も処理する。例えば通知設定の再読み込みでは、設定を表示するか、再試行を案内する。

```ts
function handleReloadSettings() {
  loadSettings()
    .then(settings => setSettings(settings))
    .catch(() => setError('設定を取得できませんでした。再試行してください。'))
}
```

`onClick` のように `void` を返すコールバックへ `async` 関数を直接渡すと `typescript/no-misused-promises` に違反する。lint は Promise の拒否を関数内で処理し切ったかを区別できないため、その場合も止める。`ignoreVoid: false` の設定では、`void loadSettings()` で Promise を捨てても `typescript/no-floating-promises` に違反する。

## React Compiler の導入

手書きのメモ化で依存が漏れると古い値が残る。新規アプリではメモ化を React Compiler に任せる。描画の遅さも手書きのメモ化もなければ省ける。

`useMemo`、`useCallback`、`memo` は実測で必要な箇所だけに理由を残して使う。既存のメモ化は、外した前後の動作と性能を確認する。

統合設定例では、Babel を別に通さず Vite の変換経路だけで済むため Oxc を使う。変換の安定性を優先するなら Babel を選ぶ。

| ビルド経路 | 選ぶ条件と設定 |
|---|---|
| Vite の Oxc 経路（実験的） | Vite 8 が必要。クライアント変換は `@vitejs/plugin-react` 6.4.0 と `oxc-transform-react` 0.163.0 を使い、下記の診断設定を組み合わせる。SSR は既定で変換せず、`compiler.experimentalSsrTransform` で有効にする。 |
| Babel | 安定した SSR 変換が必要なときや Oxc 経路から戻すときに選ぶ。Babel の先頭に `babel-plugin-react-compiler` を置く。Vite の React plugin 6 以降では下記の設定を使う。6 より前や SWC 構成では対応する Babel 併用手順を使う。 |
| フレームワークの統合 | Next.js 16 以降は `babel-plugin-react-compiler` と `reactCompiler: true`、Rspack 2.1 以降は `builtin:swc-loader` の `jsc.transform.reactCompiler: true` を使う。 |

React 19 は既定の `target: '19'` を使う。React 17・18 は対応する `target` と `react-compiler-runtime` が要る。既存アプリは対象ディレクトリか `compilationMode: 'annotation'` と `"use memo"` で範囲を絞る。`"use no memo"` は理由と解除条件を残す一時的な除外とする。

### 変換を確認する

Oxc の `compiler: true` だけでは、条件付き Hook 呼び出しなどを変換せずにビルドが通る。回復可能な診断を通常のビルドでは警告として出し、CI では失敗にするため、[統合設定例](structure-and-lint.md#vite-で静的検査をそろえる)の `reportDiagnostics: true` と `build.rolldownOptions.onLog` を組み合わせる。致命的な診断はビルドを失敗させる。導入時は条件付き Hook 呼び出しを含むコンポーネントで、通常の警告と `CI=true` での失敗を確かめる。

`vp build` の変換済み出力で、対象コンポーネントが Compiler のキャッシュを使うコードに変わったことを確かめる。対象を絞って minify を外すと確認しやすい。診断がなくても変換対象から漏れることがある。性能は別に測る。

Babel 経路では配布用に `panicThreshold: 'none'`、同じ変換経路と対象を使う CI の検査用ビルドでは `'all_errors'` を使う。`logger.logEvent` の `CompileSuccess` を期待した関数と照合し、`CompileSkip`、`CompileError`、`CompileDiagnostic` とイベントのない対象も調べる。

Vite+ の統合設定で Babel を使う場合は、`@babel/core`、`babel-plugin-react-compiler`、`@rolldown/plugin-babel` を入れ、統合設定の React plugin の import を置き換える。`babel` の import を追加し、`plugins` を次の例に合わせる。CI では `CI=true` でビルドする。

```ts
import react, { reactCompilerPreset } from "@vitejs/plugin-react";
import babel from "@rolldown/plugin-babel";
import { defineConfig } from "vite-plus";

export default defineConfig({
  plugins: [
    react(),
    babel({
      presets: [
        reactCompilerPreset({
          panicThreshold: process.env.CI === "true" ? "all_errors" : "none",
          logger: {
            logEvent(filename, event) {
              console.log("REACT_COMPILER_EVENT", filename, JSON.stringify(event));
            },
          },
        }),
      ],
    }),
  ],
});
```

## 実験段階の道具を採る条件

違反を早く見つけられるか、ツールの組み合わせを減らせる場合に使う。依存を固定し、設定と依存を一緒に戻せるようにする。更新ごとに違反例と出力差分を確認する。lint や整形など開発時だけに効く道具は、不具合が出たら戻せる範囲で使う。配布物を変えるビルド変換は、配布するビルドを E2E で確かめてから使い、対象を広げるときも先に確かめる。
