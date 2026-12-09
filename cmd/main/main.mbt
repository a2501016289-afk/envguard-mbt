///|
/// EnvGuard-MBT CLI entry point.
///
/// The core is a pure library (`parser` / `rules` / `report`);
/// this thin main audits real files, generates a redacted
/// template, or runs the built-in fictional examples that also
/// live in `examples/`. Usage:
///   moon run cmd/main -- check [env-file] [template-file]
///       [--json] [--allow-warnings]
///   moon run cmd/main -- gen-example <env-file>
///   moon run cmd/main -- demo [--fixed] [--json]
/// Legacy forms keep working:
///   moon run cmd/main -- <env-file> <template-file> [--json]
///   moon run cmd/main -- --gen-template <env-file>
///   moon run cmd/main [--fixed] [--json]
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
  #|  moon run cmd/main -- check [env文件] [模板文件] [--json] [--allow-warnings]
  #|      检查真实文件，默认 .env 与 .env.example；
  #|      --allow-warnings 时只有错误才算未通过
  #|  moon run cmd/main -- gen-example <env文件>
  #|      生成脱敏 .env.example 模板到标准输出
  #|  moon run cmd/main -- demo [--fixed] [--json] [--allow-warnings]
  #|      内置示例演示
  #|旧参数形式仍兼容：直接传两个路径、--gen-template、--fixed
  #|退出码：0 检查通过，1 检查未通过，2 用法或读文件错误
  #|

///|
/// Parsed command line. `kind` is "check", "gen-example", "demo",
/// "help" or "error" (with `error` explaining the problem).
#derive(Eq, Debug)
pub(all) struct CliAction {
  kind : String
  env_path : String
  template_path : String
  json : Bool
  allow_warnings : Bool
  fixed : Bool
  error : String
}

///|
fn cli_error(message : String) -> CliAction {
  {
    kind: "error",
    env_path: "",
    template_path: "",
    json: false,
    allow_warnings: false,
    fixed: false,
    error: message,
  }
}

///|
/// Pure argument parser (arguments exclude the program name),
/// split out so every form can be unit-tested without I/O.
pub fn parse_args(args : Array[String]) -> CliAction {
  let mut kind = ""
  let mut json = false
  let mut allow_warnings = false
  let mut fixed = false
  let mut gen_template = false
  let paths : Array[String] = []
  for i in 0..<args.length() {
    let arg = args[i]
    if i == 0 && (arg == "check" || arg == "gen-example" || arg == "demo") {
      kind = arg
    } else if arg == "--help" || arg == "-h" {
      return {
        kind: "help",
        env_path: "",
        template_path: "",
        json: false,
        allow_warnings: false,
        fixed: false,
        error: "",
      }
    } else if arg == "--json" {
      json = true
    } else if arg == "--allow-warnings" {
      allow_warnings = true
    } else if arg == "--fixed" {
      fixed = true
    } else if arg == "--gen-template" {
      gen_template = true
    } else if arg.has_prefix("-") {
      return cli_error("未知参数：" + arg)
    } else {
      paths.push(arg)
    }
  }
  if gen_template {
    if kind != "" {
      return cli_error("--gen-template 不能和子命令同时使用")
    }
    kind = "gen-example"
  }
  if kind == "gen-example" {
    if json || allow_warnings {
      return cli_error("gen-example 不支持 --json / --allow-warnings")
    }
    if paths.length() > 1 {
      return cli_error("gen-example 只接受一个 env 文件路径")
    }
    // Legacy --gen-template with no path prints the demo template;
    // the gen-example subcommand requires an explicit file unless
    // --fixed selects the built-in example.
    if paths.length() == 0 && !fixed && !gen_template {
      return cli_error("gen-example 需要一个 env 文件路径")
    }
    return {
      kind,
      env_path: if paths.length() == 1 {
        paths[0]
      } else {
        ""
      },
      template_path: "",
      json,
      allow_warnings,
      fixed,
      error: "",
    }
  }
  if kind == "demo" {
    if paths.length() > 0 {
      return cli_error("demo 不接受文件路径")
    }
    return {
      kind,
      env_path: "",
      template_path: "",
      json,
      allow_warnings,
      fixed,
      error: "",
    }
  }
  if kind == "check" {
    if fixed {
      return cli_error("check 不支持 --fixed，内置示例请用 demo")
    }
    if paths.length() > 2 {
      return cli_error("check 最多接受 env 与模板两个路径")
    }
    return {
      kind,
      env_path: if paths.length() >= 1 {
        paths[0]
      } else {
        ".env"
      },
      template_path: if paths.length() == 2 {
        paths[1]
      } else {
        ".env.example"
      },
      json,
      allow_warnings,
      fixed,
      error: "",
    }
  }
  // Legacy forms without a subcommand.
  if paths.length() == 0 {
    return {
      kind: "demo",
      env_path: "",
      template_path: "",
      json,
      allow_warnings,
      fixed,
      error: "",
    }
  }
  if fixed {
    return cli_error("传文件路径时不能同时用 --fixed")
  }
  if paths.length() > 2 {
    return cli_error("最多接受 env 与模板两个路径")
  }
  {
    kind: "check",
    env_path: paths[0],
    template_path: if paths.length() == 2 {
      paths[1]
    } else {
      ".env.example"
    },
    json,
    allow_warnings,
    fixed,
    error: "",
  }
}

///|
async fn read_file(path : String) -> String? {
  Some(@fs.read_text(path)) catch {
    _ => None
  }
}

///|
async fn read_required(path : String) -> String {
  match read_file(path) {
    Some(text) => text
    None => {
      println("读不到文件：" + path)
      @env.exit(2)
    }
  }
}

///|
async fn main {
  let all_args = @env.args()
  let args : Array[String] = []
  for i in 1..<all_args.length() {
    args.push(all_args[i])
  }
  let action = parse_args(args)
  if action.kind == "help" {
    println(USAGE)
    return
  }
  if action.kind == "error" {
    println(action.error + "\n" + USAGE)
    @env.exit(2)
  }
  if action.kind == "gen-example" {
    let env_text = if action.env_path != "" {
      read_required(action.env_path)
    } else if action.fixed {
      FIXED
    } else {
      BROKEN
    }
    println(@report.generate_example(env_text))
    return
  }
  let (env_text, template_text) = if action.kind == "demo" {
    (if action.fixed { FIXED } else { BROKEN }, TEMPLATE)
  } else {
    (read_required(action.env_path), read_required(action.template_path))
  }
  let diagnostics = @report.audit(env_text, template_text)
  if action.json {
    println(@report.render_json(diagnostics))
  } else {
    println(@report.render_text(diagnostics))
  }
  let (errors, warnings, _) = @report.count_by_severity(diagnostics)
  let ok = errors == 0 && (action.allow_warnings || warnings == 0)
  if !ok {
    @env.exit(1)
  }
}
