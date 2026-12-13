# plugin package の配置と、ほかの plugin への頼り方

plugin の repository は、すべて次の一つの形を取る。インストールの単位は package で、利用者が直接頼める仕事の入口（公開入口）は、manifest の `skills` が並べる skill である。

```text
<repository>/
├── .claude-plugin/marketplace.json     plugins[].source = "./plugins/<package>"
├── .agents/plugins/marketplace.json    plugins[].source = {source: local, path: "./plugins/<package>"}
└── plugins/<package>/
    ├── .claude-plugin/plugin.json      両 runtime の manifest は package の直下にだけ置く
    ├── .codex-plugin/plugin.json
    ├── skills/<entry>/                 公開入口。SKILL.md の name = <entry>
    │   └── SKILL.md  references/  scripts/  assets/
    ├── internal/<name>/                内部 skill。SKILL.md の name = <name>
    └── <共有のコード>/                  skill でない実行コード。SKILL.md を置かない
```

## manifest は両 runtime で一致させる

二つの marketplace と二つの manifest は、同じ package を同じ名前と version で宣言する。manifest の `skills` は `./skills/<entry>` の一覧で、`skills/` の直下にあるディレクトリと過不足なく一致する。`metadata.harness` には、marketplace の名前を `marketplace` に置き、内部 skill があれば `internalPlugins` に `{<name>: ./internal/<name>}` で並べる。Codex の manifest の `interface` は比べない。

## 内部 skill は、二つ以上の公開入口が同じ判断を共有するときだけ置く

一つの公開入口からしか使わない判断は、その入口の中に置く。内部 skill を呼ぶだけの包みの入口も作らない。runtime の hook だけを担う部品は、`internal/<name>/` に hooks を宣言した両 runtime の manifest を持ち、SKILL.md を持たない。symlink は置かない。変えるのは source だけで、導入済みの cache は編集しない。

## skill は自分のファイルだけで仕事を終える

skill は、自分の SKILL.md、references、scripts、assets だけを読む。同じ package の別の skill のファイルを読ませたり、先に実行したことを前提にしたりしない。「この判断はあちらが持つ」と示すために、別の skill の名前を挙げるのはよい。スクリプトは、入口のディレクトリからの相対パス（`scripts/check.py`）で示す。

設定は、呼び出しの入力で受け取るのが基本である。repository ごとに永続する設定が要るときは、一つのファイルだけを読み、層を重ねて上書きしない。

## ほかの plugin には、公開入口の入出力だけで頼る

ほかの plugin を使うときは、その plugin の公開入口に、入口が宣言した入力を渡し、宣言した出力を受け取る。ただし、ほかの package が公開している template は、直接読んでよい（例：model-domain が write-doc の template を読む）。それ以外（相手の references、scripts、内部 skill、設定のキー、工程の名前、終了コード）には頼らない。相手の作りを知って書いた依存は、相手が内部を直しただけで壊れるからである。資料の形（文書型のひな形や見本）は、その型を持つ plugin の template が決め、使う側は写しを持たない。

## 検証

変更したら、その repository の `bash scripts/validate.sh` と、workspace の `bash /Users/naoya-nakamoriq/Documents/Github/harness-pluginsv2/scripts/validate.sh <repository の絶対パス>` を実行する。後者は、/Users/naoya-nakamoriq/Documents/Github/harness-pluginsv2/harness-tools/tools/validate-plugin-repository.py でこの文書の配置と manifest を検査する。検査の宣言は、そのスクリプトの docstring にある。
