// Package dockertest は、準備が整うまで試す。
package dockertest

import (
	"context"
	"time"
)

func Retry(ctx context.Context, limit, interval time.Duration, try func() error) error {
	ctx, cancel := context.WithTimeout(ctx, limit)
	defer cancel()
	for {
		err := try()
		if err == nil {
			return nil
		}
		select {
		case <-ctx.Done():
			return err
		case <-time.After(interval):
		}
	}
}
