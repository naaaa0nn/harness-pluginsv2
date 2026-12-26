# terraform-convention

**決まったクラウド構成を Terraform のコードにし、要求した保証をどの設定が満たすかと、適用すると何が消えるかを、適用する前に示す。**

## どういう時に使うか

「このクラウド構成を Terraform にして」「この plan を適用してよいか見て」「state をどこに置くか決めて」と頼むときに使う。

## 何ができるか

| 入口 | 受け取るもの | 返すもの |
|---|---|---|
| [`develop-terraform`](skills/develop-terraform/SKILL.md) | 依頼、対象の環境、既存の Terraform のコード。あれば、クラウド構成の資料 | Terraform のコード、要求された保証ごとの満たす設定、消えるものと戻せるか、`state` の置き場、未確認と許可を待つ操作 |

## 何を疑うか

設計は正しいと仮定し、**作る、変える、維持する間に、設定の誤りで保証を失わないか**を疑う。余分な公開と権限のほか、保証を打ち消す設定、入れ替えの途中の停止、戻せない消失、環境の取り違え、手での変更を探す。業務の決まりと設計の誤りは、ここでは探さない。

## ここで決めないこと

| 決めること | 持つのは | 受け渡し |
|---|---|---|
| どの製品をどう置くか、費用、要求した保証を予算内で満たせるか | `technical-design` plugin の `formulate-cloud-architecture` | 受け取る。設定で満たせない保証は、その一件を返す |
| 適用してよいか、失うものを受け入れるか | 利用者 | 消えるものと、戻せるかを示して返す |

## 導入

[リポジトリの導入と更新](https://github.com/naaaa0nn/harness-pluginsv2#導入と更新)に従い、この plugin の名前を指定する。次の例は、リポジトリ内で実行すると、現在の checkout から Claude Code と Codex に導入する。

```bash
repo=$(git rev-parse --show-toplevel)
bash "$repo/install-plugins.sh" --local --plugin terraform-convention
```

片方の runtime だけを対象にするには、`--runtime claude` または `--runtime codex` を追加する。
