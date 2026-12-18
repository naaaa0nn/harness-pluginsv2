# Mutation テストの実践と判断の根拠

## 変更行とテストが実行する行に絞る

- Google は、変更され、対象テストが実行し、有用な変異が見込める行に変異を入れた。論文でいう *arid* の例にログや内部のタイミング、メモリ管理などがある。このスキルでは、監査や公開の期限のように、合意した結果に効く箇所を調べる価値があるかで除外を決める。未到達行は到達範囲の不足として記録する。 [State of Mutation Testing at Google](https://research.google/pubs/state-of-mutation-testing-at-google/)・[Practical Mutation Testing at Scale、II 節と付録 A](https://arxiv.org/html/2102.11378)
- Google の比較では、変更一件あたりに生成される変異の中央値が、無抑制の 820 件から一行一変異で 77 件、さらに arid を除くと 7 件になった。別の分析では、複数の変異を持つ行の 90% 超で同じ行の変異がすべて同じ結果になった。報告件数も Google では変更ファイル数の 7 倍までに絞った。ここでは一行一変異から始め、レビューと実行の枠はプロジェクトで決める。 [Practical Mutation Testing at Scale、II-D・V-A 節](https://arxiv.org/html/2102.11378)・[Does mutation testing improve testing practices?](https://arxiv.org/html/2103.07189)

## 直せる指摘を返す

- Google は、生き残りをレビューで示し、有用でないという指摘を除外規則の改善に使った。有用と判断された指摘の割合は同社の報告で約 20% から 80% に上がった。後の調査では、分析した高優先度の不具合 1,502 件のうち 1,043 件で、修正時のテストが検出する変異を混入時に報告できたと推定された。検出の可否と指摘の価値を分け、合意した結果への差をレビューする根拠である。 [State of Mutation Testing at Google](https://research.google/pubs/state-of-mutation-testing-at-google/)・[Does mutation testing improve testing practices?](https://arxiv.org/html/2103.07189)
- Google は大規模での mutation score の算出費用と行動への結び付きにくさを指摘した。mizchi はカバレッジが実行の有無を示すと説明し、hyodo は指標そのものを目標にするとテストが形だけになりうると指摘した。このスキルは、件数を実行範囲とともに記録し、個々の差と守る結果から対応を決める。 [Practical Mutation Testing at Scale、II 節](https://arxiv.org/html/2102.11378)・[mutation test でテストの品質を測る](https://zenn.dev/mizchi/articles/mutation-test-quality)・[Mutation Testing 入門（Go）](https://zenn.dev/hyodo_explaza/articles/b04ad08bca46e1)

## テストが弱点を検出することと、期待値が正しいことを確かめる

- Meta は、ビルド、元のコードで安定して通ること、変異の検出を機械で確かめ、関連性とテストの書き方をレビューした。同社の評価では、等価性の判定材料から生成コメントを取り除くなど、コードの渡し方を変えると成績が改善した。検出は期待値の正しさの証明にならないため、このスキルはコードの振る舞いで分類し、合意した仕様から期待値を取る。Google が例示した内部容量などの変更検知に依存するテストは避ける。 [Mutation-Guided LLM-based Test Generation at Meta、§1・§5.3・§8](https://arxiv.org/html/2501.12862)・[Meta のテスト運用の報告](https://engineering.fb.com/2025/02/05/security/revolutionizing-software-testing-llm-powered-bug-catchers-meta-ach/)・[Meta の契約に関係するテストの報告](https://engineering.fb.com/2025/09/30/security/llms-are-the-key-to-mutation-testing-and-better-compliance/)・[Practical Mutation Testing at Scale、I 節](https://arxiv.org/html/2102.11378)

## 実行時間と作業ツリーを管理する

- mizchi は差分に絞った速いテストと結果の再利用を、hyodo は変異の数とテストの時間を見積もること、ファイルを一時的に書き換えるツールへの備えを勧めている。このスキルは通常検査が通ったクリーンな commit を使い、遅いテストの費用と扱いを記録する。再利用は版・テスト・実行条件を照合して行う。 [mutation test でテストの品質を測る](https://zenn.dev/mizchi/articles/mutation-test-quality)・[Mutation Testing 入門（Go）](https://zenn.dev/hyodo_explaza/articles/b04ad08bca46e1)

通常検査に lint を含めること、点検を実装者と別の担い手が行うこと、組み合わせの確認を PBT に任せる場合の分担は、このハーネスでの運用に合わせた。
