package vo

// Serial は、固有でないメソッドを持つ値の見本である。
type Serial struct{ v string }

func NewSerial(v string) Serial { return Serial{v} }

func (s Serial) Value() string                { return s.v }
func (s Serial) Next() Serial                 { return Serial{s.v + "1"} }
func (s Serial) String() string               { return s.v }              // 指摘: 業務の型の String は、その値に固有のメソッドでない
func (s Serial) IsZero() bool                 { return s.v == "" }        // 指摘: 業務の型の IsZero は、その値に固有のメソッドでない
func (s Serial) Equal(other Serial) bool      { return s == other }       // 指摘: 業務の型の Equal は、その値に固有のメソッドでない
func (s Serial) MarshalText() ([]byte, error) { return []byte(s.v), nil } // 指摘: 業務の型の MarshalText は、その値に固有のメソッドでない
