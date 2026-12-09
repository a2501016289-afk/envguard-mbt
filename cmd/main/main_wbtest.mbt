///|
test "parse_args no args is demo" {
  let a = parse_args([])
  @test.assert_eq(a.kind, "demo")
  assert_false(a.fixed)
  assert_false(a.json)
}

///|
test "parse_args check defaults" {
  let a = parse_args(["check"])
  @test.assert_eq(a.kind, "check")
  @test.assert_eq(a.env_path, ".env")
  @test.assert_eq(a.template_path, ".env.example")
}

///|
test "parse_args check paths and flags" {
  let a = parse_args([
    "check", "examples/broken.env", "examples/.env.example", "--json", "--allow-warnings",
  ])
  @test.assert_eq(a.kind, "check")
  @test.assert_eq(a.env_path, "examples/broken.env")
  @test.assert_eq(a.template_path, "examples/.env.example")
  assert_true(a.json)
  assert_true(a.allow_warnings)
}

///|
test "parse_args check single path defaults template" {
  let a = parse_args(["check", "prod.env"])
  @test.assert_eq(a.env_path, "prod.env")
  @test.assert_eq(a.template_path, ".env.example")
}

///|
test "parse_args gen-example" {
  let a = parse_args(["gen-example", ".env"])
  @test.assert_eq(a.kind, "gen-example")
  @test.assert_eq(a.env_path, ".env")
}

///|
test "parse_args gen-example requires path" {
  @test.assert_eq(parse_args(["gen-example"]).kind, "error")
}

///|
test "parse_args demo fixed json" {
  let a = parse_args(["demo", "--fixed", "--json"])
  @test.assert_eq(a.kind, "demo")
  assert_true(a.fixed)
  assert_true(a.json)
}

///|
test "parse_args help" {
  @test.assert_eq(parse_args(["--help"]).kind, "help")
  @test.assert_eq(parse_args(["-h"]).kind, "help")
}

///|
test "parse_args legacy two paths" {
  let a = parse_args([".env", ".env.example", "--json"])
  @test.assert_eq(a.kind, "check")
  @test.assert_eq(a.env_path, ".env")
  assert_true(a.json)
}

///|
test "parse_args legacy gen-template" {
  let a = parse_args(["--gen-template", ".env"])
  @test.assert_eq(a.kind, "gen-example")
  @test.assert_eq(a.env_path, ".env")
  // Legacy no-path form prints the built-in demo template.
  @test.assert_eq(parse_args(["--gen-template"]).kind, "gen-example")
}

///|
test "parse_args legacy fixed demo" {
  let a = parse_args(["--fixed"])
  @test.assert_eq(a.kind, "demo")
  assert_true(a.fixed)
}

///|
test "parse_args rejects unknown flag" {
  @test.assert_eq(parse_args(["check", "--bogus"]).kind, "error")
  @test.assert_eq(parse_args(["--bogus"]).kind, "error")
}

///|
test "parse_args rejects too many paths" {
  @test.assert_eq(parse_args(["check", "a", "b", "c"]).kind, "error")
  @test.assert_eq(parse_args(["a", "b", "c"]).kind, "error")
}

///|
test "parse_args rejects conflicting forms" {
  @test.assert_eq(parse_args(["check", "--fixed"]).kind, "error")
  @test.assert_eq(parse_args(["demo", ".env"]).kind, "error")
  @test.assert_eq(parse_args(["gen-example", ".env", "--json"]).kind, "error")
  @test.assert_eq(parse_args([".env", "--fixed"]).kind, "error")
}
