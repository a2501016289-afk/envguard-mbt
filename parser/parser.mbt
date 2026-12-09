///|
/// EnvGuard-MBT parser package.
///
/// Parses a documented subset of dotenv syntax into entries plus
/// diagnostics. This package is pure text processing: it never reads
/// files, never touches the network, and never echoes secret values
/// in diagnostic messages.

///|
/// One `KEY=VALUE` entry, with its 1-based line number.
#derive(Eq, Debug)
pub(all) struct Entry {
  key : String
  value : String
  line : Int32
  quoted : Bool
}

///|
/// One finding. `severity` is "error", "warning" or "info".
/// `line` is 1-based; 0 means "not tied to a line" (e.g. missing key).
/// Messages must never contain a raw config value.
#derive(Eq, Debug)
pub(all) struct Diagnostic {
  code : String
  severity : String
  line : Int32
  key : String
  message : String
  suggestion : String
}

///|
/// Result of parsing one dotenv text.
#derive(Debug)
pub(all) struct ParseResult {
  entries : Array[Entry]
  diagnostics : Array[Diagnostic]
}

///|
fn chars_to_string(chars : Array[Char]) -> String {
  let sb = StringBuilder::StringBuilder()
  for c in chars {
    sb.write_char(c)
  }
  sb.to_string()
}

///|
fn is_space(c : Char) -> Bool {
  c == ' ' || c == '\t' || c == '\r'
}

///|
fn trim_chars(chars : Array[Char]) -> Array[Char] {
  let mut start = 0
  let mut end = chars.length()
  while start < end && is_space(chars[start]) {
    start += 1
  }
  while end > start && is_space(chars[end - 1]) {
    end -= 1
  }
  let out : Array[Char] = []
  for i in start..<end {
    out.push(chars[i])
  }
  out
}

///|
fn slice_chars(chars : Array[Char], start : Int32, end : Int32) -> Array[Char] {
  let out : Array[Char] = []
  let mut i = start
  while i < end && i < chars.length() {
    if i >= 0 {
      out.push(chars[i])
    }
    i += 1
  }
  out
}

///|
/// Split text into lines, tolerating CRLF and a missing final newline.
fn split_lines(text : String) -> Array[String] {
  let lines : Array[String] = []
  let mut current : Array[Char] = []
  for c in text.to_array() {
    if c == '\n' {
      lines.push(chars_to_string(current))
      current = []
    } else {
      current.push(c)
    }
  }
  lines.push(chars_to_string(current))
  lines
}

///|
/// A valid key matches `[A-Za-z_][A-Za-z0-9_]*`.
pub fn is_valid_key(key : String) -> Bool {
  let chars = key.to_array()
  if chars.length() == 0 {
    return false
  }
  let first = chars[0]
  if !(first.is_ascii_alphabetic() || first == '_') {
    return false
  }
  for i in 1..<chars.length() {
    let c = chars[i]
    if !(c.is_ascii_alphabetic() || c.is_ascii_digit() || c == '_') {
      return false
    }
  }
  true
}

///|
fn diag(
  code : String,
  severity : String,
  line : Int32,
  key : String,
  message : String,
  suggestion : String,
) -> Diagnostic {
  { code, severity, line, key, message, suggestion, }
}

///|
/// Parse the value part (everything after the first `=`).
/// Returns (value, quoted, diagnostics).
fn parse_value(
  raw : Array[Char],
  line_no : Int32,
  key : String,
) -> (String, Bool, Array[Diagnostic]) {
  let diagnostics : Array[Diagnostic] = []
  let trimmed = trim_chars(raw)
  if trimmed.length() == 0 {
    return ("", false, diagnostics)
  }
  let first = trimmed[0]
  if first == '"' || first == '\'' {
    let quote = first
    let value_chars : Array[Char] = []
    let mut i = 1
    let mut closed = false
    while i < trimmed.length() {
      let c = trimmed[i]
      if quote == '"' && c == '\\' && i + 1 < trimmed.length() {
        let next = trimmed[i + 1]
        if next == 'n' {
          value_chars.push('\n')
        } else if next == 't' {
          value_chars.push('\t')
        } else if next == '"' {
          value_chars.push('"')
        } else if next == '\\' {
          value_chars.push('\\')
        } else {
          value_chars.push(next)
        }
        i += 2
      } else if c == quote {
        closed = true
        i += 1
        break
      } else {
        value_chars.push(c)
        i += 1
      }
    }
    if !closed {
      diagnostics.push(
        diag(
          "ENV003", "error", line_no, key, "引号未闭合，值可能被截断",
          "补上闭合引号，或去掉引号改用无引号值",
        ),
      )
    } else {
      // After the closing quote only spaces and a comment may follow.
      let rest = trim_chars(slice_chars(trimmed, i, trimmed.length()))
      if rest.length() > 0 && rest[0] != '#' {
        diagnostics.push(
          diag(
            "ENV004", "warning", line_no, key, "闭合引号后还有多余字符，已忽略",
            "把注释写成 ` # ...`，或删除多余字符",
          ),
        )
      }
    }
    return (chars_to_string(value_chars), true, diagnostics)
  }
  // Unquoted value: an inline comment starts at " #".
  let mut end = trimmed.length()
  let mut i = 0
  while i + 1 < trimmed.length() {
    if trimmed[i] == ' ' && trimmed[i + 1] == '#' {
      end = i
      break
    }
    i += 1
  }
  let value = chars_to_string(trim_chars(slice_chars(trimmed, 0, end)))
  (value, false, diagnostics)
}

///|
/// Parse dotenv text. Bad lines produce diagnostics instead of
/// aborting the whole parse, so one mistake does not hide the rest.
pub fn parse(text : String) -> ParseResult {
  let entries : Array[Entry] = []
  let diagnostics : Array[Diagnostic] = []
  // Tolerate a UTF-8 BOM (common when .env is saved by Windows
  // editors); without this the first key would fail ENV002.
  let text_chars = text.to_array()
  let body = if text_chars.length() > 0 && text_chars[0] == '\u{feff}' {
    chars_to_string(slice_chars(text_chars, 1, text_chars.length()))
  } else {
    text
  }
  let lines = split_lines(body)
  for idx in 0..<lines.length() {
    let line_no = idx + 1
    let chars = trim_chars(lines[idx].to_array())
    if chars.length() == 0 {
      continue
    }
    if chars[0] == '#' {
      continue
    }
    // Optional `export ` prefix.
    let mut body = chars
    let export_word = "export".to_array()
    if chars.length() > 7 {
      let mut is_export = true
      for i in 0..<6 {
        if chars[i] != export_word[i] {
          is_export = false
        }
      }
      if is_export && is_space(chars[6]) {
        body = trim_chars(slice_chars(chars, 7, chars.length()))
      }
    }
    // Find the first '='.
    let mut eq = -1
    for i in 0..<body.length() {
      if body[i] == '=' && eq < 0 {
        eq = i
      }
    }
    if eq < 0 {
      diagnostics.push(
        diag(
          "ENV001", "error", line_no, "", "这一行没有 `=`，无法识别为配置项",
          "写成 KEY=VALUE，或用 # 注释掉这一行",
        ),
      )
      continue
    }
    let key = chars_to_string(trim_chars(slice_chars(body, 0, eq)))
    if !is_valid_key(key) {
      diagnostics.push(
        diag(
          "ENV002", "error", line_no, key, "键名不合法，只允许字母、数字和下划线，且不能以数字开头",
          "把键名改成大写字母加下划线的形式，例如 API_KEY",
        ),
      )
      continue
    }
    let (value, quoted, value_diags) = parse_value(
      slice_chars(body, eq + 1, body.length()),
      line_no,
      key,
    )
    for d in value_diags {
      diagnostics.push(d)
    }
    if value.contains("${") {
      diagnostics.push(
        diag(
          "ENV005", "warning", line_no, key, "值里包含 ${...} 变量展开，本工具不做展开，按字面值检查",
          "确认运行环境真的会展开它，或直接写最终值",
        ),
      )
    }
    entries.push({ key, value, line: line_no, quoted, })
  }
  { entries, diagnostics, }
}
