package usecase

import (
	"example.com/library/api/internal/lending/notice/domain/vo"
	"example.com/library/internal/crosscutting/idgen"
)

type Register struct {
	ids   idgen.Generator
	title vo.Title
}
