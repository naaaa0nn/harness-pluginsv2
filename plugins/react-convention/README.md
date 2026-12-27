# react-convention

**React の画面と操作を実装・修正し、利用者が配布された画面で操作の対象と結果を確かめられるようにする。** サーバー側を持つ構成を中心に、外から受け取る値、サーバーとブラウザの境界、更新の受付と確定を扱う。

## どういう時に使うか

「一覧の一件を読み取れなくても、ほかの項目を使えるようにして」「このフォームで二重に送信されるのを直して」「どの項目の更新に失敗したか分かるようにして」と頼むときに使う。

## 何ができるか

| 入口 | 受け取るもの | 返すもの |
|---|---|---|
| [`develop-react-frontend`](skills/develop-react-frontend/SKILL.md) | 直す画面や操作、既存の実行環境とコード、API の約束、表示・操作に関わる要件。あれば、画面のワイヤーフレームと動線、API テストシナリオ、E2E テストの経路 | React の実装、観測した結果、未確認の結果と未決事項 |

## ほかの plugin と組み合わせる

この plugin だけで、最後まで使える。次を組み合わせると、受け渡しが確かになる。

| 組み合わせる plugin | 受け取るもの、渡すもの | 良くなること | 無いとき |
|---|---|---|---|
| `user-experience` | 受け取る：ワイヤーフレームと動線 | 状態ごとの表示と操作を、合意した画面と一致させられる | 依頼と今の画面に合わせる |
| `development-convention` | 受け取る：API のスキーマと、作る場面。渡す：実装とテスト | サーバーと画面を、同じ約束から作れる | 今の API の応答に合わせる |
| `verification` | 受け取る：API テストシナリオと、E2E テストの経路。渡す：実装とテストの証拠 | つないだ所の失敗を、画面で確かめられる | 直した画面を、実ブラウザで確かめる |

## 導入

[リポジトリの導入と更新](https://github.com/naaaa0nn/harness-pluginsv2#導入と更新)に従い、この plugin の名前を指定する。次の例は、リポジトリ内で実行すると、現在の checkout から Claude Code と Codex に導入する。

```bash
repo=$(git rev-parse --show-toplevel)
bash "$repo/install-plugins.sh" --local --plugin react-convention
```

片方の runtime だけを対象にするには、`--runtime claude` または `--runtime codex` を追加する。
