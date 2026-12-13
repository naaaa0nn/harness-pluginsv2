---
name: digest
description: 収集物（議事録・Slack・セッション索引など日付directoryの下に並ぶfront matter付きMarkdown）を期間で選び、`period-digest` 型の資料を1本作る。「日次まとめを作って」「今週の議事録をダイジェストにして」「月次まとめを作って」と言われたとき、また「どんなdigestがあるか」「いま素材が何件あるか」と聞かれたときに使う。収集そのものは扱わない。
---

# digest

溜まった収集物から、期間を区切って `period-digest` 型の資料を1本作る。議事録は「いつ何を話したか」の順に並んでいるが、読み手が要るのは「いま何が未決か」「何が決まったか」で並んだものである。**時間順から状態順への並べ替えが、この仕事の本体である。** 資料の形は、この入口のテンプレート [`assets/templates/period-digest.md`](assets/templates/period-digest.md) と見本 [`assets/examples/period-digest.example.md`](assets/examples/period-digest.example.md) が持つ。テンプレートは論点を思い出すための案内で、見本は判断の違いを見せるものであり、どちらも写す対象ではない。資料はこの入口が、テンプレートの区画と目印に従って書く。

## 入力

- `user_input`: 「daily を作って」「今週のまとめ」「どんなdigestがあるか」のような依頼。
- `references`: 任意。追加で従う資料の絶対path配列。手順の最初に読み、書くときに追加で従う。プロジェクト固有の規約や文脈は、対象repositoryのAGENTS.md / CLAUDE.mdとこの入力で渡される。
- 設定file: `<repository root>/.harness-plugins/digest.config.yml`。素材の置き場 `sources`、出力先 `output`、digestの定義 `digests`（`name`、`period`、`type: period-digest`、`prompt`）を持つ。記入例は [`assets/digest.config.example.yml`](assets/digest.config.example.yml) にある。

## 判断基準

- **資料を作る依頼か、定義と素材数を知りたい依頼か。** 「どんなdigestがあるか」「素材は何件か」なら手順1と2だけを行い、設定の `digests` と `sources` 、`material.py list` の件数（選択と除外）を示して終える。除外件数が素材件数より多いときは置き場か期間の設定を疑うと添える。
- **依頼はどのdigest定義に当たるか。** 依頼を `digests[].name` と `period` へ照合し、`digest_name` と基準時刻（省略時は今日）を確定する。依頼の語（「今週」「日次」など）から一つに絞れるなら、それを仮説として採り報告に明記する。どの定義にも当たらず絞れないなら、資料を書いても無意味になるので候補を示して止まる。
- **素材は0件か。** 0件なら書かずに終わり、「その期間に素材が無い」と報告する。「置き場が無い」と「その期間に素材が無い」は別であり、`skipped` を見て設定ミスが疑われればそれを添える（[素材の扱い](references/sourcing.md)）。
- **型は固定か。** 作るのは `period-digest` 型だけで、この入口のテンプレートと見本に従って書く。他の型が要る依頼は、この入口の範囲の外として返す（[作れる型](references/types.md)）。
- **出典に戻れるか。** 素材の `url` を持ち回り、資料の各項目から元の発言へ戻れるようにする。文字起こし（`parts: true`）は既定で読まず、本文の記述が疑わしいときだけ開く。参加者は素材本文から読み取って埋め、読み取れなければ `participants_note` に理由を書く。

## 手順

1. **設定を読み、依頼を照合する。** `python3 scripts/config.py read --repo <repository配下のpath>` で `<git root>/.harness-plugins/digest.config.yml` を読む。設定が無いか形が違えば（`type` が `period-digest` 以外も含む）、終了code `2` と診断が返るので止まる。`values.digests` と `values.sources` を依頼と照合し、対象の `digest_name` と `reference_time` を確定する。以降の `material.py` / `doc-meta.py` の `--config` には `read` が返した `config` の絶対pathを渡す。
2. **素材を選ぶ。** `python3 scripts/material.py list --config <設定file> --digest <digest_name> [--ref <YYYY-MM-DD>]` を実行する（明示期間は `--from` / `--to` の両方）。出力は `from` / `to` / `label` / `count` / `items` / `skipped` / `type` / `output` / `prompt` を持つ標準出力のJSON、終了codeは `0` = 選んだ、`2` = 設定不備・型違反・期間不正（診断は標準出力のJSON `error`）。`2` なら止まる。`count` が0なら手順3以降へ進まず報告する。
3. **静的情報の骨格を作る。** `python3 scripts/doc-meta.py skeleton --config <設定file> --digest <digest_name> --from <from> --to <to> [--label <label>] [--materials <items JSON>]` を実行する。出力は参加者だけが空の骨格JSONで、素材は日付、収集元、題名、元のURLだけを持ち、手元のpathを持たない。資料は共有されるからである。終了codeは `0` = 作った、`2` = 不備。参加者を埋め、人が読む表と同じ内容のJSON（Markdownは `<!-- doc-meta:begin ... doc-meta:end -->` のHTML comment）として資料の末尾に載せる。
4. **資料を書く。** 素材は、選択した各素材のfile、静的情報の骨格、空でなければ追加prompt。この入口の `assets/templates/period-digest.md` の区画と目印に従い、`assets/examples/period-digest.example.md` で判断の違いを確かめ、入力の `references` があればそれにも従って書く。保存先は、`output.dir` をrepository root基準で解決したdirectoryの絶対pathと、digest名と期間から決めた `.md` file名。同じpathの既存資料は、利用者が更新を明示した場合だけ書き直す。素材から区画を埋められず資料が成り立たないときは、書かずに足りないものを報告して止まる。
5. **報告する。** 期間と `label`、素材の件数と拾わなかった件数、書いたfileの絶対path、付いたラベル（後で `doc-meta.py group` で束ねる手がかり）。

## 停止条件

止まるのは次の場合である。診断または `reason` を報告し、資料が書けたことにしない。

- `config.py` が `2` を返した。
- 依頼がどの `digests[].name` にも当たらず、依頼の語からも一つに絞れない。候補を示して止まる（必須入力の欠落）。
- 素材が0件。書かずに「その期間に素材が無い」と報告して終わる。
- 素材から区画を埋められず、資料が成り立たない。足りないものを返す。

次は止まらず、仮説を明示して進む。

- 依頼の語からdigest定義が一つに絞れる、基準時刻の指定が無い。その定義と今日を仮説として採り、報告に明記する。
- 参加者を素材本文から読み取れない。`participants_note` に理由を書いて進む。
- 除外件数が素材件数より多い。置き場か期間の設定ミスの可能性を報告に添えて進む。

## 出力

`period-digest` 型のMarkdown資料1本の絶対pathと、手順5の報告。照会の依頼では定義と素材数の報告だけを返す。
