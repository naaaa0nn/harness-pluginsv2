# react-convention

**利用者が開いて操作し、再読込しても結果を確かめられる React のフロントエンドを実装・修正します。** サーバー側を持つ構成を中心に、React の境界と、実際に配布される画面での表示・操作を扱います。

## どういう時に使うか

「保存済みの項目が一件壊れていても、他の項目を使えるようにして」「このフォームを直して。拒否後に入力を直せるようにして」「ローカルでは見える装飾が配布後に消えるのを直して」と頼むときに使います。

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
