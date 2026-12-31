package idgen

import "uuid"

// V7 は、生成した順に並ぶ UUID を発行する。
type V7 struct{}

func NewV7() V7 { return V7{} }

func (V7) NewID() uuid.UUID { return uuid.NewV7() }
