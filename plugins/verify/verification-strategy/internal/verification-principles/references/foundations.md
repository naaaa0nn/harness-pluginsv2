# 原典と採った判断

| 判断 | 根拠と、このハーネスでの使い方 |
|---|---|
| 層とサイズを分け、速い検査を多く回す | Google は資源によるサイズと検証する範囲を分ける。Ham Vocke は、少数の広い経路と局所的な実依存の試験で速いフィードバックを得る構成を示す。固定の比率は置かず、違反のリスクに応じて配分する。[Testing Overview](https://abseil.io/resources/swe-book/html/ch11.html)・[The Practical Test Pyramid](https://www.martinfowler.com/articles/practical-test-pyramid.html) |
| 公開境界で観測し、実物を先に選ぶ | Google は振る舞いに着目した単体テストと、代替の忠実性を重視する。Vladimir Khorikov は回帰への防御、リファクタリングへの耐性、速いフィードバック、保守性をテストの評価に使う。管理される依存との内部のやり取りと、外部に届くやり取りを区別する。戦術 DDD の層への配分は、これらを本ハーネスに適用したもの。[Unit Testing](https://abseil.io/resources/swe-book/html/ch12.html)・[Test Doubles](https://abseil.io/resources/swe-book/html/ch13.html)・[Unit Testing Principles, Practices, and Patterns](https://www.manning.com/books/unit-testing)・[Khorikov 本人による managed / unmanaged の解説](https://techleadjournal.dev/episodes/58/) |
| テストを再現し、先に意図した赤を見る | Kent Beck の TDD は先に失敗を確かめ、実装してから整理する。Test Desiderata は決定性や隔離を重視する。本ハーネスでは守る結果の違反で赤になることと、不安定なら失う証拠を明示することを求める。[TDD is Kanban for Code](https://newsletter.kentbeck.com/p/tdd-is-kanban-for-code)・[Test Desiderata](https://github.com/KentBeck/TestDesiderata/blob/master/index.md) |
| 例、生成した性質、モデルを使い分ける | QuickCheck は生成する値と縮小した反例を、Hypothesis は状態を扱う操作の生成を示す。TLA+ の実践では仕様モデルの検査と、実装が仕様を満たすことの検査を分ける。本ハーネスは生成範囲と到達の確認を求め、実装の証拠を別途得る。[Specification Based Testing with QuickCheck](https://www.cs.utexas.edu/~hunt/FMCAD/fmcad11/papers/inv8.pdf)・[Hypothesis Stateful tests](https://hypothesis.readthedocs.io/en/latest/stateful.html)・[Specifying and Verifying Systems With TLA+](https://lamport.azurewebsites.net/pubs/spec-and-verifying.pdf) |
| 変異を絞り、検出した結果が正しいかをレビューする | Google は変更・到達行で有用な変異を絞り、少数の具体的な指摘を返した。Meta はビルド、安定した成功、変異の検出を機械で確かめ、テストの妥当性をレビューした。[Practical Mutation Testing at Scale](https://arxiv.org/html/2102.11378)・[Mutation-Guided LLM-based Test Generation at Meta](https://arxiv.org/html/2501.12862) |

影響・起きやすさ・気づきにくさでの配分、一つの約束ごとの主担当、受入を対象版の観測で判断すること、実装者と確認者を分けることは、本ハーネスでの検証の決まりである。

## 書き方とテストを動かす判断への補足

| 判断 | 根拠と適用 |
|---|---|
| 過去のイベントから集約を作る | イベントソーシングでは、蓄積したイベントから状態を再構成できる。集約の試験ではその公開復元を Given に使い、When に与えたコマンドが生んだ新しい事実に着目する。保存したイベント列の順序・版は実 DB の証拠に任せる。[Martin Fowler, Event Sourcing](https://martinfowler.com/eaaDev/EventSourcing.html) |
| 代替の役割を区別する | Fowler は応答を用意する代替と、相互作用を検証する mock を区別する。Google は実物の忠実性と代替の費用を比較する。本ハーネスでは管理できない外部への相互作用自体が契約のときに mock を限定する。[Mocks Aren't Stubs](https://martinfowler.com/articles/mocksArentStubs.html)・[Test Doubles](https://abseil.io/resources/swe-book/html/ch13.html) |
| 外部の提供側と契約を照合する | 消費側の期待と提供側の検証を分けて対応させる。片側の自作の代替で通った事実から、提供側の保証や実際の到達までは判断しない。[How Pact works](https://docs.pact.io/getting_started/how_pact_works) |
| 変換の前後の関係を性質にする | 個々の出力が独立に求めにくくても、入力を変換するときに出力同士が保つ関係を観測できる。関係自体に業務上の理由があるものを選ぶ。[Metamorphic Testing: A Review of Challenges and Opportunities](https://www.cs.hku.hk/data/techreps/document/TR-2017-04.pdf) |
| 不安定な試験を原因ごとに直す | Fowler は隔離不足・非同期・外部・時刻などに対応する対策を挙げる。隔離中の試験が失う保証と復帰条件を記録する扱いを、受入の証拠に結び付ける。[Eradicating Non-Determinism in Tests](https://martinfowler.com/articles/nonDeterminism.html) |
