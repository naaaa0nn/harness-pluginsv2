// Package tools は、この repository の検査と生成の道具をまとめる。
package tools

//go:generate go tool sqlc generate -f ../sqlc.yaml
//go:generate buf generate .. --template ../buf.gen.yaml -o ..
