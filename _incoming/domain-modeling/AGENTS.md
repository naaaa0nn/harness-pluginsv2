> 共通の規約は /Users/naoya-nakamori/Documents/Github/harness-pluginsv2/AGENTS.md にある。ここには、この repository だけの規則を置く。

# domain-modeling

この repository は、業務知識の資料（business-knowledge）から実装前の責務と境界を議論するドメインモデルの叩き台を作る skill `model-domain` を配布する。インストール対象は package `domain-modeling` 一つで、公開入口は `plugins/domain-modeling/skills/model-domain/` だけである。内部 skill は持たない。

- ドメインモデルの判断（境界の導き方、未決の基準と返し方）は公開入口の `SKILL.md` と `references/modeling.md` が持ち、資料の形と検査が読む目印は `assets/templates/domain-model.md` が持つ。ここには写さない。
- ほかの plugin を呼ばず、名前も書かない。入力の業務知識の資料は受け取るだけで書き換えない。設定ファイルは置かず、保存先は依頼で受け取る。
