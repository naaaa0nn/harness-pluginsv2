// Package mock は、手順の名前が mock でも、本番のコードとして検査されることを示す。
package mock

import "example.com/library/internal/contexts/billing/domain/fee" // 指摘: コンテキスト lending は、別のコンテキスト billing のコードを使わない

var _ fee.Repository
