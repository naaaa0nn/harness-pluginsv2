# product-planning

**現場の出来事から製品が解く課題を見つけ、誰のどんな未来を目指すかと、そこへ近づく戦略を言葉にする plugin。**

## どういう時に使うか

欲しい機能の案があっても、誰の問題に効くのかが曖昧なら、実際に起きた場面で、誰が何を得られず、どんな負担が生じたかを確かめる。

- 「手作業を自動化したいという話がある。最近の出来事から、本当に解く課題を整理して」なら `discover-hidden-problem`。
- 「この製品が誰にどんな将来をもたらすか、今後の判断に使える方針にして」なら `set-product-north-star`。
- 「目指す方向は決まったので、今どの障害に資源を寄せ、何を見送るか決めて」なら `set-product-strategy`。

## 何ができるか

| 入口 | 受け取るもの | 返すもの |
|---|---|---|
| [`discover-hidden-problem`](skills/discover-hidden-problem/SKILL.md) | 依頼と発言、最近の具体的な出来事、参照資料、保存先。改訂時は観測した結果 | 課題と価値仮説の資料、最も危うい前提と小さく確かめる方法 |
| [`set-product-north-star`](skills/set-product-north-star/SKILL.md) | 顧客理解、価値仮説、現在地、保存先 | 誰にどんな未来をもたらすかを定めた North Star の資料、判断原則と見直し条件 |
| [`set-product-strategy`](skills/set-product-strategy/SKILL.md) | 製品が目指す状態（North Star の資料があればそれ）、現在地・制約・利用者の判断、保存先 | 最重要課題の診断、基本方針、方針に寄与する行動と最初の到達点をまとめた戦略資料 |

課題と価値仮説は North Star の材料になり、North Star は戦略の材料になる。どの入口も、資料が無ければ記録と利用者の答えから始められる。

## 何をしないか

価値仮説を試す実験の実行、開発要件や品質要求の決定、業務規則の定式化は扱わない。

## 資料の書き方

**資料を書くときと直すときは、`write-doc` plugin も一緒に使う。** 何を決めて書くかはこの plugin が、読み手に伝わる文章にすることは `write-doc` が受け持つ。

## 導入

[リポジトリの導入と更新](https://github.com/naaaa0nn/harness-pluginsv2#導入と更新)に従い、この plugin の名前を指定する。次の例は、リポジトリ内で実行すると、現在の checkout から Claude Code と Codex に導入する。

```bash
repo=$(git rev-parse --show-toplevel)
bash "$repo/install-plugins.sh" --local --plugin product-planning
```

片方の runtime だけを対象にするには、`--runtime claude` または `--runtime codex` を追加する。
