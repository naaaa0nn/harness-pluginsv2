# screen-design

**一画面で何が分かり何ができるかと、複数の画面をたどって目的を達成する道筋を、図と短い資料でレビューできるようにする plugin です。**

## どういう時に使うか

画面の状態や操作を一枚ずつ決めたいときと、画面をまたぐ体験を確認したいときで入口を選びます。既存画面の説明には、確認できた現物か実装を根拠に使います。

- 「申請の画面を、入力中・受付済み・権限不足の状態に分けて描いて」なら `draft-screen-skeleton`。
- 「既存の画面図を使い、登録から結果の確認までと、失敗して戻る道筋を描いて」なら `draft-ux-story`。
- 「操作の位置を変えたので、画面図とそれを参照する資料を確認して」なら `draft-screen-skeleton`。

似た依頼では、欲しい成果に応じて入口を選びます。

- 「受付と目的達成を区別する業務上の場面を、観測できる結果で書いて」なら `bdd-discovery-and-formulation`。
- 「決まった表示と操作を React で作って」なら `react-convention`。

## 何ができるか

| 入口 | 受け取るもの | 返すもの |
|---|---|---|
| [`draft-screen-skeleton`](skills/draft-screen-skeleton/SKILL.md) | 対象画面と目的、画面・業務の根拠、資料と図の保存先。更新時は参照元を探す範囲 | 状態ごとの区画・表示・操作・行き先を示す図と短い資料、同期した図、検査結果と未決 |
| [`draft-ux-story`](skills/draft-ux-story/SKILL.md) | 利用者と目的、対象範囲、業務の決まり、状態ごとの既存画面図、資料と図の保存先 | 操作・応答・次の画面をつないだ UX 資料、失敗や権限不足の分岐、検査結果と未決 |

一画面の資料は、別の道筋から同じ画面に来ても成立する役目を持ちます。複数画面の資料は、結果や判断が変わるところで道筋を区切り、利用者が次にできることを示します。

## 何をしないか

業務規則や利用者が得る結果の根拠は `bdd-discovery-and-formulation`、API の公開契約は `verification-strategy` が扱います。

表示と操作のコードおよびテストは `react-convention` で扱います。

## ほかの plugin との関係

`bdd-discovery-and-formulation` の業務規則と利用場面、`verification-strategy` の公開契約を設計の根拠にできます。

状態ごとの画面図は `draft-ux-story` に渡せます。案件内に既存の図があれば、その図が必要な状態と操作を示すことを確かめて使えます。

各 plugin は個別に使えます。案件で揃えた資料も入力にでき、どの成果を次の仕事へ渡すかは案件側で決めます。

## 導入

[リポジトリの導入と更新](https://github.com/naaaa0nn/harness-pluginsv2#導入と更新)に従い、この plugin の名前を指定します。次の例は、リポジトリ内で実行すると、現在の checkout から Claude Code と Codex に導入します。

```bash
repo=$(git rev-parse --show-toplevel)
bash "$repo/install-plugins.sh" --local --plugin screen-design
```

片方の runtime だけを対象にするには、`--runtime claude` または `--runtime codex` を追加します。
