# React の構成と静的検査

## 機能単位の配置と import

一緒に変わる画面、Hook、API アダプター、テストを `src/features/<機能>/` に置く。ルートと機能の組み立ては `src/app/` に置き、各機能が公開するコンポーネントや関数を直接 import する。

```mermaid
flowchart TD
    app["app<br/>ルートと組み立て"] -->|import| features["features<br/>機能ごとの公開モジュール"]
    app -->|import| shared["shared<br/>共通部品と external-sync"]
    features -->|import| shared
    classDef normal fill:#162436,stroke:#8ab6ec,color:#f2f2f2,stroke-width:2px
    class app,features,shared normal
```

機能間の依存が必要なら、lint 設定の `overrides` の末尾に依存元だけに適用する設定を置き、依存先の公開モジュールの import を許可する。許可する alias は公開モジュールの名前に限り、内部への import 制約は維持する。

`src/shared/external-sync/` は外部との同期を担う Hook のディレクトリとする。Effect を許す箇所を一か所に集めるため、利用する機能が一つでもここに置く。[副作用と React Compiler](side-effects-and-compiler.md)の lint 設定を組み合わせる。

後述の Vite+ の設定例では、依存先を alias で見分けられるよう、親ディレクトリへの相対 import を禁止する。同じ import 制約を検査できるなら、パスの書き方は替えてよい。同じディレクトリ以下は相対 import を使う。同じ機能内の別ディレクトリへは `@features/<自分の機能>/…`、同じブラウザ側の組み立て内では `@app/client/…` を使う。`app` から機能を使うときは `@features/<機能名>` の `index.ts` に限る。`server` から `shared` は参照できる。`app` と `features` への依存は禁止する。

TypeScript の `compilerOptions.paths` とビルドの両方に対応する alias を設定する。プロジェクトのルートから、`"@features/*": ["./src/features/*"]`、`"@app/*": ["./src/app/*"]`、`"@shared/*": ["./src/shared/*"]`、`"@server/*": ["./src/server/*"]` のようにワイルドカードで記述する。ディレクトリへの指定が `index.ts` に解決されることを確認する。

## ブラウザとサーバーの境界

画面での検査は、入力漏れや形式の誤りを早く知らせるために行う。業務上の拒否理由は API の結果に従って表示する。

ブラウザだけで動く構成では、公開可能なコードと設定だけをビルドに含める。権限や共有データの確定が必要なら API を通す。React のアプリにサーバー側がある構成では、サーバー専用処理は `src/server/`、ブラウザ側の組み立ては `src/app/client/` に置く。共通の型や変換は公開可能なモジュールに置き、レスポンスや props は必要な項目に絞る。

Server Components では `'use client'` が推移的な依存をクライアント側に含める。パスだけでサーバー専用コードを分離できない場合は、導入先が提供するサーバー専用のマーカーを使う。Client Component からそのコードを import するとビルドが失敗することを確かめる。Next.js では、サーバー専用モジュールに `import 'server-only'` を置く。

SSR した HTML はブラウザの初回レンダーと一致させる。React の API やサーバー連携機能は、導入先で解決された `react`、`react-dom` とサーバー連携パッケージの version で利用できるか確認する。

## 更新の受付と冪等キー

画面を開き直したときは、まずサーバーから成否を読み直す。成否がまだ不明で、開き直した後も再送を許すなら、初回のキーと送信内容を、サーバー側の操作記録など、画面を閉じても失われない場所に永続化する。永続化できない場合は成否の確認だけを行う。

受付フラグは、イベントハンドラーの中だけで読み書きする。送信中の表示は state から求め、レンダー中に ref を読まない。

- 冪等キーに対応する API では、受付時に操作ごとのキーを作り、送信内容とともに保持する。成功または拒否が確定したらフラグを解除し、拒否後の再試行は新しいキーで受け付ける。
- 成否不明の間はフラグを保持する。初回のキーと内容を保持していても、**再送時にサーバーの重複防止が効くと確かめられた場合だけ、同じキーと内容で再送する。** 保証が切れたか、確かめられない場合は、成否を照合する。再送すると同じ操作が二度成立しうるためである。照合でも成否が分からなければ担当者に引き継ぐ。引き受けるのは、利用者がその場で操作を終えられないことである。

## 画面の状態と実行時の検証

`status` のリテラルで種類を決め、各種類に必要な値だけを持たせる。読み取りは `loading`、`failed`、`empty`、`ready`、送信は `idle`、`pending`、`rejected`、`outcomeUnknown` に分ける。描画の `switch` は各状態を明示的に扱う。

外部入力は、必要なフィールドと値の形式を検証してから、画面が使う型へ変換する。型アサーションは検証の代わりにならない。

## Vite+ で静的検査をそろえる

Vite+ は、型検査、lint、整形、テスト、ビルドの検証済みの組み合わせを一つの version で固定する。手元と CI で同じ lockfile と [`vp run check`](#手元と-ci-で同じ検査を呼ぶ)、`vp test`、`vp build` を使う。同梱の道具は `vp toolchain` で確かめる。

Vite を使わない構成や、すでに別の道具で同じ違反を止めている repository では、その構成を保つ。Vite+ へ移行するときは、いま止めている違反例が移行した後も止まることを確かめる。React Router の Framework Mode では Vite plugin と `react-router dev`・`build`・`typegen` を使い、SSR・prerender・生成型を確認する。

以下は Vite+ の統合設定例である。テスト環境には `jsdom` を追加する。Compiler の選び方は [導入条件](side-effects-and-compiler.md#react-compiler-の導入)を参照する。

| 対象 | 確認した version |
|---|---|
| Vite+ | 1.12.0 |
| React・React DOM | 19.3.1 |
| TypeScript | 6.0.3 |
| Oxc の React Compiler 経路 | `@vitejs/plugin-react` 6.4.0、`oxc-transform-react` 0.163.0 |
| Babel の React Compiler 経路 | `@rolldown/plugin-babel` 0.3.2、`@babel/core` 8.1.9、`babel-plugin-react-compiler` 1.0.0 |
| テスト用 JS plugin（alpha） | `eslint-plugin-testing-library` 7.15.4、`eslint-plugin-playwright` 2.9.0、`eslint` 9.39.5 |
| DOM テスト環境 | `jsdom` 31.3.0 |

```ts
import { existsSync, readdirSync } from "node:fs";
import react from "@vitejs/plugin-react";
import { defineConfig } from "vite-plus";

const effectHooks = ["useEffect", "useLayoutEffect", "useInsertionEffect"];
const externalSync = "src/shared/external-sync/**";
const htmlProperties = [{ property: "innerHTML" }, { property: "insertAdjacentHTML" }];
const privatePaths = "(^[/]|^src/|(^|/)\\.\\.(/|$))";
const serverImports = "^@server(/|$)";
const appImports = "^@app(/|$)";
const featureImports = "^@features(/|$)";
const featureInternals = "^@features/[^/]+/";
const featureDirectory = new URL("./src/features/", import.meta.url);
const features = existsSync(featureDirectory)
  ? readdirSync(featureDirectory, { withFileTypes: true }).filter((entry) => entry.isDirectory())
  : [];
const plugins = ["eslint", "oxc", "react", "typescript", "import", "jsx-a11y", "unicorn"] as const;

function restrictImports(extra: string[], allowEffects = false, group: string[] = []) {
  return [
    "error",
    {
      paths: [
        { name: "react", importNames: allowEffects ? ["default"] : ["default", ...effectHooks] },
      ],
      patterns: [
        ...[privatePaths, ...extra].map((regex) => ({ regex })),
        ...(group.length > 0 ? [{ group, caseSensitive: true }] : []),
      ],
    },
  ] satisfies ["error", object];
}

export default defineConfig({
  plugins: [react({ compiler: { reportDiagnostics: true } })],
  resolve: { tsconfigPaths: true },
  build: {
    rolldownOptions: {
      onLog(level, log, forward) {
        if (process.env.CI === "true" && level === "warn" && log.plugin === "vite:react-compiler") {
          throw new Error(log.message);
        }
        forward(level, log);
      },
    },
  },
  lint: {
    plugins: [...plugins],
    categories: { correctness: "error" },
    ignorePatterns: ["node_modules/**", "dist/**", "coverage/**"],
    options: { typeAware: true, typeCheck: true, reportUnusedDisableDirectives: "error" },
    rules: {
      eqeqeq: "error",
      "unicorn/no-abusive-eslint-disable": "error",
      "react/rules-of-hooks": "error",
      "react/unsupported-syntax": "error",
      "react/no-danger": "error",
      "import/no-cycle": "error",
      "no-restricted-properties": ["error", ...htmlProperties],
    },
    overrides: [
      {
        files: ["**/*.{ts,tsx,mts,cts}"],
        rules: {
          "typescript/switch-exhaustiveness-check": "error",
          "typescript/no-floating-promises": ["error", { ignoreVoid: false }],
          "typescript/no-misused-promises": "error",
          "typescript/strict-boolean-expressions": [
            "error",
            {
              allowNumber: false,
              allowString: false,
            },
          ],
          "typescript/restrict-plus-operands": ["error", { allowNumberAndString: false }],
          "typescript/no-explicit-any": "error",
          "typescript/no-unsafe-assignment": "error",
          "typescript/no-unsafe-return": "error",
          "typescript/no-unsafe-argument": "error",
          "typescript/no-unsafe-call": "error",
          "typescript/no-unsafe-member-access": "error",
          "typescript/no-unsafe-type-assertion": "error",
          "typescript/no-non-null-assertion": "error",
        },
      },
      {
        files: ["src/**"],
        rules: {
          "no-restricted-imports": restrictImports([featureInternals]),
        },
      },
      {
        files: ["src/app/client/**"],
        rules: {
          "no-restricted-imports": restrictImports(
            [serverImports, featureInternals, "^@app$"],
            false,
            ["@app/**", "!@app/client", "!@app/client/**"],
          ),
        },
      },
      {
        files: ["src/server/**"],
        rules: {
          "no-restricted-imports": restrictImports([appImports, featureImports]),
        },
      },
      ...features.map(({ name }) => ({
        files: [`src/features/${name}/**`],
        rules: {
          "no-restricted-imports": restrictImports(
            [appImports, serverImports, "^@features$"],
            false,
            ["@features/**", `!@features/${name}`, `!@features/${name}/**`],
          ),
        },
      })),
      {
        files: ["src/shared/**"],
        excludeFiles: [externalSync],
        rules: {
          "no-restricted-imports": restrictImports([appImports, featureImports, serverImports]),
        },
      },
      {
        files: [externalSync],
        rules: {
          "no-restricted-imports": restrictImports(
            [appImports, featureImports, serverImports],
            true,
          ),
        },
      },
      {
        files: ["src/**/*.test.{ts,tsx}"],
        plugins: ["vitest"],
        jsPlugins: [{ name: "testing-library", specifier: "eslint-plugin-testing-library" }],
        rules: {
          "testing-library/no-wait-for-side-effects": "error",
          "vitest/require-awaited-expect-poll": "error",
        },
      },
      {
        files: ["e2e/**/*.spec.{ts,tsx}"],
        jsPlugins: [{ name: "playwright", specifier: "eslint-plugin-playwright" }],
        rules: { "playwright/missing-playwright-await": "error" },
      },
    ],
  },
  fmt: { ignorePatterns: ["node_modules/**", "dist/**", "coverage/**"] },
  test: {
    environment: "jsdom",
    include: ["src/**/*.test.{ts,tsx}"],
    expect: { requireAssertions: true },
  },
});
```

後の override は同じ規則の設定を置き換える。機能名に英小文字・数字・ハイフンを使い、`group` の `!` は後に置く。依存のインストール先は Git 管理外でも走査から除外する。

別名で import した React から Effect を呼べると、lint を回避して画面コードで Effect を使える。自動 JSX 変換では JSX のための React import は要らない。`src` では使う API と型を `react` から名前付きで import する。型は `import type { ReactNode } from "react"` のように書き、default import と名前空間 import は型専用でも制限する。Effect の名前付き import・re-export は外部同期のディレクトリに限る。動的 import、`require`、別経路の alias やラッパーはレビューで確認する。

外部 HTML の挿入を許す lint の例外は、[専用部品](libraries.md#防ぐ誤りで道具を選ぶ)一つに絞る。

### 手元と CI で同じ検査を呼ぶ

機能別 override はディレクトリを読むため、Vite+ は静的抽出から設定の評価に切り替わる。`VP_SKIP_STATIC_CONFIG=1` で毎回評価するよう指定し、手元と CI で `vp run check` を使う。Windows でも同じコマンドで動かすため `cross-env` を開発依存に加える。

```json
{
  "scripts": {
    "check": "cross-env VP_SKIP_STATIC_CONFIG=1 vp check --deny-warnings"
  }
}
```

機能の追加時は、自機能の内部 import は通り、他機能からは拒否されることを確かめる。型エラー、Effect、テスト用の JS plugin の違反も、対象ファイルで実際に止まることを確認する。

### 型と整形

TypeScript では `strict`、`noUncheckedIndexedAccess`、`exactOptionalPropertyTypes`、`noImplicitReturns`、`noFallthroughCasesInSwitch`、`noUncheckedSideEffectImports` を有効にする。数値を真偽値に使う式や、数値と文字列の暗黙の加算を止める。型付き lint は `allowJs` で対象に含めた JavaScript にも働く規則がある。TypeScript に限定する規則は JavaScript の override で明示的に無効にし、両方のファイルで確認する。alias の未解決は型検査とビルドで、循環は import の規則で検出する。

型付き lint と型診断が必要範囲を満たせば `tsc --noEmit` を重ねない。走査外の型診断、固定した TypeScript の診断、project references のビルドや型生成が要る場合はその工程を残す。[`files: []` のルート設定](https://www.typescriptlang.org/docs/handbook/project-references.html#overall-structure)では `tsc -b` で参照先を検査する。診断差の照合には `TSRS_FAST=0` も使う。規則の例外はファイルと規則を限定し、コメントを残す場合は理由をレビューする。新規アプリでは抑制コメントをレビューで除き、既存の抑制が多い場合は未使用の抑制を止めるところから始める。

Fast Refresh で export の制約を検査する場合は `react/only-export-components` を追加する。未使用ファイル・export・依存が増えたら Knip などで検出し、動的なエントリーポイントと生成物を設定する。

整形には `fmt` を使う。import の並べ替えを採るなら lint と重複させず、副作用 import の順は保つ。Tailwind 4 の並べ替えにはエントリーポイントのスタイルシートを指定する。既存の整形設定を移行するときは、引き継がれなかった項目と出力差分を見る。
