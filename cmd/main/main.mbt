///|
/// EnvGuard-MBT demo entry point.
///
/// The MVP core is a pure library (`parser` / `rules` / `report`);
/// this thin main runs it on the built-in fictional examples that
/// also live in `examples/`, so `moon run cmd/main` reproduces the
/// README demo with no file access. Flags:
///   --fixed   audit the fixed example instead of the broken one
///   --json    print the JSON report instead of the text report

///|
const TEMPLATE : String =
  #|# EnvGuard-MBT 示例模板（全部为虚构值）
  #|APP_NAME=your_app_name
  #|APP_PORT=8080
  #|DATABASE_URL=postgres://localhost:5432/appdb
  #|API_KEY=your_api_key
  #|SESSION_SECRET=changeme
  #|DEBUG=false
  #|

///|
const BROKEN : String =
  #|# 故意写错的示例：缺失、重复、空值、占位符、格式错误
  #|APP_NAME=demo app
  #|APP_PORT=8080
  #|APP_PORT=9090
  #|DATABASE_URL=
  #|API_KEY=your_api_key
  #|EXTRA_FLAG=true
  #|this line is broken
  #|lowercase_key=hello
  #|

///|
const FIXED : String =
  #|# 修正后的示例（全部为虚构值）
  #|APP_NAME="demo app"
  #|APP_PORT=8080
  #|DATABASE_URL=postgres://localhost:5432/appdb
  #|API_KEY=fake-demo-key-0123456789abcdef
  #|SESSION_SECRET=fake-demo-secret-0123456789abcdef
  #|DEBUG=false
  #|

///|
fn main {
  let args = @env.args()
  let mut use_fixed = false
  let mut use_json = false
  for arg in args {
    if arg == "--fixed" {
      use_fixed = true
    } else if arg == "--json" {
      use_json = true
    }
  }
  let env_text = if use_fixed { FIXED } else { BROKEN }
  let diagnostics = @report.audit(env_text, TEMPLATE)
  if use_json {
    println(@report.render_json(diagnostics))
  } else {
    println(@report.render_text(diagnostics))
  }
  if !@report.passed(diagnostics) {
    @env.exit(1)
  }
}
