package failure_test

import (
	"fmt"
	"testing"

	"connectrpc.com/connect"
	"github.com/stretchr/testify/assert"

	"example.com/library/internal/crosscutting/errors"
	"example.com/library/internal/crosscutting/failure"
)

func TestOfException(t *testing.T) {
	t.Parallel()
	got := failure.Of(errors.Define(errors.ErrForbidden, "loan_of_another_user", "他人の貸出を返す"))
	assert.Equal(t, connect.CodeNotFound, got.Code())
	assert.Equal(t, "貸出が無い", got.Message())
	assert.Equal(t, "[kind=forbidden reason=loan_of_another_user outcome_unknown=false exception=true]", fmt.Sprint(got.Attrs()))
}
