# Validation

`scripts/validate.sh` は、workspace の plugin package 構造契約、両 marketplace と両 manifest の identity、公開入口が `design-rdb-physical` の一つだけであること、`physical_design.py` の self-test（`design-rdb-physical` のテンプレートが、検査が読む物理制約の見出しを持つことを含む）、`tests/fixtures/library-lending/` の正例（`design-rdb-physical` の見本と同じ題材で、業務制約と物理制約の節だけを書いたもの）で、どの業務制約にも同じ名前の物理制約か分離性判断の見出しがちょうど一つあることを確かめる。

物理写像が業務の意味を保つか、外部キーの削除時の振る舞い、index と Read、分離レベルと繰り返しの回数、検証状態が証拠に支えられているかは、検査ではなく、資料と SKILL.md を読んで評価する。
