package register

import (
	"example.com/library/internal/contexts/lending/domain/notice/vo"
	"example.com/library/internal/crosscutting/idgen"
)

type Register struct {
	ids   idgen.Generator
	title vo.Title
}
