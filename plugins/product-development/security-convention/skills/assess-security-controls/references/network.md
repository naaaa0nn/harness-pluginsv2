# 通信

[構成の表](../../configure-security-controls/SKILL.md#強制する場所から構成を選ぶ)の「通信」を参照する。

| 項目 | ツールで見る結果 | AI が調べる所 | 人が決めること |
|---|---|---|---|
| 到達範囲 | 送信元ごとの接続と拒否を実測する。PostgreSQL 検査の `hba-cidr` では、HBA が許可する送信元の CIDR が承認済みの許可 CIDR に収まるかも確かめる | 待受、Firewall、実経路、HBA | 許可する送信元 |
| TLS | 各区間で平文を拒否し、名前と CA が一致するときだけ接続する。`hba-tls`、`server-tls`、`client-tls` を照合する | TLS 終端、ドライバ、信頼ストア | 信頼する CA と名前 |
| 外向き通信 | 模擬宛先で許可先には届き、許可外への通信は成立しない | 直接通信、IPv4・IPv6、DNS、プロキシ、リダイレクト後 | 処理ごとに許す宛先 |

タイムアウトしたら、どこで拒まれたかを記録する。HBA の静的な結果は [PostgreSQL 検査の `--hba`](data-store.md#postgresql-の実設定を承認済みの期待値と照合する)で読む。HBA に DNS 名や `samehost` があれば CIDR の照合は未確認になる。
