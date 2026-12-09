///|
fn codes(result : ParseResult) -> Array[String] {
  let out : Array[String] = []
  for d in result.diagnostics {
    out.push(d.code)
  }
  out
}

///|
test "parse simple entry" {
  let r = parse("APP_PORT=8080\n")
  @test.assert_eq(r.entries.length(), 1)
  @test.assert_eq(r.entries[0].key, "APP_PORT")
  @test.assert_eq(r.entries[0].value, "8080")
  @test.assert_eq(r.entries[0].line, 1)
  @test.assert_eq(r.diagnostics.length(), 0)
}

///|
test "skip blank lines and comments" {
  let r = parse("# comment\n\n  \nA=1\n# B=2\n")
  @test.assert_eq(r.entries.length(), 1)
  @test.assert_eq(r.entries[0].line, 4)
}

///|
test "export prefix" {
  let r = parse("export API_KEY=fake-value\n")
  @test.assert_eq(r.entries[0].key, "API_KEY")
  @test.assert_eq(r.entries[0].value, "fake-value")
}

///|
test "spaces around equals" {
  let r = parse("  APP_NAME = demo  \n")
  @test.assert_eq(r.entries[0].key, "APP_NAME")
  @test.assert_eq(r.entries[0].value, "demo")
}

///|
test "double quoted value keeps spaces and hash" {
  let r = parse("APP_NAME=\"demo app #1\"\n")
  @test.assert_eq(r.entries[0].value, "demo app #1")
  assert_true(r.entries[0].quoted)
}

///|
test "single quoted value is literal" {
  let r = parse("A='a\\nb'\n")
  @test.assert_eq(r.entries[0].value, "a\\nb")
}

///|
test "double quoted escapes" {
  let r = parse("A=\"a\\tb\\\"c\"\n")
  @test.assert_eq(r.entries[0].value, "a\tb\"c")
}

///|
test "inline comment stripped for unquoted value" {
  let r = parse("APP_PORT=8080 # local dev\n")
  @test.assert_eq(r.entries[0].value, "8080")
}

///|
test "hash without space kept in unquoted value" {
  let r = parse("COLOR=#ff0000\n")
  @test.assert_eq(r.entries[0].value, "#ff0000")
}

///|
test "value may contain equals signs" {
  let r = parse("DATABASE_URL=postgres://h/db?ssl=true\n")
  @test.assert_eq(r.entries[0].value, "postgres://h/db?ssl=true")
}

///|
test "empty value parses as empty string" {
  let r = parse("A=\n")
  @test.assert_eq(r.entries[0].value, "")
  @test.assert_eq(r.diagnostics.length(), 0)
}

///|
test "line without equals is ENV001 and parsing continues" {
  let r = parse("broken line\nA=1\n")
  @test.assert_eq(codes(r), ["ENV001"])
  @test.assert_eq(r.diagnostics[0].line, 1)
  @test.assert_eq(r.entries.length(), 1)
}

///|
test "invalid key is ENV002" {
  let r = parse("1BAD=value\nBAD-KEY=value\n")
  @test.assert_eq(codes(r), ["ENV002", "ENV002"])
  @test.assert_eq(r.entries.length(), 0)
}

///|
test "unclosed quote is ENV003 but entry kept" {
  let r = parse("A=\"unterminated\n")
  @test.assert_eq(codes(r), ["ENV003"])
  @test.assert_eq(r.entries[0].value, "unterminated")
}

///|
test "trailing chars after quote is ENV004" {
  let r = parse("A=\"ok\" junk\n")
  @test.assert_eq(codes(r), ["ENV004"])
  @test.assert_eq(r.entries[0].value, "ok")
}

///|
test "comment after quoted value is fine" {
  let r = parse("A=\"ok\" # comment\n")
  @test.assert_eq(r.diagnostics.length(), 0)
}

///|
test "variable expansion is ENV005 warning" {
  let r = parse("A=${OTHER}/path\n")
  @test.assert_eq(codes(r), ["ENV005"])
  @test.assert_eq(r.diagnostics[0].severity, "warning")
}

///|
test "CRLF line endings" {
  let r = parse("A=1\r\nB=2\r\n")
  @test.assert_eq(r.entries.length(), 2)
  @test.assert_eq(r.entries[1].value, "2")
}

///|
test "no trailing newline" {
  let r = parse("A=1")
  @test.assert_eq(r.entries.length(), 1)
}

///|
test "is_valid_key" {
  assert_true(is_valid_key("API_KEY2"))
  assert_true(is_valid_key("_PRIVATE"))
  assert_false(is_valid_key(""))
  assert_false(is_valid_key("2KEY"))
  assert_false(is_valid_key("MY-KEY"))
  assert_false(is_valid_key("MY KEY"))
}

///|
test "diagnostics never echo the raw value" {
  let r = parse("API_KEY=\"fake-secret-value-123456\n")
  for d in r.diagnostics {
    assert_false(d.message.contains("fake-secret"))
    assert_false(d.suggestion.contains("fake-secret"))
  }
}

///|
test "UTF-8 BOM before first key is stripped" {
  let r = parse("\u{feff}APP_PORT=8080\nDEBUG=false\n")
  @test.assert_eq(r.entries.length(), 2)
  @test.assert_eq(r.entries[0].key, "APP_PORT")
  @test.assert_eq(r.diagnostics.length(), 0)
}

///|
test "UTF-8 BOM before comment is stripped" {
  let r = parse("\u{feff}# comment\nA=1\n")
  @test.assert_eq(r.entries.length(), 1)
  @test.assert_eq(r.diagnostics.length(), 0)
}

///|
test "empty file parses to nothing" {
  let r = parse("")
  @test.assert_eq(r.entries.length(), 0)
  @test.assert_eq(r.diagnostics.length(), 0)
}

///|
test "comment-only file parses to nothing" {
  let r = parse("# only\n# comments\n\n")
  @test.assert_eq(r.entries.length(), 0)
  @test.assert_eq(r.diagnostics.length(), 0)
}
