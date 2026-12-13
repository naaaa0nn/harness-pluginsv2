# security-design

**壊されると困る業務結果と情報を特定し、ブラウザ・サーバー・インフラの各層でどう守るかを資料にする plugin です。**

## どういう時に使うか

防ぎたい失敗や被害の範囲がまだ曖昧なら、守るものを決める入口から始めます。すでに方針があるなら、相談したい層の分析を直接頼めます。

- 「このサービスで何を誰から守るか、最後に止める層まで決めて」なら `decide-what-to-protect`。
- 「ブラウザに届く情報や資格情報が、端末に残る場面の対策を分析して」なら `analyze-browser-security`。
- 「別の利用者のデータを読めないか、サーバーの認可と入力の扱いを見て」なら `analyze-server-security`。
- 「選んだクラウド構成の権限、ネットワークへの露出、監視と復旧の守りを分析して」なら `analyze-infrastructure-security`。

似た依頼では、欲しい成果に応じて入口を選びます。

- 「品質と予算の条件から、採用するクラウド構成を選んで」なら `system-design`。
- 「外部の入口ごとに認証・認可・利用上限を宣言して」なら `development-convention`。

## 何ができるか

| 入口 | 受け取るもの | 返すもの |
|---|---|---|
| [`decide-what-to-protect`](skills/decide-what-to-protect/SKILL.md) | 対象システムの要件・構成・コードのうち確認できる根拠、保存先。あれば利用者の決定 | 守る業務結果と情報、誰からどこまで守るか、信頼の境目を越える経路と最後に止める層の資料 |
| [`analyze-browser-security`](skills/analyze-browser-security/SKILL.md) | 守るものの資料、対象構成かコード、保存先 | ブラウザ・端末の情報と資格情報についての対策、採否の根拠、残るリスクの資料 |
| [`analyze-server-security`](skills/analyze-server-security/SKILL.md) | 守るものの資料、構成・業務資料・コードのうち確認できる根拠、保存先 | サーバー側の認可・入力・非同期処理などの分析、対策と残るリスク、保護の宣言が要る入口 |
| [`analyze-infrastructure-security`](skills/analyze-infrastructure-security/SKILL.md) | 守るものの資料、構成・インフラ設定・コードのうち確認できる根拠、保存先 | 権限、公開範囲、費用の抑制、鍵、復旧・監視などの対策と残るリスク、構成への提案 |

経路ごとに最後に止める層を決めます。各分析では、その層を通る経路の守りと、最後の守りが破れた場合の影響を扱います。

## 何をしないか

クラウドの製品選定は `system-design`、外部から呼べる入口ごとの保護の宣言は `development-convention` が扱います。

この plugin の成果は分析と対策を記した資料です。対策コードの変更やインフラ設定の適用は依頼を分けます。

## ほかの plugin との関係

`bdd-discovery-and-formulation` の業務知識と `system-design` の構成を、何を失うと困るか、どこで止められるかの根拠にできます。

守るものの資料を各層の分析へ渡し、層の分析で見つけた保護の抜けは資料の持ち主へ返します。宣言が要る入口は `development-convention` に引き継げます。

各 plugin は個別に使えます。案件で揃えた資料も入力にでき、どの成果を次の仕事へ渡すかは案件側で決めます。

## 導入

[リポジトリの導入と更新](https://github.com/naaaa0nn/harness-pluginsv2#導入と更新)に従い、この plugin の名前を指定します。次の例は、リポジトリ内で実行すると、現在の checkout から Claude Code と Codex に導入します。

```bash
repo=$(git rev-parse --show-toplevel)
bash "$repo/install-plugins.sh" --local --plugin security-design
```

片方の runtime だけを対象にするには、`--runtime claude` または `--runtime codex` を追加します。
