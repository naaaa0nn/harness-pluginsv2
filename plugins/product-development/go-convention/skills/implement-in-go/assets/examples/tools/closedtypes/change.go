package main

import (
	"go/ast"
	"go/token"
	"go/types"
	"strings"
)

// parsing は、標準の interface が、ポインタで受けて自分を書き換えると決めているメソッドである。
var parsing = map[string]bool{"UnmarshalText": true, "UnmarshalJSON": true, "UnmarshalJSONFrom": true, "UnmarshalBinary": true, "GobDecode": true, "Scan": true}

// changes は、作った値を、後から書き換える所を見る。複製した値の項目だけを変える書き方は、元の値を変えないので通す。
func (c *checker) changes(n ast.Node, stack []ast.Node) {
	if len(stack) > 1 {
		if fn, ok := stack[1].(*ast.FuncDecl); ok && fn.Recv != nil && parsing[fn.Name.Name] {
			return
		}
	}
	switch n := n.(type) {
	case *ast.FuncDecl:
		if n.Recv == nil || parsing[n.Name.Name] {
			return
		}
		if ptr, ok := types.Unalias(c.TypesInfo.TypeOf(n.Recv.List[0].Type)).(*types.Pointer); ok && c.fixed(ptr.Elem()) {
			c.Reportf(n.Pos(), "%s のメソッドが、ポインタで受けている。値で受け、次の値を返す", typeName(ptr.Elem()))
		}
	case *ast.AssignStmt:
		for i, lhs := range n.Lhs {
			if n.Tok != token.DEFINE {
				c.written(lhs, false)
			}
			if len(n.Lhs) == len(n.Rhs) {
				c.renew(lhs, n.Rhs[i])
			}
		}
	case *ast.IncDecStmt:
		c.written(n.X, false)
	case *ast.CallExpr:
		if id, ok := ast.Unparen(n.Fun).(*ast.Ident); ok && (c.TypesInfo.Uses[id] == types.Universe.Lookup("delete") || c.TypesInfo.Uses[id] == types.Universe.Lookup("clear")) {
			c.written(n.Args[0], true)
		}
	}
}

// written は、書き込む先を根元へたどり、書き換えない型の中身が、元の値を持つ側と共有されたまま変わるかを見る。
// ポインタ、map、slice を通る書き込みは共有される。この関数で入れ替えた map と slice は、まだ共有されていない。
func (c *checker) written(expr ast.Expr, shared bool) {
	at := expr
	for {
		switch e := ast.Unparen(expr).(type) {
		case *ast.IndexExpr:
			if _, array := c.TypesInfo.TypeOf(e.X).Underlying().(*types.Array); !array {
				shared = true
			}
			expr = e.X
		case *ast.StarExpr:
			if t := c.TypesInfo.TypeOf(e); c.fixed(t) {
				c.Reportf(at.Pos(), "%s をポインタ越しに置き換えると、元の値を持つ側からも変わって見える。次の値を返す", typeName(t))
				return
			}
			shared, expr = true, e.X
		case *ast.SelectorExpr:
			if c.replaced[c.place(e)] {
				return // この関数が新しく入れた値である
			}
			owner := c.TypesInfo.TypeOf(e.X)
			if owner == nil {
				return
			}
			if ptr, ok := owner.Underlying().(*types.Pointer); ok {
				shared, owner = true, ptr.Elem()
			}
			if shared && c.fixed(owner) {
				c.Reportf(at.Pos(), "%s の %s を書き換えると、元の値を持つ側からも変わって見える。複製を変えて返す（map と slice は Clone する）", typeName(owner), e.Sel.Name)
				return
			}
			expr = e.X
		default:
			return
		}
	}
}

// renew は、局所変数の値の項目に、新しく作った値（関数の結果か、書いた値）を入れた所を覚える。
func (c *checker) renew(lhs, rhs ast.Expr) {
	switch rhs := ast.Unparen(rhs).(type) {
	case *ast.CallExpr:
		if at := c.place(lhs); at.root != nil {
			c.replaced[at] = true
		}
	case *ast.CompositeLit:
		if at := c.place(lhs); at.root != nil {
			c.replaced[at] = true
		}
		id, ok := lhs.(*ast.Ident)
		if !ok {
			return
		}
		for _, elt := range rhs.Elts {
			pair, ok := elt.(*ast.KeyValueExpr)
			if !ok {
				return
			}
			switch ast.Unparen(pair.Value).(type) {
			case *ast.CallExpr, *ast.CompositeLit:
				if key, ok := pair.Key.(*ast.Ident); ok {
					c.replaced[place{root: c.TypesInfo.ObjectOf(id), path: key.Name}] = true
				}
			}
		}
	}
}

// place は、変数の項目（next.notes）を、変数と項目の名前で表す。ほかの形には、空の値を返す。
func (c *checker) place(expr ast.Expr) place {
	if sel, ok := ast.Unparen(expr).(*ast.SelectorExpr); ok {
		if id, ok := ast.Unparen(sel.X).(*ast.Ident); ok {
			return place{root: c.TypesInfo.Uses[id], path: sel.Sel.Name}
		}
	}
	return place{root: nil, path: ""}
}

type place struct {
	root types.Object
	path string
}

// discarded は、値を変えずに次の状態か業務イベントを返すメソッドの結果を、受け取らずに捨てる所を見る。error は errcheck が見る。
func (c *checker) discarded(n ast.Node) {
	switch n := n.(type) {
	case *ast.ExprStmt:
		if call, name, results := c.command(n.X); call && !returnsError(results) {
			c.Reportf(n.Pos(), "%s の結果を捨てている。元の値は変わらないので、返された値を受け取って使う", name)
		}
	case *ast.AssignStmt:
		if len(n.Rhs) != 1 {
			return
		}
		call, name, results := c.command(n.Rhs[0])
		if !call || results.Len() != len(n.Lhs) {
			return
		}
		for i, lhs := range n.Lhs {
			if id, ok := lhs.(*ast.Ident); ok && id.Name == "_" && (i < results.Len()-1 || !returnsError(results)) {
				c.Reportf(n.Pos(), "%s の結果を捨てている。次の状態か業務イベントと、変わったかどうかの両方を受け取る", name)
				return
			}
		}
	}
}

// command は、書き換えない型か封じた interface のメソッドのうち、次の状態か業務イベントを返すものの呼び出しかを見る。
func (c *checker) command(expr ast.Expr) (bool, string, *types.Tuple) {
	call, ok := ast.Unparen(expr).(*ast.CallExpr)
	if !ok {
		return false, "", nil
	}
	sel, ok := ast.Unparen(call.Fun).(*ast.SelectorExpr)
	if !ok {
		return false, "", nil
	}
	method, ok := c.TypesInfo.Selections[sel]
	if !ok || method.Kind() != types.MethodVal || !c.fixed(method.Recv()) && !c.closedInterface(method.Recv()) {
		return false, "", nil
	}
	sig, ok := method.Type().(*types.Signature)
	if !ok {
		return false, "", nil
	}
	for v := range sig.Results().Variables() {
		if c.next(v.Type()) {
			return true, sel.Sel.Name, sig.Results()
		}
	}
	return false, "", nil
}

// next は、sum type か、sum type を項目に持つ struct か、domain/event の struct かを見る。
func (c *checker) next(t types.Type) bool {
	if c.state(t) || c.event(t) {
		return true
	}
	s, ok := t.Underlying().(*types.Struct)
	if !ok {
		return false
	}
	for f := range s.Fields() {
		if c.state(f.Type()) {
			return true
		}
	}
	return false
}

func (c *checker) state(t types.Type) bool {
	named, ok := types.Unalias(t).(*types.Named)
	return ok && c.own(named) && (c.closedInterface(named) || c.variant(named))
}

// event は、domain/event に置いた業務イベントかを見る。
func (c *checker) event(t types.Type) bool {
	named, ok := types.Unalias(t).(*types.Named)
	return ok && c.own(named) && strings.HasSuffix(named.Obj().Pkg().Path(), "/domain/event")
}
