package marshaller

import (
	"example.com/library/internal/crosscutting/clock" // 指摘: repository/marshaller は、この clock を import しない
	"example.com/library/internal/crosscutting/idgen" // 指摘: repository/marshaller は、この idgen を import しない
)

type impure struct {
	clock clock.Clock
	ids   idgen.Generator
}
