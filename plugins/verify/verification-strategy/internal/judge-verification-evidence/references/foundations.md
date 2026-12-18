# 原典と採った判断

| 判断 | 根拠と、このハーネスでの使い方 |
|---|---|
| 層とサイズを分け、速い検査を多く回す | Google は資源によるサイズと検証する範囲を分ける。Ham Vocke は、少数の広い経路と局所的な実依存の試験で速いフィードバックを得る構成を示す。固定の比率は置かず、違反のリスクに応じて配分する。[Testing Overview](https://abseil.io/resources/swe-book/html/ch11.html)・[The Practical Test Pyramid](https://www.martinfowler.com/articles/practical-test-pyramid.html) |
| 公開境界で観測し、実物を先に選ぶ | Google は振る舞いに着目した単体テストと、代替の忠実性を重視する。Vladimir Khorikov は回帰への防御、リファクタリングへの耐性、速いフィードバック、保守性をテストの評価に使う。管理される依存との内部のやり取りと、外部に届くやり取りを区別する。戦術 DDD の層への配分は、これらを本ハーネスに適用したもの。[Unit Testing](https://abseil.io/resources/swe-book/html/ch12.html)・[Test Doubles](https://abseil.io/resources/swe-book/html/ch13.html)・[Unit Testing Principles, Practices, and Patterns](https://www.manning.com/books/unit-testing)・[Khorikov 本人による managed / unmanaged の解説](https://techleadjournal.dev/episodes/58/) |
| テストを再現し、先に意図した赤を見る | Kent Beck の TDD は先に失敗を確かめ、実装してから整理する。Test Desiderata は決定性や隔離を重視する。本ハーネスでは守る結果の違反で赤になることと、不安定なら失う証拠を明示することを求める。[TDD is Kanban for Code](https://newsletter.kentbeck.com/p/tdd-is-kanban-for-code)・[Test Desiderata](https://github.com/KentBeck/TestDesiderata/blob/master/index.md) |
| 例、生成した性質、モデルを使い分ける | QuickCheck は生成する値と縮小した反例を、Hypothesis は状態を扱う操作の生成を示す。TLA+ の実践では仕様モデルの検査と、実装が仕様を満たすことの検査を分ける。本ハーネスは生成範囲と到達の確認を求め、実装の証拠を別途得る。[Specification Based Testing with QuickCheck](https://www.cs.utexas.edu/~hunt/FMCAD/fmcad11/papers/inv8.pdf)・[Hypothesis Stateful tests](https://hypothesis.readthedocs.io/en/latest/stateful.html)・[Specifying and Verifying Systems With TLA+](https://lamport.azurewebsites.net/pubs/spec-and-verifying.pdf) |
| 変異を絞り、検出した結果が正しいかをレビューする | Google は変更・到達行で有用な変異を絞り、少数の具体的な指摘を返した。Meta はビルド、安定した成功、変異の検出を機械で確かめ、テストの妥当性をレビューした。[Practical Mutation Testing at Scale](https://arxiv.org/html/2102.11378)・[Mutation-Guided LLM-based Test Generation at Meta](https://arxiv.org/html/2501.12862) |

影響・起きやすさ・気づきにくさでの配分、一つの約束ごとの主担当、受入を対象版の観測で判断すること、実装者と確認者を分けることは、本ハーネスでの検証の決まりである。
