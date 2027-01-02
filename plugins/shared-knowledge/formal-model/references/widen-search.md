# 日々の検査で探索範囲を広げる

検査の目的に合わせて、[変更の受入検査と日々の反例探索](../../verification-principles/references/build-and-rerun-checks.md#変更の受入検査と日々の反例探索の使い分け)を使い分ける。

同じモデル、性質、深さ、対象数で完了した有界検査を繰り返しても、調べる範囲と判定は変わらない。実行を中断した深さは未確認として扱う。時間を区切って深さを伸ばし、最後まで調べられた深さと対象数を記録する。到達可能な状態を調べ尽くしたら、人や物の数を増やして新しい組み合わせを調べる。乱数で実行する探索は、シードを毎回変え、再現用に記録する。決まりやモデルが変わったら、まず浅い範囲から確かめ直す。

| 実行器 | 広げる範囲 |
|---|---|
| Alloy | 時相モデルの有界検査では command の `steps` の上限を伸ばす。人や物を増やすときは対応するシグネチャのスコープを広げる。上限なしの検査で到達範囲を調べ尽くしても、結果が及ぶのは指定したスコープまでである。[ステップ数とスコープの指定](alloy-execution.md#範囲と実行器の制約を確かめる) |
| Quint の Apalache | 通常の有界検査は `quint verify --backend apalache --max-steps` の上限を伸ばす。対象数を変えるなら、モデルで人や物の集合を広げる |
| Quint の TLC | 通常の `quint verify --backend tlc` は、有限モデルの到達可能な状態を探索する。`--max-steps` で深さを伸ばす形にはせず、人や物の集合を広げる。完走したかは出力で確かめる |
| `quint run` | `--seed` を変えて回し、`--max-steps` で各試行の長さを、`--max-samples` で試行数を増やす。シード指定時は試行数も明示する |

仕様と引数は [Alloy の言語仕様](https://alloytools.org/spec.html)、[Apalache の実行資料](https://apalache-mc.org/docs/apalache/running.html)、[TLC の実行資料](https://lamport.azurewebsites.net/tla/current-tools.pdf)、[Quint の実行方法](quint-execution.md#検査を実行する)と、利用するバージョンのヘルプで確認する。
