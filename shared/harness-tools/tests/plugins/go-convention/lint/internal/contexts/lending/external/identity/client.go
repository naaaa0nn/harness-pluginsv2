// Package external は、外部サービスを呼ぶ。
package identity

import (
	"context"
	"io"
	"net/http"
	"os"
)

// Get は、本文を読む。閉じる時の失敗では、読んだ結果が変わらない。
func Get(ctx context.Context, url string) ([]byte, error) {
	request, err := http.NewRequestWithContext(ctx, http.MethodGet, url, nil)
	if err != nil {
		return nil, err
	}
	response, err := http.DefaultClient.Do(request)
	if err != nil {
		return nil, err
	}
	defer response.Body.Close()
	return io.ReadAll(response.Body)
}

// Leaked は、本文を閉じない。
func Leaked(ctx context.Context, url string) (int, error) {
	request, err := http.NewRequest(http.MethodGet, url, nil) // lint: must not be called
	if err != nil {
		return 0, err
	}
	response, err := http.DefaultClient.Do(request.WithContext(ctx)) // lint: response body must be closed
	if err != nil {
		return 0, err
	}
	return response.StatusCode, nil
}

// Save は、書き込みが残らない失敗を捨てる。
func Save(name string, data []byte) error {
	file, err := os.Create(name)
	if err != nil {
		return err
	}
	defer file.Close() // lint: Error return value of `file.Close` is not checked
	_, err = file.Write(data)
	return err
}
