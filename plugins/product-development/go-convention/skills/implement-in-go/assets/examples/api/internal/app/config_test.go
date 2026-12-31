package app_test

import (
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"example.com/library/api/internal/app"
	"example.com/library/internal/crosscutting/errors"
)

func TestLoadConfig(t *testing.T) {
	t.Parallel()
	full := map[string]string{"LIBRARY_ADDR": ":8080", "LIBRARY_DATABASE_URL": "postgres://write", "LIBRARY_READ_DATABASE_URL": "postgres://read"}
	tests := []struct {
		id, name, description string
		missing               string
		want                  app.Config
	}{
		{
			id: "19d0b1", name: "すべてそろえば、設定を返す",
			description: `Given: 設定がすべてある
When: 設定を読む
Then: 環境変数の値がそのまま入る`,
			want: app.Config{Addr: ":8080", DatabaseURL: "postgres://write", ReadDatabaseURL: "postgres://read"},
		},
		{
			id: "19d0b2", name: "一つ欠けていれば、その名前を付けて失敗する",
			description: `Given: 読み取り用の接続先だけが無い
When: 設定を読む
Then: 欠けている変数の名前を付けて失敗する`,
			missing: "LIBRARY_READ_DATABASE_URL",
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			got, err := app.LoadConfig(func(name string) string {
				if name == tt.missing {
					return ""
				}
				return full[name]
			})
			assert.Equal(t, tt.want, got)
			if tt.missing == "" {
				require.NoError(t, err)
				return
			}
			require.ErrorIs(t, err, app.ErrConfigMissing)
			assert.Equal(t, []errors.Attr{{Key: "variable", Value: tt.missing}}, errors.AttrsOf(err))
		})
	}
}
