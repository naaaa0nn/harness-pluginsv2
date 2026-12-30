# React のテストと検証の実行時点

## 観測する結果とテストで使う実装

画面のテストでは要素をロールとアクセシブルネームで探す。ロールで特定できない項目は、ラベルなどで探す。

| 確かめる結果 | 実際の実装を使う範囲 | 差し替える範囲 |
|---|---|---|
| 入力の保持、空表示、失敗表示、再試行 | React コンポーネント、Hook、API アダプターを動かし、Testing Library で DOM を操作する。 | Mock Service Worker（MSW）で HTTP 境界の応答を差し替える。拒否、接続断、一部の不正レコードなど、画面が受け取る条件を制御する。 |
| 配布される画面の主要な操作 | Playwright で本番ビルドの主要操作を確認する。サーバーがあれば実 API まで通し、再読み込み後の結果も確かめる。 | テストで制御できない外部サービスをテストダブルにする。差し替えた箇所の連携結果は別途確かめる。 |
| SSR の初回表示、フォーカス、ブラウザ固有の挙動 | 実ブラウザで初回表示と操作後の状態を確かめる。SSR がある場合は、初回表示の不一致や、開発ビルドでの hydration の警告を確認する。 | 必要なら外部 API の応答だけを差し替え、ブラウザ、HTML、hydration は実装を使う。 |

読み取りや更新を変更するときは、結果が分かれる条件を試す。

- 独立したレコードの一部が不正でも、正常なレコードを引き続き操作でき、表示できないレコードがあると分かる。レスポンス全体が不正なときは、正常に取得した 0 件と異なる表示が出る。
- 送信中の再描画より前に連打し、最初の送信が拒否される場合を試す。入力が保持され、本人が再試行するまで更新は成立しない。再試行した操作は新たに受け付けられる。React 19 のフォーム Action で拒否を戻り値にした場合も、入力値が画面に残り、再送時の送信内容に含まれることを確かめる。
- MSW では操作を冪等キーごとに保存してから、応答を返さずに接続を切る。読み取りには保存した内容を返す。[再送の条件](structure-and-lint.md#更新の受付と冪等キー)を満たす場合は、再送のキーと内容が初回と一致することを確かめる。条件を満たさない場合は、成否の照合だけが行われることを確かめる。読み戻した確定結果は一つ表示される。重複防止は実 API でも検証する。

## テストの検査

DOM を使わないテストは、先頭に `// @vitest-environment node` を置くと、既定が jsdom でも Node.js で実行できる。

- DOM テストでは `testing-library/no-wait-for-side-effects` で `waitFor` 中の操作を止め、結果だけを待つ。
- Playwright の `await` 漏れは `playwright/missing-playwright-await` を使い、型情報を使う `typescript/no-floating-promises` と併せて検査する。
- Vitest には `vitest/require-awaited-expect-poll` も適用する。`expect.requireAssertions: true` でアサーションが実行されなかったテストを失敗させる。並行テストではテストコンテキストの `expect` を使う。 [Vitest の設定](https://vitest.dev/config/expect)

`testing-library/no-wait-for-side-effects` と `playwright/missing-playwright-await` は型情報を使わず、[Vite+ の設定例](structure-and-lint.md#vite-で静的検査をそろえる)では対象のテストだけに適用する。依存の脆弱性検査には `vp pm audit` を使い、依存が変わった Pull Request と定期実行で行う。

## 入力値と操作順序を生成するテスト

応答の到着順や連打で結果が変わりうる処理は、fast-check のモデルベーステストで操作の組み合わせを試す。モデルは実装から独立させ、現在の表示対象や受付済みの操作など、仕様から決まる期待値だけを持たせる。検索語や応答値とともに、検索の開始、連続送信、応答の到着、画面離脱を生成する。

非同期処理は境界の Promise を `fc.scheduler()` で制御し、操作列と組み合わせる場合は `fc.scheduledModelRun` を使う。たとえば先に送った検索の応答を後から解決し、新しい検索結果を上書きしないことを DOM で確かめる。連打では確定結果が重複せず、画面を離脱した後に遅延応答が次の画面を変えないことを確かめる。離脱後もサーバーで更新が続く仕様なら、再表示時には実際の確定状態を読み直す。

操作順が固定された画面は、少数の具体例で足りる。生成したテストが失敗したら、縮小後の入力と操作列、`seed` と `path`、生成に `fc.commands` を使った場合は `replayPath` も記録する。再現した不具合は、該当する結果を直接観測する回帰テストにする。

## 採用しない検証

- **大きな DOM スナップショット**は、差分に表示上の変更と実装の変更が混ざり、仕様違反を見分けにくい。
- **内部の state や mock の呼び出し回数**は、画面の振る舞いが同じでも、実装を変えただけで変わる。
- **業務ルールの組み合わせ**を画面で網羅しない。その判定を実装する層で確かめ、E2E は利用者の目的ごとに最後まで通す。

## 検証の実行時点

手元と CI で同じスクリプトと lockfile を使う（`vp run check`、`vp test`、`vp build`）。導入先に検証の配分の決まりがあれば従う。

| 時点 | 画面の変更で実行する検証 |
|---|---|
| 手元 | 型と lint、変更した機能の DOM テスト。操作結果が変わる画面は、実ブラウザで操作する。 |
| Pull Request | 型と lint、整形の確認、DOM テスト、試行回数を抑えた生成テスト、変更した画面のアクセシビリティの機械検査、変更が影響する目的の E2E。変更した行のうち、間違えると損失が大きい判定のミューテーションテスト。失敗したらマージしない。 |
| Pull Request（報告だけではマージを止めない） | 画面や動線を変えたら、AI エージェントが、テスト用データを入れた隔離した環境で、Playwright MCP を使って影響範囲を操作する。疑う点、操作範囲、期待結果の根拠は人が指定する。報告を仕様と照合し、今回の変更が原因の不具合はマージ前に直す。 |
| リリース前 | 本番ビルドで、果たせないと損失が大きい目的の E2E を、実 API まで通す。変更した動線をキーボードとスクリーンリーダーで操作し、対応するブラウザで確かめる。 |
| 毎晩 | 試行回数を増やした生成テスト、損失が大きい判定のミューテーションテスト、残りの目的の E2E。 |

アクセシビリティの機械検査には Playwright と axe を使う。未設定や不正な ARIA 属性は見つかるが、ラベルの意味が伝わるか、フォーカスが操作の順に移るかは分からない。そこは人が確かめる。

### 副作用と Compiler の検証

既存の Effect が多い間は、新規・変更ファイルが Effect 制限から除外されていないことを Pull Request で確かめる。既存コードだけの [override の例外リスト](side-effects-and-compiler.md#oxlint-での検査)を、修正に合わせて減らす。

- 操作で一度更新した後に再描画しても、確定した結果が増えないことを確かめる。
- 外部同期の Hook は、StrictMode で接続し、対象の切り替えとアンマウントで不要になった接続が解除されることを確かめる。セットアップの回数は固定しない。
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

### DOM シミュレーションで再現できない挙動

レイアウトや実ブラウザのフォーカスが結果を左右するコンポーネントには、Vitest Browser Mode を使う。Vite+ と同じ Vitest にそろえた `@vitest/browser-playwright` と `playwright` を加え、`test.browser` に `enabled: true`、`provider: playwright()`、`instances: [{ browser: 'chromium' }]` を置く。provider は `vite-plus/test/browser-playwright` から読み、Node.js のテストと併用するなら `test.projects` で分ける。CI ではプロジェクトの Playwright でブラウザを準備し、本番ビルドを通す E2E も Playwright で行う。

### 変更した行のミューテーションテスト

StrykerJS の `mutate` に、Pull Request の差分のうち、間違えると損失が大きい判定のファイルと行範囲を渡す。実行には Vitest Runner を使う。Browser Mode のテストでも変異を検出できるが、起動が遅いので、DOM シミュレーションで判定できるものはそちらで試す。

残った変異は一つずつ調べ、アサーションを足すか、不要な実装を消すか、理由を示して残す。スコアで合否は決めない。

| 道具 | コマンドや API の使い方 | 公式資料 |
|---|---|---|
| Testing Library・MSW | `getByRole(role, { name })` で要素を探し、MSW では HTTP リクエストを捕捉する。 | [Testing Library のクエリ](https://testing-library.com/docs/queries/byrole/) [MSW](https://mswjs.io/docs/) |
| Playwright | `test:e2e` に `playwright test` を登録した場合は、`vp run test:e2e` を実行する。プロジェクトを定義している場合は `vp run test:e2e --project=chromium` のように指定でき、機械検査は `@axe-core/playwright` の `AxeBuilder.analyze()` を使う。 | [Playwright CLI](https://playwright.dev/docs/test-cli) [ロールによる取得](https://playwright.dev/docs/locators) [アクセシビリティ検査](https://playwright.dev/docs/accessibility-testing) |
| Playwright MCP | 探索と報告に `browser_snapshot` のアクセシビリティスナップショットを使う。 | [Playwright MCP](https://github.com/microsoft/playwright-mcp#tools) |
| StrykerJS | `mutate` に `ファイル:開始行-終了行` を指定する。Vitest Runner は `testRunner: "vitest"` を指定する。 | [行範囲の指定](https://stryker-mutator.io/docs/stryker-js/configuration/) [Vitest Runner](https://stryker-mutator.io/docs/stryker-js/vitest-runner/) [変異の判定](https://stryker-mutator.io/docs/mutation-testing-elements/mutant-states-and-metrics/) |
| fast-check | `fc.scheduler()` と `fc.scheduledModelRun` で非同期の完了順を変える。`fc.assert` に渡す `numRuns` で反復数を指定する。 | [操作モデル](https://fast-check.dev/docs/guides/model-based-testing/) [非同期処理の順序](https://fast-check.dev/docs/guides/race-conditions/) [設定](https://fast-check.dev/docs/reference/configuration/) |

## 失敗の表示と記録

| 分類 | 利用者に表示する内容 | 記録と通知の目安 |
|---|---|---|
| 入力不備・業務上の拒否 | 直せる項目か、拒否の理由と次にできる操作を示す。 | 障害として通知しない。傾向が要るなら分類別に数える。 |
| 読み取り・通信の失敗 | 取得できなかった対象と再試行の可否を示す。送信が届いたか不明な場合は、成否の確認手段を示す。 | 失敗を表示に変換する箇所で分類を一度記録し、継続や増加で対応が要る時に通知する。 |
| 予期しない描画・処理の失敗 | 使えない範囲を示し、続行できる画面か復帰手段を案内する。 | 分類とアプリのリリース識別子を一度記録する。 |

ブラウザからの計測は、画面名、操作種別、失敗分類など、許可した項目だけを送る。利用者 ID は送らず、誰の操作かは、受け取ったサーバーが認証結果から ID で付ける。入力値、認証情報、完全な URL、レスポンス本文、未加工の例外メッセージは送らない。通信の失敗を意図的に再現し、画面の案内と送信される項目を確認する。
