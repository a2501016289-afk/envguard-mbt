///|
/// EnvGuard-MBT rules package.
///
/// Compares parsed `.env` entries against `.env.example` template
/// entries and checks values for common mistakes. Pure functions:
/// entries in, diagnostics out. Diagnostic messages never contain
/// a raw config value; secret-like values are only described by
/// their masked form and length.

///|
/// Mask a value so a report can mention it without leaking it.
/// Reveals no characters of the original value.
pub fn mask_value(value : String) -> String {
  let len = value.to_array().length()
  if len == 0 {
    "(空)"
  } else {
    "********（长度 " + len.to_string() + "）"
  }
}

///|
/// Heuristic: does this key name look like it holds a secret?
/// Matching is per underscore-separated segment so short keywords
/// do not fire inside unrelated words: AUTH_TOKEN and JWT_SECRET
/// match, AUTHOR and MONKEY do not. Longer keywords may appear
/// inside a segment (e.g. APITOKEN), short ones must be a whole
/// segment (optionally pluralised).
pub fn is_secret_key(key : String) -> Bool {
  let exact = [
    "KEY", "AUTH", "JWT", "CERT", "DSN", "TOKEN", "SECRET", "PASSWORD", "PASSWD",
    "PRIVATE", "CREDENTIAL", "COOKIE", "SIGNING", "WEBHOOK",
  ]
  let contained = [
    "TOKEN", "SECRET", "PASSWORD", "PASSWD", "PRIVATE", "CREDENTIAL", "COOKIE", "SIGNING",
    "WEBHOOK",
  ]
  for segment in key.to_upper().split("_") {
    for keyword in exact {
      if segment == keyword || segment == keyword + "S" {
        return true
      }
    }
    for keyword in contained {
      if segment.contains(keyword) {
        return true
      }
    }
  }
  false
}

///|
/// Heuristic: is this value an obvious placeholder left over from
/// copying `.env.example`?
pub fn is_placeholder(value : String) -> Bool {
  let lower = value.to_lower()
  let exact = [
    "changeme", "change-me", "change_me", "todo", "placeholder", "your_api_key",
    "your-api-key", "your_key_here", "xxx", "xxxx", "example", "sample", "test123",
    "123456", "password", "secret", "none", "null", "undefined",
  ]
  for p in exact {
    if lower == p {
      return true
    }
  }
  if lower.contains("your_") || lower.contains("your-") {
    return true
  }
  if lower.contains("placeholder") || lower.contains("changeme") {
    return true
  }
  let chars = value.to_array()
  if chars.length() >= 2 && chars[0] == '<' && chars[chars.length() - 1] == '>' {
    return true
  }
  false
}

///|
fn starts_with(value : String, prefix : String) -> Bool {
  let v = value.to_array()
  let p = prefix.to_array()
  if v.length() < p.length() {
    return false
  }
  for i in 0..<p.length() {
    if v[i] != p[i] {
      return false
    }
  }
  true
}

///|
fn suffix_is_token_like(value : String, prefix_len : Int32) -> Bool {
  let chars = value.to_array()
  if chars.length() - prefix_len < 10 {
    return false
  }
  for i in prefix_len..<chars.length() {
    let c = chars[i]
    if !(c.is_ascii_alphabetic() ||
      c.is_ascii_digit() ||
      c == '-' ||
      c == '_' ||
      c == '.') {
      return false
    }
  }
  true
}

///|
fn index_of_substring(value : String, needle : String) -> Int32 {
  let v = value.to_array()
  let n = needle.to_array()
  if n.length() == 0 || v.length() < n.length() {
    return -1
  }
  for i in 0..<=(v.length() - n.length()) {
    let mut matched = true
    for j in 0..<n.length() {
      if v[i + j] != n[j] {
        matched = false
      }
    }
    if matched {
      return i
    }
  }
  -1
}

///|
/// Detect a connection string with a plaintext password, e.g.
/// `postgres://user:realpassword@host/db`. Placeholder passwords
/// (changeme, your_password, <...>) do not count.
fn has_connection_password(value : String) -> Bool {
  let scheme_end = index_of_substring(value, "://")
  if scheme_end < 0 {
    return false
  }
  let chars = value.to_array()
  // Authority runs until the first path/query/fragment delimiter.
  let mut authority_end = chars.length()
  for i in (scheme_end + 3)..<chars.length() {
    let c = chars[i]
    if (c == '/' || c == '?' || c == '#') && authority_end == chars.length() {
      authority_end = i
    }
  }
  // Userinfo is everything before the last '@' in the authority.
  let mut at = -1
  for i in (scheme_end + 3)..<authority_end {
    if chars[i] == '@' {
      at = i
    }
  }
  if at < 0 {
    return false
  }
  let mut colon = -1
  for i in (scheme_end + 3)..<at {
    if chars[i] == ':' && colon < 0 {
      colon = i
    }
  }
  if colon < 0 || colon + 1 >= at {
    return false
  }
  let password_chars : Array[Char] = []
  for i in (colon + 1)..<at {
    password_chars.push(chars[i])
  }
  let sb = StringBuilder::StringBuilder()
  for c in password_chars {
    sb.write_char(c)
  }
  let password = sb.to_string()
  !is_placeholder(password) && password.to_array().length() >= 4
}

///|
/// Recognise values that look like real credentials by their format,
/// regardless of the key name. Returns a human-readable credential
/// kind, or None. Only well-known provider prefixes are matched and
/// the remainder must look token-like, to keep false positives low.
/// The value itself is never included in any diagnostic.
pub fn secret_value_kind(value : String) -> String? {
  let prefixes : Array[(String, String)] = [
    ("sk-proj-", "OpenAI 风格 API 密钥"),
    ("sk-ant-", "Anthropic 风格 API 密钥"),
    ("sk-", "sk- 前缀 API 密钥"),
    ("ghp_", "GitHub 个人访问令牌"),
    ("gho_", "GitHub OAuth 令牌"),
    ("ghu_", "GitHub 用户令牌"),
    ("ghs_", "GitHub 服务端令牌"),
    ("ghr_", "GitHub 刷新令牌"),
    ("github_pat_", "GitHub 细粒度令牌"),
    ("glpat-", "GitLab 个人访问令牌"),
    ("xoxb-", "Slack 机器人令牌"),
    ("xoxp-", "Slack 用户令牌"),
    ("AIza", "Google API 密钥"),
    ("npm_", "npm 访问令牌"),
  ]
  for (prefix, kind) in prefixes {
    if starts_with(value, prefix) &&
      suffix_is_token_like(value, prefix.to_array().length()) {
      return Some(kind)
    }
  }
  // AWS access key id: AKIA (long-term) or ASIA (temporary)
  // followed by 16 upper-case/digit chars.
  let chars = value.to_array()
  if chars.length() == 20 &&
    (starts_with(value, "AKIA") || starts_with(value, "ASIA")) {
    let mut ok = true
    for i in 4..<20 {
      let c = chars[i]
      if !(c.is_ascii_digit() || (c >= 'A' && c <= 'Z')) {
        ok = false
      }
    }
    if ok {
      return Some("AWS 访问密钥 ID")
    }
  }
  if starts_with(value, "-----BEGIN") && value.contains("PRIVATE KEY-----") {
    return Some("PEM 私钥")
  }
  if has_connection_password(value) {
    return Some("连接串明文密码")
  }
  None
}

///|
/// True when a value is a plain-http URL to a non-local host.
/// Credentials or tokens sent to such an endpoint travel in
/// clear text. Local development hosts are exempt.
pub fn is_insecure_http_url(value : String) -> Bool {
  let lower = value.to_lower()
  if !starts_with(lower, "http://") {
    return false
  }
  let rest = lower.to_array()
  // Host runs from after "http://" to the first delimiter.
  let sb = StringBuilder::StringBuilder()
  for i in 7..<rest.length() {
    let c = rest[i]
    if c == '/' || c == '?' || c == '#' {
      break
    }
    sb.write_char(c)
  }
  let authority = sb.to_string()
  // Strip userinfo and port for the local-host comparison.
  let mut host = authority
  let at = index_of_substring(authority, "@")
  if at >= 0 {
    let chars = authority.to_array()
    let hb = StringBuilder::StringBuilder()
    for i in (at + 1)..<chars.length() {
      hb.write_char(chars[i])
    }
    host = hb.to_string()
  }
  let colon = index_of_substring(host, ":")
  if colon >= 0 && !starts_with(host, "[") {
    let chars = host.to_array()
    let hb = StringBuilder::StringBuilder()
    for i in 0..<colon {
      hb.write_char(chars[i])
    }
    host = hb.to_string()
  }
  !(host == "localhost" ||
  host == "127.0.0.1" ||
  host == "0.0.0.0" ||
  host == "[::1]" ||
  host == "::1" ||
  (
    index_of_substring(host, ".local") >= 0 &&
    host.to_array().length() == index_of_substring(host, ".local") + 6
  ))
}

///|
fn diag(
  code : String,
  severity : String,
  line : Int32,
  key : String,
  message : String,
  suggestion : String,
) -> @parser.Diagnostic {
  { code, severity, line, key, message, suggestion, }
}

///|
fn find_entry(entries : Array[@parser.Entry], key : String) -> @parser.Entry? {
  for e in entries {
    if e.key == key {
      return Some(e)
    }
  }
  None
}

///|
/// Run all checks. `env_entries` come from `.env`,
/// `template_entries` from `.env.example`.
pub fn check(
  env_entries : Array[@parser.Entry],
  template_entries : Array[@parser.Entry],
) -> Array[@parser.Diagnostic] {
  let out : Array[@parser.Diagnostic] = []

  // ENV111: the template itself contains a credential-shaped
  // value. .env.example is meant to be committed, so a real
  // secret pasted into it leaks to everyone with repo access.
  for t in template_entries {
    match secret_value_kind(t.value) {
      Some(kind) =>
        out.push(
          diag(
            "ENV111",
            "error",
            t.line,
            t.key,
            "模板文件里疑似包含真实凭据（" +
            kind +
            "）" +
            mask_value(t.value),
            "立刻把模板里的值换成占位符；如果已经提交到仓库，按已泄露处理并轮换该凭据",
          ),
        )
      None => ()
    }
  }

  // ENV101: key declared in the template but missing in .env.
  for t in template_entries {
    match find_entry(env_entries, t.key) {
      Some(_) => ()
      None =>
        out.push(
          diag(
            "ENV101",
            "error",
            0,
            t.key,
            "模板里有这个键，但 .env 里缺失",
            "在 .env 里补上 " +
            t.key +
            " 这一行，值不要照抄模板占位符",
          ),
        )
    }
  }

  // ENV102: key present in .env but not declared in the template.
  // Report each extra key once; repeats are ENV103's job.
  let reported_extra : Array[String] = []
  for e in env_entries {
    let mut already = false
    for k in reported_extra {
      if k == e.key {
        already = true
      }
    }
    if already {
      continue
    }
    match find_entry(template_entries, e.key) {
      Some(_) => ()
      None => {
        reported_extra.push(e.key)
        out.push(
          diag(
            "ENV102",
            "warning",
            e.line,
            e.key,
            ".env 里有这个键，但模板里没有声明",
            "如果这是必需配置，把它加进 .env.example（只写占位符）；否则删掉",
          ),
        )
      }
    }
  }

  // Per-entry checks, including duplicates.
  for i in 0..<env_entries.length() {
    let e = env_entries[i]

    // ENV103: duplicate key (later definitions usually win silently).
    let mut first_line = -1
    for j in 0..<i {
      if env_entries[j].key == e.key && first_line < 0 {
        first_line = env_entries[j].line
      }
    }
    if first_line >= 0 {
      out.push(
        diag(
          "ENV103",
          "error",
          e.line,
          e.key,
          "键重复定义，第一次出现在第 " +
          first_line.to_string() +
          " 行",
          "只保留一行，删掉过期的那条",
        ),
      )
    }

    let value_len = e.value.to_array().length()
    if value_len == 0 {
      // ENV104: empty value.
      out.push(
        diag(
          "ENV104",
          "error",
          e.line,
          e.key,
          "值为空",
          "填上真实值；如果允许为空，在模板注释里写清原因",
        ),
      )
    } else if is_placeholder(e.value) {
      // ENV105: placeholder value copied from the template.
      out.push(
        diag(
          "ENV105",
          "error",
          e.line,
          e.key,
          "值看起来还是占位符 " + mask_value(e.value),
          "换成真实值，不要把模板占位符带到运行环境",
        ),
      )
    } else if secret_value_kind(e.value) is Some(kind) {
      // ENV110: value format looks like a real credential, even if
      // the key name gives nothing away. Masked, never echoed.
      out.push(
        diag(
          "ENV110",
          "warning",
          e.line,
          e.key,
          "值看起来像真实凭据（" + kind + "）" + mask_value(e.value),
          "确认这是有意放在 .env 里的；不要提交到仓库、截图或贴到日志里",
        ),
      )
    } else if is_secret_key(e.key) {
      if value_len < 12 {
        // ENV106: secret-like value that is suspiciously short.
        out.push(
          diag(
            "ENV106",
            "warning",
            e.line,
            e.key,
            "密钥类值过短 " + mask_value(e.value),
            "确认这不是截断或测试值；真实密钥通常更长",
          ),
        )
      } else {
        // ENV107: secret-like key is set; remind, never echo.
        out.push(
          diag(
            "ENV107",
            "info",
            e.line,
            e.key,
            "密钥类键已设置 " + mask_value(e.value),
            "确保 .env 已加入 .gitignore，不要截图或提交到仓库",
          ),
        )
      }
    }

    // ENV108: unquoted value containing spaces is easy to misread.
    if !e.quoted && e.value.contains(" ") {
      out.push(
        diag(
          "ENV108",
          "warning",
          e.line,
          e.key,
          "无引号值里包含空格，不同解析器处理方式不一致",
          "给值加上双引号",
        ),
      )
    }

    // ENV109: keys are conventionally UPPER_SNAKE_CASE.
    if e.key != e.key.to_upper() {
      out.push(
        diag(
          "ENV109",
          "warning",
          e.line,
          e.key,
          "键名不是全大写下划线风格",
          "改成 UPPER_SNAKE_CASE，并同步模板与代码里的引用",
        ),
      )
    }

    // ENV113: plain-http URL to a non-local host. Anything sent
    // there (tokens, cookies, passwords) travels in clear text.
    if is_insecure_http_url(e.value) {
      out.push(
        diag(
          "ENV113",
          "warning",
          e.line,
          e.key,
          "值是明文 http 地址（非本地主机），传输内容不加密",
          "生产环境改用 https；只有本地开发才用 http://localhost",
        ),
      )
    }
  }

  // ENV112: the same secret value reused under two different
  // secret-like keys. One leak then compromises both, and
  // rotating one usually forgets the other. Values are only
  // compared, never echoed.
  for i in 0..<env_entries.length() {
    let e = env_entries[i]
    if !is_secret_key(e.key) ||
      e.value.to_array().length() < 12 ||
      is_placeholder(e.value) {
      continue
    }
    let mut first_key = ""
    for j in 0..<i {
      let other = env_entries[j]
      if other.key != e.key &&
        other.value == e.value &&
        is_secret_key(other.key) &&
        first_key == "" {
        first_key = other.key
      }
    }
    if first_key != "" {
      out.push(
        diag(
          "ENV112",
          "warning",
          e.line,
          e.key,
          "与 " +
          first_key +
          " 使用了相同的密钥值 " +
          mask_value(e.value),
          "每个用途生成独立密钥；复用会让一次泄露同时危及两处，轮换时也容易漏改",
        ),
      )
    }
  }
  out
}
