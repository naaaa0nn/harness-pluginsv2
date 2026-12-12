> 共通の規約は /Users/naoya-nakamoriq/Documents/Github/harness-pluginsv2/AGENTS.md にある。ここには、この repository だけの規則を置く。

# AGENTS.md

このrepositoryは、依頼と得られる根拠から、特定のRDB製品と版に対する物理設計を作成・改訂するsourceである。

- marketplaceへ公開するインストール対象は`rdb-design` package 1件だけにする。
- 公開入口は`design-rdb-physical`一つで、初回の作成と既存の物理設計資料の見直しを同じ入口で行う。内部skillは置かない。
- コマンドデータモデル、クエリデータモデル、要求、非機能要件、基盤構成は入力の資料として読み、変更しない。データモデル上の意味または業務不変条件の変更が必要なら、変更案と理由を返してその資料の持ち主へ戻す。
- 技術列、派生表、冗長化、materialized view、partitionなど、業務意味を変えない物理写像は物理設計に置ける。データモデルのテーブルとの1対1対応を要求しない。一次データ、同期、再構築、撤去方法を明示する。
- HA/DR、cloud service、network、computeの全体構成は所有しない。入力された基盤構成がRDBの整合性、Read鮮度、transaction、復旧へ与える影響だけを扱う。
- 実機測定が無い設計判断を実証済みにしない。公式仕様に基づく設計、仮説、実機で確認済みの結果を区別し、未実測なら検証計画と見直し条件を残す。
- RDB物理設計資料のtemplateと見本は、`design-rdb-physical`の`assets/templates/rdb-physical-design.md`と`assets/examples/rdb-physical-design.example.md`が持つ。検査が読む目印（`### 物理制約: <名前>` と `### 分離性判断: <名前>` の見出し）はこのtemplateが持ち、`physical_design.py`はそれと、入力のコマンドデータモデルの `#### 業務制約: <名前>` の見出しだけを読む。ほかの見出しの文言は読まない。
- 利用者へは問わない。答えで成果が変わる論点は、論点、具体例か反例、選択肢、推奨と理由を一組の未決として返し、その論点に依らない判断を進める。資料は入口が自分で書いて保存する。ほかの plugin の名前、skill、template には頼らない。
