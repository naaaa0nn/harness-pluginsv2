# write-doc

読み手が一度で理解し、判断や行動に使える文章を書く。書く前に、資料に出る概念、人、操作、値の名前を決め、本文では省略も言い換えもせずに使う。書いた文章は、書いた経緯を知らない読み手に読ませて直す。

書く仕事と添削する仕事を分けている。書いた本人は、言いたいことを先に知っているので、足りない説明を頭の中で補って読むからである。

| skill | 頼むこと | 渡すもの | 返るもの |
|---|---|---|---|
| [write-doc](skills/write-doc/SKILL.md) | 文章を書く、内容を変えて書き直す | 素材、誰が何を判断・実行するために読むか、あれば書式と保存先 | 文章、未決と問い、確かめていないこと |
| [review-doc](skills/review-doc/SKILL.md) | 抜き出した文と文章の全体を別々に読ませ、添削する | 文章、元の素材、読み手（下の三人から選ぶか、新しく定義する） | 直した文章、読み手が読み取れなかった文と取り違えた所、直した理由 |

用意してある読み手は、[5年目のエンジニア](skills/review-doc/assets/readers/engineer.md)、[業務を知る人](skills/review-doc/assets/readers/domain-expert.md)（非エンジニア）、[デザイナー出身の PdM](skills/review-doc/assets/readers/product-manager.md)（非エンジニア）である。

重要な資料は `write-doc` で書き、`review-doc` で読み手の理解を確かめる。短い連絡なら `write-doc` だけでよい。

## ほかの plugin と組み合わせる

この plugin だけで、最後まで使える。次を組み合わせると、受け渡しが確かになる。

| 組み合わせる plugin | 受け取るもの、渡すもの | 良くなること | 無いとき |
|---|---|---|---|
| `product-core`、`business-core`、`user-experience`、`technical-design`、`security-design` | 受け取る：資料の下書き。渡す：読み手に伝わる文章 | 何を決めて書くかは相手が、伝わる文章にすることはここが受け持ち、読み手が取り違えにくくなる | 渡された素材から書く |

外部 skill の `nihongo`（[AnIT012/nihongo](https://github.com/AnIT012/nihongo)、MIT License）を導入している場合、`review-doc` は語と文の長さを見直す候補と、修正前後で意味が変わった候補を受け取る。候補を先に点検すると、読み手には文から何を理解し、どう判断するかを見てもらえる。使えない環境では、読み手による二つの確認と素材・修正前の文章との照合で添削を進め、「nihongo の検査は未実施」と報告する。

## 導入

`write-doc` を指定し、[リポジトリの導入と更新](https://github.com/naaaa0nn/harness-pluginsv2#導入と更新)に従う。

## 謝辞

文の組み立ての考え方は、coji/natural-japanese（MIT License）に学んだ。
