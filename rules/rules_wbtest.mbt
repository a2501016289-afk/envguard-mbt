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

///|
test "secret-looking value under plain key is ENV110 and masked" {
  // Obviously fictional values: only the prefix shape is real.
  for
    v in [
      "sk-FAKEFAKEFAKEFAKE0000", "ghp_FAKEFAKEFAKEFAKE0000", "github_pat_FAKEFAKEFAKE0000",
      "AKIAFAKEFAKEFAKE0000", "xoxb-FAKEFAKEFAKE0000", "glpat-FAKEFAKEFAKE0000",
    ] {
    let diags = check([entry("AUTH_VALUE", v, 2)], [entry("AUTH_VALUE", "x", 1)])
    @test.assert_eq(codes(diags), ["ENV110"])
    @test.assert_eq(diags[0].severity, "warning")
    assert_false(diags[0].message.contains(v))
    assert_false(diags[0].message.contains("FAKE"))
  }
}

///|
test "PEM private key value is ENV110" {
  let v = "-----BEGIN FAKE PRIVATE KEY-----"
  let diags = check([entry("CERT_DATA", v, 1)], [entry("CERT_DATA", "x", 1)])
  assert_true(codes(diags).contains("ENV110"))
  assert_false(diags[0].message.contains("BEGIN"))
}

///|
test "secret_value_kind rejects lookalikes" {
  assert_true(secret_value_kind("sk-short") is None)
  assert_true(secret_value_kind("sk- has spaces in it here") is None)
  assert_true(secret_value_kind("AKIA123") is None)
  assert_true(secret_value_kind("hello-world-this-is-fine") is None)
  assert_true(secret_value_kind("ghp_FAKEFAKEFAKEFAKE0000") is Some(_))
}

///|
test "ENV110 replaces ENV107 for credential-shaped secret" {
  let diags = check([entry("API_KEY", "sk-FAKEFAKEFAKEFAKE0000", 1)], [
    entry("API_KEY", "x", 1),
  ])
  @test.assert_eq(codes(diags), ["ENV110"])
}

///|
test "template containing real credential is ENV111 error and masked" {
  let v = "ghp_FAKEFAKEFAKEFAKE0000"
  let diags = check([entry("PLAIN_VALUE", "hello-world", 1)], [
    entry("PLAIN_VALUE", v, 3),
  ])
  @test.assert_eq(codes(diags), ["ENV111"])
  @test.assert_eq(diags[0].severity, "error")
  @test.assert_eq(diags[0].line, 3)
  assert_false(diags[0].message.contains(v))
  assert_false(diags[0].message.contains("FAKE"))
}

///|
test "template with placeholder values has no ENV111" {
  let diags = check([entry("API_KEY", "fake-demo-key-0123456789", 1)], [
    entry("API_KEY", "your_api_key", 1),
  ])
  assert_false(codes(diags).contains("ENV111"))
}

///|
test "template connection string with password is ENV111" {
  let diags = check([entry("DATABASE_URL", "postgres://localhost/db", 1)], [
    entry("DATABASE_URL", "postgres://app:FAKEpass1234@db.internal/app", 1),
  ])
  @test.assert_eq(codes(diags), ["ENV111"])
  assert_false(diags[0].message.contains("FAKEpass"))
  assert_false(diags[0].message.contains("db.internal"))
}

///|
test "repeated extra key reports ENV102 once, ENV103 for repeat" {
  let diags = check(
    [entry("EXTRA", "1", 1), entry("EXTRA", "2", 2), entry("EXTRA", "3", 3)],
    [],
  )
  let mut env102 = 0
  let mut env103 = 0
  for d in diags {
    if d.code == "ENV102" {
      env102 += 1
    }
    if d.code == "ENV103" {
      env103 += 1
    }
  }
  @test.assert_eq(env102, 1)
  @test.assert_eq(env103, 2)
}

///|
test "is_secret_key new keywords match whole segments" {
  assert_true(is_secret_key("AUTH_TOKEN"))
  assert_true(is_secret_key("JWT_SECRET"))
  assert_true(is_secret_key("SESSION_COOKIE"))
  assert_true(is_secret_key("TLS_CERT"))
  assert_true(is_secret_key("SIGNING_KEY"))
  assert_true(is_secret_key("WEBHOOK_URL"))
  assert_true(is_secret_key("DATABASE_DSN"))
  assert_true(is_secret_key("AUTH"))
}

///|
test "is_secret_key short keywords do not match inside words" {
  assert_false(is_secret_key("AUTHOR"))
  assert_false(is_secret_key("AUTHOR_NAME"))
  assert_false(is_secret_key("MONKEY"))
  assert_false(is_secret_key("CERTIFICATE_URL"))
}

///|
test "connection string plaintext password is ENV110 and masked" {
  let v = "postgres://app:FAKEpass1234@db.internal:5432/app"
  let diags = check([entry("DATABASE_URL", v, 1)], [
    entry("DATABASE_URL", "x", 1),
  ])
  @test.assert_eq(codes(diags), ["ENV110"])
  assert_false(diags[0].message.contains("FAKEpass"))
  assert_false(diags[0].message.contains("db.internal"))
}

///|
test "connection string placeholder password is not ENV110" {
  assert_true(
    secret_value_kind("postgres://app:changeme@localhost/app") is None,
  )
  assert_true(
    secret_value_kind("postgres://app:your_password@localhost/app") is None,
  )
  assert_true(secret_value_kind("postgres://localhost:5432/app") is None)
  assert_true(secret_value_kind("https://example.com:8080/path") is None)
}

///|
test "ASIA temporary AWS key is ENV110" {
  let diags = check([entry("CLOUD_ID", "ASIAFAKEFAKEFAKE0000", 1)], [
    entry("CLOUD_ID", "x", 1),
  ])
  @test.assert_eq(codes(diags), ["ENV110"])
}

///|
test "gho_ token is ENV110" {
  let diags = check([entry("PLAIN", "gho_FAKEFAKEFAKEFAKE0000", 1)], [
    entry("PLAIN", "x", 1),
  ])
  @test.assert_eq(codes(diags), ["ENV110"])
}
