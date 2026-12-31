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
		} else if owner := c.unwrapped(n.Tag); owner != nil {
			c.Reportf(n.Pos(), "封じた値 %s を、包んだ項目で分けている。漏れを検査できる、値そのものの switch にする", typeName(owner))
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

// unwrapped は、s.v のように封じた値の項目を取り出した式なら、その封じた値の型を返す。
func (c *checker) unwrapped(expr ast.Expr) types.Type {
	sel, ok := ast.Unparen(expr).(*ast.SelectorExpr)
	if !ok {
		return nil
	}
	field, ok := c.TypesInfo.Selections[sel]
	if !ok || field.Kind() != types.FieldVal || len(c.values(field.Recv())) == 0 {
		return nil
	}
	return field.Recv()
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

// judged は、usecase が、読んだ集約の状態を見て可否を決める所を見る。置き場と型の形だけで決める。
// コマンドの結果と入力の種類を分ける所は、業務が決めた答えに応じて手順を進めるだけなので通す。
func (c *checker) judged(n ast.Node, stack []ast.Node) bool {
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
		if t := c.stateRead(c.origin(expr, stack)); t != nil {
			c.Reportf(n.Pos(), "usecase が集約の %s を見分けている。集約のメソッドに判断させ、その結果を使う", typeName(t))
			return true
		}
	}
	return false
}

// origin は、式が any への変換なら元の式を、一度だけ値を入れた局所変数なら入れた式を返す。
func (c *checker) origin(expr ast.Expr, stack []ast.Node) ast.Expr {
	expr = ast.Unparen(expr)
	if call, ok := expr.(*ast.CallExpr); ok && c.throughAny(call) != nil {
		return c.origin(call.Args[0], stack)
	}
	id, ok := expr.(*ast.Ident)
	if !ok || len(stack) < 2 {
		return expr
	}
	var from []ast.Expr
	ast.Inspect(stack[1], func(n ast.Node) bool {
		if assign, ok := n.(*ast.AssignStmt); ok {
			for i, lhs := range assign.Lhs {
				if to, ok := lhs.(*ast.Ident); ok && c.TypesInfo.ObjectOf(to) == c.TypesInfo.ObjectOf(id) {
					from = append(from, assign.Rhs[min(i, len(assign.Rhs)-1)])
				}
			}
		}
		return true
	})
	if len(from) != 1 {
		return expr
	}
	return ast.Unparen(from[0])
}

// stateRead は、式が読んだ集約の状態なら、その型を返す。
// 集約そのものか、集約のメソッドか項目が返す封じた値か、リポジトリの interfaceが返す封じた値である。
func (c *checker) stateRead(expr ast.Expr) types.Type {
	t := c.TypesInfo.TypeOf(expr)
	if tuple, ok := t.(*types.Tuple); ok && tuple.Len() > 0 {
		t = tuple.At(0).Type()
	}
	from := expr
	if call, ok := expr.(*ast.CallExpr); ok {
		from = ast.Unparen(call.Fun)
	}
	sel, selected := from.(*ast.SelectorExpr)
	if c.closedInterface(t) && c.aggregate(t) {
		if selected && from == expr && !c.aggregate(c.TypesInfo.TypeOf(sel.X)) {
			return nil // コマンドの結果に入っている値である
		}
		return t
	}
	if !selected || len(c.values(t)) == 0 || !domainType(t) {
		return nil
	}
	if owner := c.TypesInfo.TypeOf(sel.X); c.aggregate(owner) || persistence(c.TypesInfo.TypeOf(sel)) && domainType(owner) {
		return t
	}
	return nil
}

func domainType(t types.Type) bool {
	named, ok := types.Unalias(t).(*types.Named)
	return ok && named.Obj().Pkg() != nil && placed(named.Obj().Pkg(), "domain")
}

// aggregate は、値オブジェクトを除く domain の型のうち、次の状態を返すコマンドを持つか、リポジトリの interfaceが読んで返すものかを見る。
func (c *checker) aggregate(t types.Type) bool {
	named, ok := types.Unalias(t).(*types.Named)
	if !ok || !domainType(named) || placed(named.Obj().Pkg(), "vo") || !types.IsInterface(named) && len(c.values(named)) > 0 {
		return false
	}
	for method := range types.NewMethodSet(named).Methods() {
		if sig, ok := method.Type().(*types.Signature); ok && gives(sig, named) {
			return true
		}
	}
	scope := named.Obj().Pkg().Scope()
	for _, name := range scope.Names() {
		iface, ok := scope.Lookup(name).Type().Underlying().(*types.Interface)
		if !ok {
			continue
		}
		for m := range iface.Methods() {
			if persistence(m.Type()) && gives(m.Signature(), named) {
				return true
			}
		}
	}
	return false
}

// persistence は、context.Context を受ける、リポジトリの interface のメソッドかを見る。
func persistence(t types.Type) bool {
	sig, ok := t.(*types.Signature)
	return ok && sig.Params().Len() > 0 && types.TypeString(sig.Params().At(0).Type(), nil) == "context.Context"
}

// gives は、戻り値に、その型か、その型を項目に持つ struct があるかを見る。
func gives(sig *types.Signature, want types.Type) bool {
	for v := range sig.Results().Variables() {
		if types.Identical(v.Type(), want) {
			return true
		}
		if s, ok := v.Type().Underlying().(*types.Struct); ok {
			for f := range s.Fields() {
				if types.Identical(f.Type(), want) {
					return true
				}
			}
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
