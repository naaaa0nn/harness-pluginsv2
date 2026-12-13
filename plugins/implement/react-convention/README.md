# react-convention

**React の画面と操作を実装・修正し、利用者が配布された画面で操作の対象と結果を確かめられるようにします。** サーバー側を持つ構成を中心に、外から受け取る値、サーバーとブラウザの境界、更新の受付と確定を扱います。

## どういう時に使うか

「一覧の一件を読み取れなくても、他の項目を使えるようにして」「このフォームで二重に送信されるのを直して」「どの項目の更新に失敗したか分かるようにして」と頼むときに使います。

## 何ができるか

| 入口 | 受け取るもの | 返すもの |
|---|---|---|
| [`develop-react-frontend`](skills/develop-react-frontend/SKILL.md) | 直す画面や操作、既存の実行環境とコード、表示・操作に関わる約束 | React の実装、観測した結果、未確認の結果と未決事項 |

## 導入

[リポジトリの導入と更新](https://github.com/naaaa0nn/harness-pluginsv2#導入と更新)に従い、この plugin の名前を指定します。次の例は、リポジトリ内で実行すると、現在の checkout から Claude Code と Codex に導入します。

```bash
repo=$(git rev-parse --show-toplevel)
bash "$repo/install-plugins.sh" --local --plugin react-convention
```

片方の runtime だけを対象にするには、`--runtime claude` または `--runtime codex` を追加します。
