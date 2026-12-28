package main

import (
	"go/ast"
	"go/token"
	"go/types"
	"slices"
	"strings"
)

// branches は、場合に分けて答える所を見る。
func (c *checker) branches(n ast.Node, stack []ast.Node) {
	switch n := n.(type) {
	case *ast.TypeSwitchStmt:
		subject := switched(n)
		if inner := c.throughAny(subject); inner != nil {
			c.Reportf(n.Pos(), "%s を any に変えてから分けている。漏れを検査できないので、封じた interface のまま型 switch にする", typeName(inner))
		}
		if c.closedInterface(c.TypesInfo.TypeOf(subject)) {
			c.unanswered(n, n.Body, stack)
		}
	case *ast.SwitchStmt:
		if n.Tag == nil {
			c.disguised(n, conditions(n.Body))
		} else if len(c.values(c.TypesInfo.TypeOf(n.Tag))) > 0 {
			c.unanswered(n, n.Body, stack)
		}
	case *ast.IfStmt:
		if parent, ok := stack[len(stack)-1].(*ast.IfStmt); ok && parent.Else == n {
			return
		}
		var conds []ast.Expr
		for at, ok := n, true; ok; at, ok = at.Else.(*ast.IfStmt) {
			conds = append(conds, at.Cond)
		}
		c.disguised(n, conds)
	}
}

// switched は、型 switch が分ける式を返す。
func switched(n *ast.TypeSwitchStmt) ast.Expr {
	var expr ast.Expr
	switch assign := n.Assign.(type) {
	case *ast.ExprStmt:
		expr = assign.X
	case *ast.AssignStmt:
		expr = assign.Rhs[0]
	}
	if assert, ok := ast.Unparen(expr).(*ast.TypeAssertExpr); ok {
		return assert.X
	}
	return expr
}

// throughAny は、any(l) のように空の interface へ変えた式なら、元の封じた interface を返す。
func (c *checker) throughAny(expr ast.Expr) types.Type {
	call, ok := ast.Unparen(expr).(*ast.CallExpr)
	if !ok || len(call.Args) != 1 || !c.TypesInfo.Types[call.Fun].IsType() {
		return nil
	}
	if iface, ok := c.TypesInfo.TypeOf(call.Fun).Underlying().(*types.Interface); !ok || !iface.Empty() {
		return nil
	}
	t := c.TypesInfo.TypeOf(call.Args[0])
	if param, ok := types.Unalias(t).(*types.TypeParam); ok {
		t = param.Constraint()
	}
	if !c.closedInterface(t) {
		return nil
	}
	return t
}

// unanswered は、どの場合にも当たらない値（nil など）が、成功として通る分岐を見る。error を返せない関数は見ない。
func (c *checker) unanswered(n ast.Stmt, body *ast.BlockStmt, stack []ast.Node) {
	results := c.enclosing(stack)
	if results == nil || !returnsError(results) {
		return
	}
	for _, clause := range body.List {
		if clause, ok := clause.(*ast.CaseClause); ok && clause.List == nil {
			if len(clause.Body) == 0 || c.succeeds(clause.Body[len(clause.Body)-1], results) {
				c.Reportf(clause.Pos(), "default が、知らない値を成功として通している。error を返す")
			}
			return
		}
	}
	if next, ok := following(n, stack).(*ast.ReturnStmt); !ok || c.succeeds(next, results) {
		c.Reportf(n.Pos(), "default が無いので、知らない値が何もせずに通る。default で error を返す")
	}
}

func returnsError(results *types.Tuple) bool {
	return results.Len() > 0 && types.Identical(results.At(results.Len()-1).Type(), types.Universe.Lookup("error").Type())
}

// succeeds は、文が error の無い return かを見る。別の関数の戻り値をそのまま返す形は、その関数に任せる。
func (c *checker) succeeds(stmt ast.Stmt, results *types.Tuple) bool {
	ret, ok := stmt.(*ast.ReturnStmt)
	return ok && len(ret.Results) == results.Len() && !c.failure(ret.Results[len(ret.Results)-1])
}

// following は、同じ並びで次にある文を返す。
func following(n ast.Stmt, stack []ast.Node) ast.Stmt {
	var list []ast.Stmt
	switch parent := stack[len(stack)-1].(type) {
	case *ast.BlockStmt:
		list = parent.List
	case *ast.CaseClause:
		list = parent.Body
	}
	if i := slices.Index(list, n); i >= 0 && i+1 < len(list) {
		return list[i+1]
	}
	return nil
}

func conditions(body *ast.BlockStmt) []ast.Expr {
	var conds []ast.Expr
	for _, clause := range body.List {
		if clause, ok := clause.(*ast.CaseClause); ok {
			conds = append(conds, clause.List...)
		}
	}
	return conds
}

// disguised は、同じ値を封じた値と比べるだけの if の並びを見る。値が増えても、漏れを見つけられないからである。
func (c *checker) disguised(n ast.Node, conds []ast.Expr) {
	subject := ""
	for _, cond := range conds {
		compared := c.compared(cond)
		if compared == "" || subject != "" && compared != subject {
			return
		}
		subject = compared
	}
	if len(conds) > 1 {
		c.Reportf(n.Pos(), "封じた値 %s を if の並びで分けている。漏れを検査できる switch にする", subject)
	}
}

// compared は、s == A か、s == A || s == B の形なら、比べている式 s を返す。
func (c *checker) compared(cond ast.Expr) string {
	op, ok := ast.Unparen(cond).(*ast.BinaryExpr)
	if !ok {
		return ""
	}
	if op.Op == token.LOR {
		if left := c.compared(op.X); left == c.compared(op.Y) {
			return left
		}
		return ""
	}
	if op.Op != token.EQL {
		return ""
	}
	subject, value := op.X, op.Y
	if c.packageVar(value) == nil {
		subject, value = value, subject
	}
	if v := c.packageVar(value); v == nil || len(c.values(v.Type())) == 0 {
		return ""
	}
	return types.ExprString(subject)
}

// judged は、usecase が集約の状態を見て可否を決める所を見る。置き場と型の形だけで決める。
func (c *checker) judged(n ast.Node) bool {
	if !deciding(c.Pkg) {
		return false
	}
	var exprs []ast.Expr
	switch n := n.(type) {
	case *ast.TypeSwitchStmt:
		exprs = []ast.Expr{switched(n)}
	case *ast.TypeAssertExpr:
		if n.Type != nil {
			exprs = []ast.Expr{n.X}
		}
	case *ast.SwitchStmt:
		if n.Tag != nil {
			exprs = []ast.Expr{n.Tag}
		}
	case *ast.BinaryExpr:
		if (n.Op == token.EQL || n.Op == token.NEQ) && !c.TypesInfo.Types[n.X].IsNil() && !c.TypesInfo.Types[n.Y].IsNil() {
			exprs = []ast.Expr{n.X, n.Y}
		}
	}
	for _, expr := range exprs {
		t := c.TypesInfo.TypeOf(expr)
		if inner := c.throughAny(expr); inner != nil {
			t = inner
		}
		if !c.closedInterface(t) && len(c.values(t)) == 0 {
			continue
		}
		if named, ok := types.Unalias(t).(*types.Named); ok && placed(named.Obj().Pkg(), "domain") {
			c.Reportf(n.Pos(), "usecase が集約の %s を見分けている。集約のメソッドに判断させ、その結果を使う", typeName(t))
			return true
		}
	}
	return false
}

// deciding は、更新を扱う usecase の package かを見る。読むための変換をする usecase/query は除く。
func deciding(pkg *types.Package) bool {
	return placed(pkg, "usecase") && !strings.Contains(pkg.Path()+"/", "/usecase/query/")
}

// placed は、package の path に、その名前の directory があるかを見る。
func placed(pkg *types.Package, name string) bool {
	return slices.Contains(strings.Split(pkg.Path(), "/"), name)
}
