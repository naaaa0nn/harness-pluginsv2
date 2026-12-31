package app

import (
	"example.com/library/internal/crosscutting/errors"
)

// ErrConfigMissing は、起動に要る設定が無いことを表す。
var ErrConfigMissing = errors.Define(errors.ErrInternal, "config_missing", "起動に要る設定が無い")

// Config は、環境ごとに変わる設定である。
type Config struct {
	Addr            string
	DatabaseURL     string // 貸出を書くロールの接続先
	ReadDatabaseURL string // 読み取り専用のロールの接続先
}

// LoadConfig は、環境変数から設定を読む。一つでも欠けていれば、既定値で補わずに失敗する。
func LoadConfig(getenv func(string) string) (Config, error) {
	var c Config
	for _, v := range []struct {
		name string
		to   *string
	}{
		{"LIBRARY_ADDR", &c.Addr},
		{"LIBRARY_DATABASE_URL", &c.DatabaseURL},
		{"LIBRARY_READ_DATABASE_URL", &c.ReadDatabaseURL},
	} {
		value := getenv(v.name)
		if value == "" {
			return Config{}, errors.With(ErrConfigMissing, "variable", v.name)
		}
		*v.to = value
	}
	return c, nil
}
