# nihongo の検査の実行方法

実行には導入済みの `nihongo` と Python 3.10 以上が必要である。どちらかが無ければ機械検査を飛ばし、読み手による確認と素材・修正前の文章との照合を行う。

`nihongo_dir` には、実行環境が示す `nihongo` の `SKILL.md` の親ディレクトリを設定する。`before` は最初に受け取った文章、`draft` は点検時点の文章のファイルパスとする。

読み手に渡す前に、語と文の長さを点検する。

```sh
PYTHONDONTWRITEBYTECODE=1 python3 "$nihongo_dir/scripts/cli.py" lint --doc "$draft"
```

修正後は、修正前の文章、修正後の文章の順に渡す。

```sh
PYTHONDONTWRITEBYTECODE=1 python3 "$nihongo_dir/scripts/cli.py" diff "$before" "$draft"
```

この手順では上の引数だけを使い、検査を個人の書き方の記録、検査用フック、常時読み込む指示から独立させる。

検査が完了すると、候補なしなら終了コード `0`、候補ありなら `1` が返る。候補を出して `1` で終了したときは、その出力を読んで添削を続ける。ファイルが読めないなどの実行エラー（終了コード `2` など）を解消できなければ、実施できなかった検査と理由を報告する。
