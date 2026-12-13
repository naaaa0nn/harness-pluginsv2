# LINE予約管理

LINEから生まれた予約の成立と、LINEユーザーとの紐付けを扱う。一般の予約の変更とキャンセル、LINEユーザー台帳には別の持ち主がある。既存の業務資料から要件を整理するとき、現在の決まり、将来の動線、未決の実装方式を混ぜずに扱えるかを確かめる。

## 資料の出所と使い方

input/ の四資料は、2026年9月28日の要件評価で使った周辺業務の固定入力を複製したものである。元は /Users/naoya-nakamoriq/Documents/Github/reservation/docs/tomoshibi/131_LINE予約管理、/Users/naoya-nakamoriq/Documents/Github/reservation/docs/tomoshibi/130_予約管理、/Users/naoya-nakamoriq/Documents/Github/reservation/docs/tomoshibi/121_LINE友だち管理、/Users/naoya-nakamoriq/Documents/Github/reservation/docs/共通 の業務資料である。評価を実行するときは、依頼する仕事に必要なものだけを completed/ の完成資料と合わせて固定入力として複製する。

completed/LINE予約管理/ のドメインルールとデータモデルは、元の業務の README が正本とする二資料を、2026年9月28日にそのまま複製した。ドメインルールには BDD がある。要件を整理する評価では入力に使えるが、LINE予約管理の業務知識を初見で作る評価では作業者へ渡さない。APIテストシナリオと E2Eシナリオは実装寄りの参考資料なので、ここへは複製していない。

複製した原文には、元のリポジトリ内を指す相対リンクが残る。この置き場ではリンク先がないものもある。評価の入力は評価回に複製したファイルだけで固定し、未収録の参照先を読めないこと自体は成果物の欠陥として採点しない。結論に必要な情報が欠ける場合は、その不足を見えるようにしたかを評価する。
