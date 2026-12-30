// 両検査が使う Go 構文の読み取り。対象 repository のコードは実行しない。
package main

import (
	"bytes"
	"encoding/json"
	"fmt"
	"go/ast"
	"go/parser"
	"go/token"
	"os"
	"strconv"
	"strings"
	"unicode"
	"unicode/utf8"
)

type field struct {
	Line  int    `json:"line"`
	Value string `json:"value"`
}

type testCase struct {
	Line   int              `json:"line"`
	Fields map[string]field `json:"fields"`
}

type testFunction struct {
	Name  string     `json:"name"`
	Line  int        `json:"line"`
	Cases []testCase `json:"cases"`
}

type testFile struct {
	Package  string         `json:"package"`
	Tests    []testFunction `json:"tests"`
	Comments map[int]string `json:"comments"`
}

func readFile(path string) (testFile, error) {
	var result testFile
	source, err := os.ReadFile(path)
	if err != nil {
		return result, err
	}
	files := token.NewFileSet()
	file, err := parser.ParseFile(files, path, source, parser.ParseComments)
	if err != nil {
		return result, err
	}
	result.Package = file.Name.Name
	result.Comments = make(map[int]string)
	for _, group := range file.Comments {
		for _, comment := range group.List {
			pos := files.PositionFor(comment.Pos(), false)
			lineStart := pos.Offset - pos.Column + 1
			if strings.HasPrefix(comment.Text, "//") &&
				len(bytes.TrimSpace(source[lineStart:pos.Offset])) == 0 {
				result.Comments[pos.Line] = comment.Text
			}
		}
	}
	testingName := ""
	for _, imp := range file.Imports {
		if imp.Path.Value == `"testing"` || imp.Path.Value == "`testing`" {
			testingName = "testing"
			if imp.Name != nil {
				testingName = imp.Name.Name
			}
		}
	}
	for _, decl := range file.Decls {
		fn, ok := decl.(*ast.FuncDecl)
		if !ok || !isTest(fn, testingName) {
			continue
		}
		result.Tests = append(result.Tests, testFunction{
			Name:  fn.Name.Name,
			Line:  files.PositionFor(fn.Pos(), false).Line,
			Cases: testCases(files, fn),
		})
	}
	return result, nil
}

func isTest(fn *ast.FuncDecl, testingName string) bool {
	name := fn.Name.Name
	if fn.Recv != nil || fn.Body == nil || fn.Type.Results != nil || fn.Type.TypeParams != nil ||
		testingName == "" || !strings.HasPrefix(name, "Test") || name == "TestMain" {
		return false
	}
	first, _ := utf8.DecodeRuneInString(name[len("Test"):])
	if unicode.IsLower(first) || len(fn.Type.Params.List) != 1 {
		return false
	}
	arg := fn.Type.Params.List[0]
	pointer, ok := arg.Type.(*ast.StarExpr)
	if !ok || len(arg.Names) > 1 {
		return false
	}
	if testingName == "." {
		return isIdent(pointer.X, "T")
	}
	selector, ok := pointer.X.(*ast.SelectorExpr)
	return ok && selector.Sel.Name == "T" && isIdent(selector.X, testingName)
}

func isIdent(expr ast.Expr, name string) bool {
	ident, ok := expr.(*ast.Ident)
	return ok && ident.Name == name
}

func testCases(files *token.FileSet, fn *ast.FuncDecl) []testCase {
	params := fn.Type.Params.List[0].Names
	if len(params) == 0 || params[0].Obj == nil {
		return nil
	}
	var cases []testCase
	seen := make(map[*ast.CompositeLit]bool)
	ast.Inspect(fn.Body, func(node ast.Node) bool {
		switch node := node.(type) {
		case *ast.FuncLit:
			return false
		case *ast.RangeStmt:
			table := caseTableLiteral(node.X)
			if table == nil || seen[table] {
				return true
			}
			rows := tableRows(table)
			id := idField(rows)
			if runsCase(node, params[0].Obj, id) {
				cases = append(cases, readCases(files, rows, id)...)
				seen[table] = true
			}
		}
		return true
	})
	return cases
}

// range が直接使うリテラルか、変数を宣言したときのリテラルを読む。スライスと配列だけを表とみなす。
func caseTableLiteral(expr ast.Expr) *ast.CompositeLit {
	expr = ast.Unparen(expr)
	if variable, ok := expr.(*ast.Ident); ok && variable.Obj != nil {
		switch decl := variable.Obj.Decl.(type) {
		case *ast.AssignStmt:
			if len(decl.Lhs) == 1 && len(decl.Rhs) == 1 {
				expr = ast.Unparen(decl.Rhs[0])
			}
		case *ast.ValueSpec:
			if len(decl.Names) == 1 && len(decl.Values) == 1 {
				expr = ast.Unparen(decl.Values[0])
			}
		}
	}
	table, ok := expr.(*ast.CompositeLit)
	if !ok {
		return nil
	}
	if _, ok := table.Type.(*ast.ArrayType); !ok {
		return nil
	}
	return table
}

type tableRow struct {
	pos    token.Pos
	fields map[string]*ast.KeyValueExpr // 値が文字列リテラルの項目
}

// tableRows は、行の型が無名でも名前付きでも、行に書いた項目名から読む。
func tableRows(table *ast.CompositeLit) []tableRow {
	var rows []tableRow
	for _, element := range table.Elts {
		if indexed, ok := element.(*ast.KeyValueExpr); ok {
			element = indexed.Value
		}
		row := tableRow{pos: element.Pos(), fields: make(map[string]*ast.KeyValueExpr)}
		if pointer, ok := element.(*ast.UnaryExpr); ok {
			element = pointer.X
		}
		if literal, ok := element.(*ast.CompositeLit); ok {
			for _, entry := range literal.Elts {
				pair, ok := entry.(*ast.KeyValueExpr)
				if !ok {
					continue
				}
				key, ok := pair.Key.(*ast.Ident)
				if _, isText := text(pair.Value); ok && isText {
					row.fields[key.Name] = pair
				}
			}
		}
		rows = append(rows, row)
	}
	return rows
}

func text(expr ast.Expr) (string, bool) {
	literal, ok := expr.(*ast.BasicLit)
	if !ok || literal.Kind != token.STRING {
		return "", false
	}
	value, err := strconv.Unquote(literal.Value)
	return value, err == nil
}

// idField は、ID を持つ項目の名前を返す。id が無ければ、BDD の ID を値に持つただ一つの項目とする。
func idField(rows []tableRow) string {
	found := make(map[string]bool)
	for _, row := range rows {
		if row.fields["id"] != nil {
			return "id"
		}
		for key, pair := range row.fields {
			value, _ := text(pair.Value)
			if key != "name" && key != "description" && strings.HasPrefix(strings.TrimPrefix(value, "["), "BDD-") {
				found[key] = true
			}
		}
	}
	if len(found) == 1 {
		for key := range found {
			return key
		}
	}
	return "id"
}

// runsCase は、行の ID か name を名前にしてサブテストを走らせるかを見る。
func runsCase(loop *ast.RangeStmt, test *ast.Object, id string) bool {
	row := caseRow{table: loop.X, variables: make(map[*ast.Object]bool)}
	if value, ok := loop.Value.(*ast.Ident); ok && value.Obj != nil {
		row.variables[value.Obj] = true
	}
	if index, ok := loop.Key.(*ast.Ident); ok {
		row.index = index.Obj
	}
	found := false
	ast.Inspect(loop.Body, func(node ast.Node) bool {
		if _, nested := node.(*ast.FuncLit); nested || found {
			return false
		}
		switch node := node.(type) {
		case *ast.AssignStmt: // tt := tests[i] と tt := tt
			if len(node.Lhs) == 1 && len(node.Rhs) == 1 && node.Tok == token.DEFINE && row.is(node.Rhs[0]) {
				if name, ok := node.Lhs[0].(*ast.Ident); ok && name.Obj != nil {
					row.variables[name.Obj] = true
				}
			}
		case *ast.CallExpr:
			method, ok := node.Fun.(*ast.SelectorExpr)
			if ok && len(node.Args) == 2 && method.Sel.Name == "Run" && refersTo(method.X, test) {
				found = row.names(node.Args[0], id)
			}
		}
		return !found
	})
	return found
}

// caseRow は、ループの本体で一つの行を指す式を見分ける。
type caseRow struct {
	table     ast.Expr
	index     *ast.Object
	variables map[*ast.Object]bool
}

func (r caseRow) is(expr ast.Expr) bool {
	expr = ast.Unparen(expr)
	if pointer, ok := expr.(*ast.UnaryExpr); ok && pointer.Op == token.AND {
		expr = ast.Unparen(pointer.X)
	}
	switch expr := expr.(type) {
	case *ast.Ident:
		return expr.Obj != nil && r.variables[expr.Obj]
	case *ast.IndexExpr:
		table, ok := ast.Unparen(r.table).(*ast.Ident)
		return ok && table.Obj != nil && r.index != nil && refersTo(expr.X, table.Obj) && refersTo(expr.Index, r.index)
	}
	return false
}

func (r caseRow) names(name ast.Expr, id string) bool {
	found := false
	ast.Inspect(name, func(node ast.Node) bool {
		if _, nested := node.(*ast.FuncLit); nested {
			return false
		}
		if field, ok := node.(*ast.SelectorExpr); ok && r.is(field.X) {
			found = found || field.Sel.Name == id || field.Sel.Name == "name"
		}
		return !found
	})
	return found
}

func refersTo(expr ast.Expr, object *ast.Object) bool {
	ident, ok := ast.Unparen(expr).(*ast.Ident)
	return ok && ident.Obj == object
}

func readCases(files *token.FileSet, rows []tableRow, id string) []testCase {
	var cases []testCase
	for _, row := range rows {
		c := testCase{Line: files.PositionFor(row.pos, false).Line, Fields: make(map[string]field)}
		for key, source := range map[string]string{"id": id, "name": "name", "description": "description"} {
			pair := row.fields[source]
			if pair == nil {
				continue
			}
			value, _ := text(pair.Value)
			if inner, ok := strings.CutPrefix(value, "["); ok && key == "id" {
				value = strings.TrimSuffix(inner, "]")
			}
			c.Fields[key] = field{Line: files.PositionFor(pair.Pos(), false).Line, Value: value}
		}
		cases = append(cases, c)
	}
	return cases
}

func run() error {
	var paths []string
	if err := json.NewDecoder(os.Stdin).Decode(&paths); err != nil {
		return err
	}
	results := make([]testFile, 0, len(paths))
	for _, path := range paths {
		file, err := readFile(path)
		if err != nil {
			return err
		}
		results = append(results, file)
	}
	return json.NewEncoder(os.Stdout).Encode(results)
}

func main() {
	if err := run(); err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
}
