///|
const TEMPLATE : String =
  #|APP_NAME=your_app_name
  #|API_KEY=your_api_key
  #|DEBUG=false
  #|

///|
const BROKEN : String =
  #|APP_NAME=demo app
  #|API_KEY=your_api_key
  #|EXTRA_FLAG=true
  #|broken line
  #|

///|
const FIXED : String =
  #|APP_NAME="demo app"
  #|API_KEY=fake-demo-key-0123456789abcdef
  #|DEBUG=false
  #|

///|
fn has_code(diags : Array[@parser.Diagnostic], code : String) -> Bool {
  for d in diags {
    if d.code == code {
      return true
    }
  }
  false
}

///|
test "audit broken example finds the expected problems" {
  let diags = audit(BROKEN, TEMPLATE)
  assert_false(passed(diags))
  assert_true(has_code(diags, "ENV001"))
  assert_true(has_code(diags, "ENV101"))
  assert_true(has_code(diags, "ENV102"))
  assert_true(has_code(diags, "ENV105"))
  assert_true(has_code(diags, "ENV108"))
}

///|
test "audit fixed example passes with only info" {
  let diags = audit(FIXED, TEMPLATE)
  assert_true(passed(diags))
  let (errors, warnings, infos) = count_by_severity(diags)
  @test.assert_eq(errors, 0)
  @test.assert_eq(warnings, 0)
  @test.assert_eq(infos, 1)
}

///|
test "text report is Chinese and shows codes" {
  let text = render_text(audit(BROKEN, TEMPLATE))
  assert_true(text.contains("配置体检报告"))
  assert_true(text.contains("ENV105"))
  assert_true(text.contains("检查未通过"))
}

///|
test "text report for clean input says passed" {
  let text = render_text([])
  assert_true(text.contains("检查通过"))
}

///|
test "json report structure" {
  let json = render_json(audit(BROKEN, TEMPLATE))
  assert_true(json.contains("\"passed\":false"))
  assert_true(json.contains("\"code\":\"ENV105\""))
  assert_true(json.contains("\"severity\":\"error\""))
  assert_true(json.contains("\"summary\""))
}

///|
test "json report for fixed example passes" {
  let json = render_json(audit(FIXED, TEMPLATE))
  assert_true(json.contains("\"passed\":true"))
}

///|
test "reports never leak secret values" {
  let secret = "fake-demo-key-0123456789abcdef"
  let diags = audit(FIXED, TEMPLATE)
  assert_false(render_text(diags).contains(secret))
  assert_false(render_json(diags).contains(secret))
}

///|
test "json_escape" {
  @test.assert_eq(json_escape("a\"b\\c\nd"), "a\\\"b\\\\c\\nd")
  @test.assert_eq(json_escape("中文"), "中文")
}

///|
test "template parse problems are reported" {
  let diags = audit("A=1\n", "broken template line\nA=x\n")
  assert_true(has_code(diags, "ENV001"))
  let mut found = false
  for d in diags {
    if d.message.contains("模板文件") {
      found = true
    }
  }
  assert_true(found)
}

///|
test "generate_template keeps keys, drops every value" {
  let env = "APP_NAME=demo\nAPI_KEY=fake-demo-key-0123456789\nAPP_NAME=again\nDEBUG=false\n"
  let tpl = generate_template(env)
  assert_true(tpl.contains("APP_NAME=<app_name>"))
  assert_true(tpl.contains("API_KEY=your_api_key_here"))
  assert_true(tpl.contains("DEBUG=<debug>"))
  assert_false(tpl.contains("fake-demo-key"))
  assert_false(tpl.contains("demo\n"))
  // Duplicate key appears once.
  let mut count = 0
  for line in tpl.split("\n") {
    if line.has_prefix("APP_NAME=") {
      count += 1
    }
  }
  @test.assert_eq(count, 1)
}

///|
test "generate_template output audits as placeholders" {
  let tpl = generate_template(FIXED)
  let diags = audit(FIXED, tpl)
  assert_true(passed(diags))
  assert_false(tpl.contains("fake-demo-key"))
}

///|
test "audit flags credential-shaped value under plain key" {
  let diags = audit("AUTH_VALUE=ghp_FAKEFAKEFAKEFAKE0000\n", "AUTH_VALUE=x\n")
  assert_true(has_code(diags, "ENV110"))
  assert_false(render_text(diags).contains("FAKE"))
  assert_false(render_json(diags).contains("FAKE"))
}
