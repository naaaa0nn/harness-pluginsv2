package lending_test

import (
	"net/http"
	"net/http/httptest"
	"os"
	"testing"

	"github.com/stretchr/testify/assert"
)

func open(url string) (*http.Response, error) { return http.Get(url) }

func TestHTTP(t *testing.T) {
	t.Parallel()
	request := httptest.NewRequest(http.MethodGet, "/", nil)
	assert.NotNil(t, request)
	var body any = map[string]any{"id": "a"}
	assert.Equal(t, "a", body.(map[string]any)["id"].(string))
	id, _ := body.(string) // lint: Error return value is not checked
	assert.Empty(t, id)
	_ = os.Remove(body.(map[string]any)["id"].(string)) // lint: Error return value of `os.Remove` is not checked
	response, err := open("http://127.0.0.1:0")
	assert.Nil(t, response)
	assert.Error(t, err)
}
