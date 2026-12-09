///|
/// EnvGuard-MBT demo entry point.
///
/// The core is a pure library (`parser` / `rules` / `report`);
/// this thin main either audits real files given as positional
/// arguments or runs the built-in fictional examples that also
/// live in `examples/`. Usage:
///   moon run cmd/main -- <env-file> <template-file> [--json]
///   moon run cmd/main -- --gen-template <env-file>
///   moon run cmd/main [--fixed] [--json]   (built-in demo)
/// File reading uses the standard library `moonbitlang/core/async/fs`.
/// Exit codes: 0 = passed / template printed, 1 = audit failed,
/// 2 = usage or file-read error.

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
const USAGE : String =
  #|用法：
  #|  moon run cmd/main -- <env文件> <模板文件> [--json]
  #|  moon run cmd/main -- --gen-template <env文件>
  #|  moon run cmd/main [--fixed] [--json]   内置示例演示
  #|退出码：0 检查通过，1 检查未通过，2 用法或读文件错误
  #|

///|
async fn read_file(path : String) -> String? {
  Some(@fs.read_text(path)) catch {
    _ => None
  }
}

///|
async fn main {
  let args = @env.args()
  let mut use_fixed = false
  let mut use_json = false
  let mut gen_template = false
  let paths : Array[String] = []
  for i in 1..<args.length() {
    let arg = args[i]
    if arg == "--fixed" {
      use_fixed = true
    } else if arg == "--json" {
      use_json = true
    } else if arg == "--gen-template" {
      gen_template = true
    } else if arg == "--help" || arg == "-h" {
      println(USAGE)
      return
    } else if arg.has_prefix("--") {
      println("未知参数：" + arg + "\n" + USAGE)
      @env.exit(2)
    } else {
      paths.push(arg)
    }
  }
  if gen_template {
    if paths.length() > 1 || use_json {
      println(USAGE)
      @env.exit(2)
    }
    let env_text = if paths.length() == 1 {
      match read_file(paths[0]) {
        Some(text) => text
        None => {
          println("读不到文件：" + paths[0])
          @env.exit(2)
        }
      }
    } else if use_fixed {
      FIXED
    } else {
      BROKEN
    }
    println(@report.generate_template(env_text))
    return
  }
  let (env_text, template_text) = if paths.length() == 0 {
    (if use_fixed { FIXED } else { BROKEN }, TEMPLATE)
  } else if paths.length() == 2 && !use_fixed {
    let env_text = match read_file(paths[0]) {
      Some(text) => text
      None => {
        println("读不到文件：" + paths[0])
        @env.exit(2)
      }
    }
    let template_text = match read_file(paths[1]) {
      Some(text) => text
      None => {
        println("读不到文件：" + paths[1])
        @env.exit(2)
      }
    }
    (env_text, template_text)
  } else {
    println(USAGE)
    @env.exit(2)
  }
  let diagnostics = @report.audit(env_text, template_text)
  if use_json {
    println(@report.render_json(diagnostics))
  } else {
    println(@report.render_text(diagnostics))
  }
  if !@report.passed(diagnostics) {
    @env.exit(1)
  }
}
