# product-planning

**現場の出来事から製品が解く課題を見つけ、誰のどんな未来を目指すかと、そこへ近づく戦略を言葉にする plugin です。**

## どういう時に使うか

欲しい機能の案があっても、誰の問題に効くのかが曖昧なら、実際に起きた場面とその場の対処から始めます。

- 「手作業を自動化したいという話がある。最近の出来事から、本当に解く課題を整理して」なら `discover-hidden-problem`。
- 「この製品が誰にどんな将来を約束するか、今後の判断に使える方針にして」なら `set-product-north-star`。
- 「目指す方向は決まったので、今どの障害に資源を寄せ、何を見送るか決めて」なら `set-product-strategy`。

似た依頼では、欲しい成果に応じて入口を選びます。

- 「合意した目的から開発範囲や品質要求を整理して」なら `system-design`。
- 「受付や拒否が成立する条件を業務の例で詰めて」なら `bdd-discovery-and-formulation`。

## 何ができるか

| 入口 | 受け取るもの | 返すもの |
|---|---|---|
| [`discover-hidden-problem`](skills/discover-hidden-problem/SKILL.md) | 依頼と発言、最近の具体的な出来事、参照資料、保存先。改訂時は観測した結果 | 課題と価値仮説の資料、最も危うい前提と小さく確かめる方法 |
| [`set-product-north-star`](skills/set-product-north-star/SKILL.md) | 顧客理解、価値仮説、現在地、保存先 | 誰にどんな未来を約束するかを定めた North Star の資料、判断原則と見直し条件 |
| [`set-product-strategy`](skills/set-product-strategy/SKILL.md) | 完成済みの North Star、現在地・制約・利用者の判断、保存先 | 最重要課題の診断、基本方針、相互に支える行動と最初の到達点をまとめた戦略資料 |

課題の根拠は、希望の機能を挙げたことより、その困りごとに直面した人が実際に払った手間や費用に置きます。裏付けが足りないときは、確かめる前提として資料に残します。

## 何をしないか

価値仮説を試す実験の実行は範囲外です。合意した目的を開発要件や設計で使う品質要求にする仕事は `system-design` が扱います。

## ほかの plugin との関係

課題と価値仮説は North Star の材料になり、完成した North Star は戦略の前提になります。必要な資料がすでにあれば、途中の入口から始められます。

`system-design` には、対象利用者と価値仮説を要件の根拠として渡せます。仮説の状態も伝えることで、確認済みの要求と区別できます。

各 plugin は個別に使えます。案件で揃えた資料も入力にでき、どの成果を次の仕事へ渡すかは案件側で決めます。

## 導入

[リポジトリの導入と更新](https://github.com/naaaa0nn/harness-pluginsv2#導入と更新)に従い、この plugin の名前を指定します。次の例は、リポジトリ内で実行すると、現在の checkout から Claude Code と Codex に導入します。

```bash
repo=$(git rev-parse --show-toplevel)
bash "$repo/install-plugins.sh" --local --plugin product-planning
```

片方の runtime だけを対象にするには、`--runtime claude` または `--runtime codex` を追加します。
