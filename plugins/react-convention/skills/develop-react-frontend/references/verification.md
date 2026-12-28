# React のテストと検証の実行時点

state が送信可能でも、ボタンにフォーカスできなければキーボードで送信できない。操作と表示結果をテストする。

## 観測する結果とテストで使う実装

Testing Library や Playwright ではロールとアクセシブルネームで要素を探し、画面に出る結果を確かめる。ロールが適さない項目はラベルなどで特定する。

| 確かめる結果 | 実際の実装を使う範囲 | 差し替える範囲 |
|---|---|---|
| 入力の保持、空表示、失敗表示、再試行 | React コンポーネント、Hook、API アダプターを動かし、Testing Library で DOM を操作する。 | Mock Service Worker（MSW）で HTTP 境界の応答を差し替える。拒否、応答の途切れ、一部の不正レコードなど、画面が受け取る条件を制御する。 |
| 配布される画面の主要な操作 | Playwright で配布用ビルドの主要操作を確認する。サーバーがあれば実 API まで通し、再読み込み後の結果も確かめる。 | テストで制御できない外部サービスに差し替えを置く。差し替えた箇所の連携結果は別途確かめる。 |
| SSR の初回表示、フォーカス、ブラウザ固有の挙動 | 実ブラウザで初回表示と操作後の状態を確かめる。SSR がある場合は、初回表示の不一致や、開発ビルドでの hydration の警告を確認する。 | 必要なら外部 API の応答だけを差し替え、ブラウザ、HTML、hydration は実装を使う。 |

読み取りや更新を変更するときは、結果が分かれる条件を試す。

- 独立したレコードの一部が不正でも、正常なレコードを引き続き操作できる。レスポンス全体が不正なときは、正常に取得した 0 件と異なる表示が出る。
- 描画前に連打して最初の送信が拒否されたときは、入力が保持され、本人が再試行するまで更新は成立しない。再試行した操作は新たに受け付けられる。React 19 のフォーム Action で拒否を戻り値にした場合も、入力が表示と再送に残ることを確かめる。
- MSW では操作を冪等キーごとに保存してから応答を途切れさせる。読み取りには保存した内容を返す。再送のキーと内容が初回と一致し、読み戻した確定結果が一つ表示されることを確かめる。重複防止は実 API でも検証する。

## テストの検査

DOM を使わないテストは、先頭に `// @vitest-environment node` を置くと、既定が jsdom でも Node.js で実行できる。

- DOM テストでは `testing-library/no-wait-for-side-effects` で `waitFor` 中の操作を止め、結果だけを待つ。
- Playwright の待ち忘れは `playwright/missing-playwright-await` を使い、型情報を使う `typescript/no-floating-promises` と併せて検査する。
- Vitest には `vitest/require-awaited-expect-poll` も適用する。Vitest の `expect.requireAssertions: true` でアサーションが実行されなかったテストを失敗させる。並行テストではテストコンテキストの `expect` を使う。 [Vitest の設定](https://vitest.dev/config/expect)

`testing-library/no-wait-for-side-effects` と `playwright/missing-playwright-await` は型情報を使わず、[Vite+ の設定例](structure-and-lint.md#vite-で静的検査をそろえる)では対象のテストだけに適用する。依存の脆弱性検査は、依存が変わった Pull Request と[定期実行](libraries.md#防ぐ誤りで道具を選ぶ)で行う。Vite+ では `vp pm audit` を使える。

## 入力値と操作順序を生成するテスト

応答の到着順や連打で結果が変わりうる処理は、fast-check のモデルベーステストで操作の組み合わせを試す。モデルは実装から独立させ、現在の表示対象や受付済みの操作など、仕様から決まる期待値だけを持たせる。検索語や応答値とともに、検索の開始、連続送信、応答の到着、画面離脱を生成する。

非同期処理は境界の Promise を `fc.scheduler()` で制御し、操作列と組み合わせる場合は `fc.scheduledModelRun` を使う。たとえば先に送った検索の応答を後から解決し、新しい検索結果を上書きしないことを DOM で確かめる。連打では確定結果が重複せず、画面を離脱した後に遅延応答が次の画面を変えないことを確かめる。離脱後もサーバーで更新が続く仕様なら、再表示時には実際の確定状態を読み直す。

操作順が固定された単純な画面は、少数の具体例で確かめる。生成したテストが失敗したら、最小化された入力と操作列、`seed` と `path`、生成に `fc.commands` を使った場合は `replayPath` も記録する。再現した故障は、該当する結果を直接観測する回帰テストにする。

## 採用しない検証

- 大きな DOM スナップショットは、差分に表示上の変更と実装の変更が混ざり、仕様違反を見分けにくい。
- 内部の state や mock の呼び出し回数は、画面の振る舞いが同じでも実装の変更で変わる。表示と操作後の状態を観測する。
- 業務ルールの組み合わせは、その判定を実装する層で検証する。E2E は、画面とサーバーをつないで初めて観測できる結果に絞る。
- カバレッジの数値は、違反を検出できるかを示さない。未検証の分岐を見つける手がかりとして使う。

## 検証の実行時点

手元と CI で同じスクリプトと依存関係を使う。Vite+ では `vp run check`、`vp test`、`vp build` を使い、CI では lockfile を固定して依存を導入する。

| 時点 | 実行する検証 |
|---|---|
| 手元 | 変更した機能の DOM テストと型・lint を実行する。画面の操作結果が変わる場合は、対象を実ブラウザで操作する。 |
| Pull Request | 型検査、lint、整形の確認、変更の影響が及ぶ DOM テスト、短い生成テスト、変更した画面のアクセシビリティ機械検査を実行する。実ブラウザでしか確かめられない変更は対象を絞って通し、実装を変更した行にはミューテーションテストを行う。 |
| Pull Request（探索的テスト） | 画面や動線が変わったら、AI エージェントが影響範囲を操作する。 |
| リリース前 | 配布するビルドで重要なユースケースの E2E を実行する。変更した動線をキーボードとスクリーンリーダーで操作し、必要な対応ブラウザと実 API への連携も確認する。 |
| 毎晩 | 試行回数を増やした生成テスト、全体のミューテーションテスト、重要なユースケース以外の E2E を実行する。失敗したら再現に必要な値と順序を記録する。 |

**型検査、lint、整形の確認、DOM テスト、生成テスト、アクセシビリティの機械検査、対象を絞った実ブラウザのテストの失敗があればマージを止める。** 残った変異を個別に調べ、アサーションを足すか、不要な実装を消すか、理由を示して残すかを決める。スコアで合否は決めない。探索的テストの報告だけでは止めない。人が仕様と照合し、今回の変更が原因と確認できた不具合はマージ前に直す。

アクセシビリティの機械検査には Playwright と axe を使い、未設定や不正な ARIA 属性など、規則で判定できる違反を検出する。人はキーボードとスクリーンリーダーを使い、フォーカスが操作順に移るか、ラベルの意味と操作結果が読み上げで伝わるかを確かめる。

### 副作用と Compiler の検証

既存の Effect が多い間は、新規・変更ファイルが Effect 制限から除外されていないことを Pull Request で確かめる。既存コードだけに限った [override の例外リスト](side-effects-and-compiler.md#oxlint-での検査)を、修正に合わせて減らす。

- 操作で一度更新した後に再描画しても、確定した結果が増えないことを確かめる。
- 外部同期の Hook は、StrictMode で接続し、対象の切り替えとアンマウントで不要な接続が解除されることを確かめる。セットアップの回数は固定しない。
- Compiler を導入した範囲は、Pull Request の検査用ビルドで [変換の成功と見送り](side-effects-and-compiler.md#変換を確認する)を確認する。

合図でプラネタリウムの投影を進める Hook は、`src/shared/external-sync/use-projection-cue.ts` に置く。

```ts
import { useEffect } from "react";

export function useProjectionCue(source: EventTarget, advance: () => void) {
  useEffect(() => {
    const onCue = () => advance();
    source.addEventListener("cue", onCue);
    return () => source.removeEventListener("cue", onCue);
  }, [source, advance]);
}
```

同じディレクトリの `use-projection-cue.test.ts` で、切り替えとアンマウントで解除されることを確かめる。

```ts
import { renderHook } from "@testing-library/react";
import { StrictMode } from "react";
import { expect, test, vi } from "vite-plus/test";
import { useProjectionCue } from "./use-projection-cue";

test("切り替えとアンマウントで投影の合図を解除する", () => {
  const first = document.createDocumentFragment();
  const second = document.createDocumentFragment();
  const advance = vi.fn<() => void>();
  const { rerender, unmount } = renderHook(({ source }) => useProjectionCue(source, advance), {
    initialProps: { source: first },
    wrapper: StrictMode,
  });

  first.dispatchEvent(new Event("cue"));
  expect(advance).toHaveBeenCalledTimes(1);

  advance.mockClear();
  rerender({ source: second });
  first.dispatchEvent(new Event("cue"));
  expect(advance).not.toHaveBeenCalled();
  second.dispatchEvent(new Event("cue"));
  expect(advance).toHaveBeenCalledTimes(1);

  advance.mockClear();
  unmount();
  second.dispatchEvent(new Event("cue"));
  expect(advance).not.toHaveBeenCalled();
});
```

### Pull Request の探索的テスト

人が差分を読み、疑う点、操作範囲、期待結果の根拠、終了条件を指定する。AI エージェントは Playwright MCP を使い、テスト用データを入れた独立の環境で操作する。

操作順序、観測した結果、期待結果と根拠、画面の記録を報告する。

### DOM シミュレーションで再現できない挙動

レイアウトや実ブラウザのフォーカスが結果を左右するコンポーネントには、Vitest Browser Mode を使う。Vite+ と同じ Vitest にそろえた `@vitest/browser-playwright` と `playwright` を加え、`test.browser` に `enabled: true`、`provider: playwright()`、`instances: [{ browser: 'chromium' }]` を置く。provider は `vite-plus/test/browser-playwright` から読み、Node.js のテストと併用するなら `test.projects` で分ける。CI ではプロジェクトの Playwright でブラウザを準備し、配布ビルドを通す E2E も Playwright で行う。

### 変更した行のミューテーションテスト

StrykerJS の `mutate` に Pull Request の差分から実装ファイルと行範囲を渡す。Vitest の DOM シミュレーションで検証する場合は Vitest Runner を使う。Browser Mode は対象外とし、実ブラウザが必要な振る舞いは別のテストで確かめる。

実行時間が長ければジョブを並列化し、それでも待ち時間を超える場合は影響の小さい変更を毎晩に回す。

| 道具 | コマンドや API の使い方 | 公式資料 |
|---|---|---|
| TypeScript | [型と整形](structure-and-lint.md#型と整形)により別の型検査が要るとき、単一プロジェクトなら `tsc --noEmit` を使う。`references` があり、`files: []` でソースを持たないルート設定では、`tsc -b` で参照先をビルドし、設定に応じて成果物を出力する。 | [TypeScript CLI](https://www.typescriptlang.org/docs/handbook/compiler-options.html) [Project References](https://www.typescriptlang.org/docs/handbook/project-references.html#overall-structure) |
| Testing Library・MSW | `getByRole(role, { name })` で要素を探し、MSW では HTTP リクエストを捕捉する。 | [Testing Library のクエリ](https://testing-library.com/docs/queries/byrole/) [MSW](https://mswjs.io/docs/) |
| Playwright | `test:e2e` に `playwright test` を登録した場合は、`vp run test:e2e` を実行する。プロジェクトを定義している場合は `vp run test:e2e --project=chromium` のように指定でき、機械検査は `@axe-core/playwright` の `AxeBuilder.analyze()` を使う。 | [Playwright CLI](https://playwright.dev/docs/test-cli) [ロールによる取得](https://playwright.dev/docs/locators) [アクセシビリティ検査](https://playwright.dev/docs/accessibility-testing) |
| Playwright MCP | ブラウザ操作と `browser_snapshot` で得られるアクセシビリティスナップショットを探索と報告に使う。 | [Playwright MCP](https://github.com/microsoft/playwright-mcp#tools) |
| StrykerJS | `mutate` に `ファイル:開始行-終了行` を指定する。Vitest Runner は `testRunner: "vitest"` を使用し、Vitest Browser Mode は対象外である。 | [行範囲の指定](https://stryker-mutator.io/docs/stryker-js/configuration/) [Vitest Runner](https://stryker-mutator.io/docs/stryker-js/vitest-runner/) [変異の判定](https://stryker-mutator.io/docs/mutation-testing-elements/mutant-states-and-metrics/) |
| fast-check | `fc.scheduler()` と `fc.scheduledModelRun` で非同期の完了順を変える。`fc.assert` に渡す `numRuns` で反復数を指定する。 | [操作モデル](https://fast-check.dev/docs/guides/model-based-testing/) [非同期処理の順序](https://fast-check.dev/docs/guides/race-conditions/) [設定](https://fast-check.dev/docs/reference/configuration/) |

## 失敗の表示と記録

失敗の種類ごとに、画面に出す内容と運用担当者への通知を決める。

| 分類 | 利用者に表示する内容 | 記録と通知の目安 |
|---|---|---|
| 入力不備・業務上の拒否 | 修正できる項目を示す。業務上の拒否なら、理由と次にできる操作を示す。 | 通常の修正で回復する拒否は障害通知の対象から外す。傾向を見る必要がある場合は分類別に集計する。 |
| 読み取り・通信の失敗 | 取得できなかった対象と再試行の可否を示す。送信が届いたか不明な場合は、成否の確認手段を示す。 | 失敗を捕捉して表示に変換する箇所で分類を記録し、継続や増加によって運用対応が要る場合に通知する。 |
| 予期しない描画・処理の失敗 | 使えない範囲を示し、続行できる画面か復帰手段を案内する。 | 運用担当者が調査できる分類とアプリのリリース識別子を一度記録する。 |

ブラウザからの計測は、画面名、操作種別、失敗分類など、許可した項目だけを送る。利用者 ID など、個人を特定できる値は送信対象から除く。入力値、認証情報、完全な URL、レスポンス本文、未加工の例外メッセージは送らない。通信の失敗を意図的に再現し、画面の案内と送信される項目を確認する。
