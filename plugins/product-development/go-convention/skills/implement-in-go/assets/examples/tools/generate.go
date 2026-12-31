// Package tools は、この repository の検査と生成の道具をまとめる。
package tools

//go:generate go tool sqlc generate -f ../sqlc.yaml
//go:generate buf generate .. --template ../buf.gen.yaml -o ..
//go:generate go tool traces ../docs/lending/形式検証/操作列の書き出し.qnt ../api/internal/lending/orchestration/usecase/command/testdata/traces.json
