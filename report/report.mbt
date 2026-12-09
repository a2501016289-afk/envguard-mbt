///|
/// EnvGuard-MBT report package.
///
/// Turns diagnostics into a human-readable Chinese text report or a
/// machine-readable JSON report, and provides the one-call `audit`
/// entry point that runs parser + rules together.

///|
/// Count diagnostics by severity: (errors, warnings, infos).
pub fn count_by_severity(
  diagnostics : Array[@parser.Diagnostic],
) -> (Int32, Int32, Int32) {
  let mut errors = 0
  let mut warnings = 0
  let mut infos = 0
  for d in diagnostics {
    if d.severity == "error" {
      errors += 1
    } else if d.severity == "warning" {
      warnings += 1
    } else {
      infos += 1
    }
  }
  (errors, warnings, infos)
}

///|
/// True when there is nothing that should block submission:
/// no errors and no warnings (info reminders are allowed).
pub fn passed(diagnostics : Array[@parser.Diagnostic]) -> Bool {
  let (errors, warnings, _) = count_by_severity(diagnostics)
  errors == 0 && warnings == 0
}

///|
fn severity_label(severity : String) -> String {
  if severity == "error" {
    "错误"
  } else if severity == "warning" {
    "警告"
  } else {
    "提示"
  }
}

///|
/// Human-readable Chinese report. Never contains raw config values
/// because diagnostics themselves never carry them.
pub fn render_text(diagnostics : Array[@parser.Diagnostic]) -> String {
  let sb = StringBuilder::StringBuilder()
  let (errors, warnings, infos) = count_by_severity(diagnostics)
  sb.write_string("EnvGuard-MBT 配置体检报告\n")
  sb.write_string(
    "错误 " +
    errors.to_string() +
    " · 警告 " +
    warnings.to_string() +
    " · 提示 " +
    infos.to_string() +
    "\n",
  )
  if diagnostics.length() == 0 {
    sb.write_string("✅ 检查通过：没有发现任何问题。\n")
    return sb.to_string()
  }
  for d in diagnostics {
    sb.write_string("[" + severity_label(d.severity) + "] " + d.code)
    if d.line > 0 {
      sb.write_string(" 第" + d.line.to_string() + "行")
    }
    if d.key != "" {
      sb.write_string(" " + d.key)
    }
    sb.write_string("：" + d.message + "\n")
    sb.write_string("    建议：" + d.suggestion + "\n")
  }
  if passed(diagnostics) {
    sb.write_string(
      "✅ 检查通过：只有提示项，没有错误和警告。\n",
    )
  } else {
    sb.write_string(
      "❌ 检查未通过：请先处理上面的错误和警告。\n",
    )
  }
  sb.to_string()
}

///|
/// Escape a string for inclusion in JSON output.
pub fn json_escape(s : String) -> String {
  let sb = StringBuilder::StringBuilder()
  for c in s.to_array() {
    if c == '"' {
      sb.write_string("\\\"")
    } else if c == '\\' {
      sb.write_string("\\\\")
    } else if c == '\n' {
      sb.write_string("\\n")
    } else if c == '\r' {
      sb.write_string("\\r")
    } else if c == '\t' {
      sb.write_string("\\t")
    } else if c.to_int() < 0x20 {
      sb.write_string("\\u00")
      let hex = "0123456789abcdef".to_array()
      sb.write_char(hex[c.to_int() / 16])
      sb.write_char(hex[c.to_int() % 16])
    } else {
      sb.write_char(c)
    }
  }
  sb.to_string()
}

///|
/// Machine-readable JSON report:
/// `{"passed":bool,"summary":{...},"diagnostics":[...]}`.
pub fn render_json(diagnostics : Array[@parser.Diagnostic]) -> String {
  let sb = StringBuilder::StringBuilder()
  let (errors, warnings, infos) = count_by_severity(diagnostics)
  sb.write_string("{\"passed\":")
  sb.write_string(if passed(diagnostics) { "true" } else { "false" })
  sb.write_string(",\"summary\":{\"errors\":")
  sb.write_string(errors.to_string())
  sb.write_string(",\"warnings\":")
  sb.write_string(warnings.to_string())
  sb.write_string(",\"infos\":")
  sb.write_string(infos.to_string())
  sb.write_string("},\"diagnostics\":[")
  for i in 0..<diagnostics.length() {
    let d = diagnostics[i]
    if i > 0 {
      sb.write_string(",")
    }
    sb.write_string("{\"code\":\"")
    sb.write_string(json_escape(d.code))
    sb.write_string("\",\"severity\":\"")
    sb.write_string(json_escape(d.severity))
    sb.write_string("\",\"line\":")
    sb.write_string(d.line.to_string())
    sb.write_string(",\"key\":\"")
    sb.write_string(json_escape(d.key))
    sb.write_string("\",\"message\":\"")
    sb.write_string(json_escape(d.message))
    sb.write_string("\",\"suggestion\":\"")
    sb.write_string(json_escape(d.suggestion))
    sb.write_string("\"}")
  }
  sb.write_string("]}")
  sb.to_string()
}

///|
/// Generate a shareable `.env.example` template from `.env` text:
/// keeps each key once (first occurrence, original order) and
/// replaces every value with a placeholder, so no real value --
/// secret or otherwise -- can leak into the template.
pub fn generate_template(env_text : String) -> String {
  let result = @parser.parse(env_text)
  let sb = StringBuilder::StringBuilder()
  sb.write_string(
    "# 由 EnvGuard-MBT 生成的脱敏模板：只保留键名，值请自行填写\n",
  )
  let seen : Array[String] = []
  for e in result.entries {
    let mut dup = false
    for k in seen {
      if k == e.key {
        dup = true
      }
    }
    if dup {
      continue
    }
    seen.push(e.key)
    sb.write_string(e.key)
    if @rules.is_secret_key(e.key) {
      sb.write_string("=your_" + e.key.to_lower() + "_here\n")
    } else {
      sb.write_string("=<" + e.key.to_lower() + ">\n")
    }
  }
  sb.to_string()
}

///|
/// One-call audit: parse `.env` text and `.env.example` text, then
/// run all rules. Parse diagnostics from both files are included
/// (template parse problems are prefixed in the message).
pub fn audit(
  env_text : String,
  template_text : String,
) -> Array[@parser.Diagnostic] {
  let env_result = @parser.parse(env_text)
  let template_result = @parser.parse(template_text)
  let out : Array[@parser.Diagnostic] = []
  for d in env_result.diagnostics {
    out.push(d)
  }
  for d in template_result.diagnostics {
    out.push({
      code: d.code,
      severity: d.severity,
      line: d.line,
      key: d.key,
      message: "（模板文件）" + d.message,
      suggestion: d.suggestion,
    })
  }
  for d in @rules.check(env_result.entries, template_result.entries) {
    out.push(d)
  }
  out
}
