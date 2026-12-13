# react-convention

**利用者が見る結果と実行する操作を、合意した業務の資料から React の画面とテストにする plugin です。**

## どういう時に使うか

表示の順、操作の前提、成功や拒否の結果が決まっていて、実装か修正を頼むときに使います。

- 「照会の結果をその順で表示して。空の場合と拒否された場合もテストして」。
- 「この申請操作を実装して。応答が途切れたら結果を読み直し、今の状態を出して」。
- 「認証を通るこの操作で、表示のテストと本番の配線を通すテストの置き場を決めて直して」。

似た依頼では、欲しい成果に応じて入口を選びます。

- 「空や失敗を含めて画面の骨組みと操作の位置を図にして」なら `screen-design`。
- 「利用者の目的まで実構成で確かめる経路を選んで」なら `verification-strategy`。

## 何ができるか

| 入口 | 受け取るもの | 返すもの |
|---|---|---|
| [`develop-react-frontend`](skills/develop-react-frontend/SKILL.md) | 業務知識、利用者の場面、クエリデータモデル、バックエンドの公開契約。該当する入口の保護の宣言と、あればテスト方針 | React の画面・操作のコードとテスト、判断した結果の種類、テストを置いた層、検査結果や未決 |

取得結果の順序や拒否の根拠は資料と公開契約から受け取ります。操作直後に通信が途切れて結果が分からない場合は、反映済みの可能性を踏まえて読み直す扱いを決めます。

表示や操作は利用者が観測できる結果でテストします。認証や経路を変えた場合は、実構成をつないで確かめる試験（E2E）も実行します。

## 何をしないか

業務規則と利用者の場面の定式化は `bdd-discovery-and-formulation`、外から呼べる入口の保護の宣言は `development-convention` が扱います。

テスト戦略と E2E で確かめる価値経路の設計は `verification-strategy` が扱います。

## ほかの plugin との関係

`bdd-discovery-and-formulation` の業務知識・利用者の場面・照会モデルや、案件で確定した同等の資料を画面へ写せます。

`verification-strategy` の公開契約やテスト方針、該当する `development-convention` の入口の宣言を受け取れます。実装とテストの結果は変更の検証へ渡せます。

各 plugin は個別に使えます。案件で揃えた資料も入力にでき、どの成果を次の仕事へ渡すかは案件側で決めます。

## 導入

[リポジトリの導入と更新](https://github.com/naaaa0nn/harness-pluginsv2#導入と更新)に従い、この plugin の名前を指定します。次の例は、リポジトリ内で実行すると、現在の checkout から Claude Code と Codex に導入します。

```bash
repo=$(git rev-parse --show-toplevel)
bash "$repo/install-plugins.sh" --local --plugin react-convention
```

片方の runtime だけを対象にするには、`--runtime claude` または `--runtime codex` を追加します。
