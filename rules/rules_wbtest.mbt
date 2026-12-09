///|
fn entry(key : String, value : String, line : Int32) -> @parser.Entry {
  { key, value, line, quoted: false, }
}

///|
fn codes(diags : Array[@parser.Diagnostic]) -> Array[String] {
  let out : Array[String] = []
  for d in diags {
    out.push(d.code)
  }
  out
}

///|
test "missing template key is ENV101" {
  let diags = check([], [entry("API_KEY", "your_api_key", 1)])
  @test.assert_eq(codes(diags), ["ENV101"])
  @test.assert_eq(diags[0].severity, "error")
}

///|
test "extra key is ENV102 warning" {
  let diags = check([entry("EXTRA", "1", 3)], [])
  @test.assert_eq(codes(diags), ["ENV102"])
  @test.assert_eq(diags[0].line, 3)
}

///|
test "duplicate key is ENV103 with first line" {
  let diags = check(
    [entry("APP_PORT", "8080", 2), entry("APP_PORT", "9090", 5)],
    [entry("APP_PORT", "8080", 1)],
  )
  @test.assert_eq(codes(diags), ["ENV103"])
  assert_true(diags[0].message.contains("2"))
}

///|
test "empty value is ENV104" {
  let diags = check([entry("DATABASE_URL", "", 1)], [
    entry("DATABASE_URL", "x", 1),
  ])
  @test.assert_eq(codes(diags), ["ENV104"])
}

///|
test "placeholder values are ENV105" {
  for v in ["changeme", "your_api_key", "TODO", "<your-token>", "your-key-here"] {
    let diags = check([entry("API_KEY", v, 1)], [entry("API_KEY", "x", 1)])
    @test.assert_eq(codes(diags), ["ENV105"])
  }
}

///|
test "short secret is ENV106" {
  let diags = check([entry("API_TOKEN", "abc123", 1)], [
    entry("API_TOKEN", "x", 1),
  ])
  @test.assert_eq(codes(diags), ["ENV106"])
  @test.assert_eq(diags[0].severity, "warning")
}

///|
test "set secret is ENV107 info and masked" {
  let secret = "fake-demo-secret-0123456789"
  let diags = check([entry("SESSION_SECRET", secret, 1)], [
    entry("SESSION_SECRET", "x", 1),
  ])
  @test.assert_eq(codes(diags), ["ENV107"])
  @test.assert_eq(diags[0].severity, "info")
  assert_false(diags[0].message.contains(secret))
  assert_false(diags[0].message.contains("fake-demo"))
}

///|
test "unquoted spaces are ENV108" {
  let diags = check([entry("APP_NAME", "demo app", 1)], [
    entry("APP_NAME", "x", 1),
  ])
  @test.assert_eq(codes(diags), ["ENV108"])
}

///|
test "lowercase key is ENV109" {
  let diags = check([entry("debug_flag", "true", 1)], [
    entry("debug_flag", "x", 1),
  ])
  @test.assert_eq(codes(diags), ["ENV109"])
}

///|
test "clean config produces no diagnostics" {
  let diags = check(
    [entry("APP_PORT", "8080", 1), entry("DEBUG", "false", 2)],
    [entry("APP_PORT", "8080", 1), entry("DEBUG", "false", 2)],
  )
  @test.assert_eq(diags.length(), 0)
}

///|
test "mask_value reveals nothing" {
  @test.assert_eq(mask_value(""), "(空)")
  let masked = mask_value("fake-secret-value")
  assert_false(masked.contains("fake"))
  assert_true(masked.contains("17"))
}

///|
test "is_secret_key" {
  assert_true(is_secret_key("API_KEY"))
  assert_true(is_secret_key("auth_token"))
  assert_true(is_secret_key("DB_PASSWORD"))
  assert_false(is_secret_key("APP_PORT"))
  assert_false(is_secret_key("DEBUG"))
}

///|
test "is_placeholder" {
  assert_true(is_placeholder("ChangeMe"))
  assert_true(is_placeholder("<insert here>"))
  assert_false(is_placeholder("fake-demo-key-0123456789abcdef"))
  assert_false(is_placeholder("8080"))
}
