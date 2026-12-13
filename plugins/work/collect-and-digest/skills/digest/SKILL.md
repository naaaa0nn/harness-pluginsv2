---
name: digest
description: 収集物（議事録や Slack など、日付ディレクトリの下に並ぶ front matter 付き Markdown）を期間で選び、`period-digest` 型の資料を1本作る。「日次まとめを作って」「今週の議事録をダイジェストにして」「月次まとめを作って」と言われたとき、また「どんなdigestがあるか」「いま素材が何件あるか」と聞かれたときに使う。収集そのものは扱わない。
---

# digest

溜まった収集物から、期間を区切って `period-digest` 型の資料を1本作る。議事録は「いつ何を話したか」の順に並んでいるが、読み手が要るのは「いま何が未決か」「何が決まったか」で並んだものである。**時間順から状態順への並べ替えが、この仕事の本体である。** 資料の形は、この入口のテンプレート [`assets/templates/period-digest.md`](assets/templates/period-digest.md) と見本 [`assets/examples/period-digest.example.md`](assets/examples/period-digest.example.md) が持つ。テンプレートは論点を思い出すための案内で、見本は判断の違いを見せるものであり、どちらも写す対象ではない。資料はこの入口が、テンプレートの区画と目印に従って書く。

## 入力

- `user_input`: 「daily を作って」「今週のまとめ」「どんなdigestがあるか」のような依頼。
- `references`: 任意。追加で従う資料の絶対path配列。手順の最初に読み、書くときに追加で従う。プロジェクト固有の規約や文脈は、対象repositoryのAGENTS.md / CLAUDE.mdとこの入力で渡される。
- 設定file: `<repository root>/.harness-plugins/digest.config.yml`。素材の置き場 `sources`、出力先 `output`、digestの定義 `digests`（`name`、`period`、`type: period-digest`、`prompt`）を持つ。記入例は [`assets/digest.config.example.yml`](assets/digest.config.example.yml) にある。

## 判断基準

依頼を定義の名前と期間に照合する。照会では該当する定義と収集元を列挙し、件数を求められたら手順2で定義ごとに期間、選択・除外件数と取得不能の理由を報告する。`digest_name` を一つに確定するのは資料を作るときである。確定できなければ候補と推奨理由を返して止まる。

## 手順

1. **設定を読む。** `python3 scripts/config.py read --repo <repository配下のpath>` で `<git root>/.harness-plugins/digest.config.yml` を読む。終了コード `2` なら診断を返して止まる。`values.digests` と `values.sources` を判断に使い、後続の `--config` には `read` が返した `config` の絶対pathを渡す。
2. **素材を選ぶ。** `python3 scripts/material.py list --config <設定file> --digest <digest_name> [--ref <YYYY-MM-DD>]` を実行する（明示期間は `--from` / `--to` の両方）。出力の `items` と `skipped` は[素材の扱い](references/sourcing.md)に従って読む。終了コード `2` の場合は診断を報告して止まる。
3. **静的情報の骨格を作る。** 素材選択の出力を使い、`python3 scripts/doc-meta.py skeleton --config <設定file> --digest <digest_name> --from <from> --to <to> --label <label> --materials <items JSON>` を実行する。共有する素材の属性は `doc-meta.py` の `SHAREABLE_MATERIAL_KEYS` が定める。終了コード `2` なら診断を返して止まる。骨格JSONの参加者を埋め、人が読む表と同じ内容を `<!-- doc-meta:begin ... doc-meta:end -->` のHTML commentとして資料の末尾に載せる。
4. **資料を書く。** 素材は、選択した各素材のfile、静的情報の骨格、空でなければ追加prompt。この入口の `assets/templates/period-digest.md` の区画と目印に従い、`assets/examples/period-digest.example.md` で判断の違いを確かめ、入力の `references` があればそれにも従って書く。保存先は、素材選択の出力 `output.dir` と、digest 名と期間から決めた `.md` ファイル名。既存資料は、この入口で作った資料の更新を明示された場合に書き直す。それ以外の既存資料に当たる場合は、対象と変更案を返して止まる。
5. **報告する。** 期間と `label`、素材の件数と拾わなかった件数、書いたfileの絶対path、付いたラベル（後で `doc-meta.py group` で束ねる手がかり）。

## 停止条件

止まるのは次の場合である。診断または `reason` を報告し、資料が書けたことにしない。

- 素材が0件、または取得不能な素材によって結論が変わり得る。[素材の扱い](references/sourcing.md)に従って報告する。
- 素材から区画を埋められず、資料が成り立たない。足りないものを返す。

次は止まらず、仮説を明示して進む。

- 基準日の指定が無い。日本標準時の当日を使い、報告に明記する。
- 参加者を素材本文から読み取れない。`participants_note` に理由を書いて進む。

## 出力

`period-digest` 型のMarkdown資料1本の絶対pathと、手順5の報告。照会の依頼では定義と素材数の報告だけを返す。
