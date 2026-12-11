# 验证记录

验证日期：2026-12-09（Asia/Shanghai）
环境：Ubuntu 24.04 x86_64，MoonBit 官方工具链安装到 ~/.moon（cli.moonbitlang.com 官方脚本）。

```text
moon 0.1.20261207 (454d7df 2026-12-07) ~/.moon/bin/moon
moonc v1.0.0-rc2+ca74ebe6d (2026-12-04) ~/.moon/bin/moonc
moonrun 0.1.20261207 (454d7df 2026-12-07) ~/.moon/bin/moonrun
== moon check ==
Finished. moon: no work to do
check exit=0
== moon fmt --check ==
Finished. moon: ran 12 tasks, now up to date
fmt exit=0
== moon test ==
Total tests: 43, passed: 43, failed: 0.
test exit=0
== moon run cmd/main ==
EnvGuard-MBT 配置体检报告
错误 6 · 警告 5 · 提示 0
[错误] ENV001 第8行：这一行没有 `=`，无法识别为配置项
    建议：写成 KEY=VALUE，或用 # 注释掉这一行
[错误] ENV101 SESSION_SECRET：模板里有这个键，但 .env 里缺失
    建议：在 .env 里补上 SESSION_SECRET 这一行，值不要照抄模板占位符
[错误] ENV101 DEBUG：模板里有这个键，但 .env 里缺失
    建议：在 .env 里补上 DEBUG 这一行，值不要照抄模板占位符
[警告] ENV102 第7行 EXTRA_FLAG：.env 里有这个键，但模板里没有声明
    建议：如果这是必需配置，把它加进 .env.example（只写占位符）；否则删掉
[警告] ENV102 第9行 lowercase_key：.env 里有这个键，但模板里没有声明
    建议：如果这是必需配置，把它加进 .env.example（只写占位符）；否则删掉
[警告] ENV108 第2行 APP_NAME：无引号值里包含空格，不同解析器处理方式不一致
    建议：给值加上双引号
[错误] ENV103 第4行 APP_PORT：键重复定义，第一次出现在第 3 行
    建议：只保留一行，删掉过期的那条
[错误] ENV104 第5行 DATABASE_URL：值为空
    建议：填上真实值；如果允许为空，在模板注释里写清原因
[错误] ENV105 第6行 API_KEY：值看起来还是占位符 ********（长度 12）
    建议：换成真实值，不要把模板占位符带到运行环境
[警告] ENV106 第9行 lowercase_key：密钥类值过短 ********（长度 5）
    建议：确认这不是截断或测试值；真实密钥通常更长
[警告] ENV109 第9行 lowercase_key：键名不是全大写下划线风格
    建议：改成 UPPER_SNAKE_CASE，并同步模板与代码里的引用
❌ 检查未通过：请先处理上面的错误和警告。

broken exit=1
== moon run cmd/main -- --fixed ==
EnvGuard-MBT 配置体检报告
错误 0 · 警告 0 · 提示 2
[提示] ENV107 第5行 API_KEY：密钥类键已设置 ********（长度 30）
    建议：确保 .env 已加入 .gitignore，不要截图或提交到仓库
[提示] ENV107 第6行 SESSION_SECRET：密钥类键已设置 ********（长度 33）
    建议：确保 .env 已加入 .gitignore，不要截图或提交到仓库
✅ 检查通过：只有提示项，没有错误和警告。

fixed exit=0
== moon run cmd/main -- --fixed --json ==
{"passed":true,"summary":{"errors":0,"warnings":0,"infos":2},"diagnostics":[{"code":"ENV107","severity":"info","line":5,"key":"API_KEY","message":"密钥类键已设置 ********（长度 30）","suggestion":"确保 .env 已加入 .gitignore，不要截图或提交到仓库"},{"code":"ENV107","severity":"info","line":6,"key":"SESSION_SECRET","message":"密钥类键已设置 ********（长度 33）","suggestion":"确保 .env 已加入 .gitignore，不要截图或提交到仓库"}]}
json exit=0
```

结论：moon check、moon fmt --check、moon test（43/43）全部通过；broken 示例退出码 1，fixed 示例退出码 0，JSON 输出结构正常，报告未出现任何样例密钥原文。

## 增量验证：真实文件读取 / ENV110 / 脱敏模板 / CI

验证日期：2026-12-10（Asia/Shanghai），工具链同上（moon 0.1.20261207）。
文件读取使用标准库 `moonbitlang/core/async/fs` 的 `@fs.read_text`
（native 目标），未引入第三方依赖。

```text
moon check        -> Finished, 0 errors
moon fmt --check  -> Finished, exit=0
moon test         -> Total tests: 50, passed: 50, failed: 0
  （原 43 + 新增 7：ENV110 特征识别 4、脱敏模板 2、端到端 1）

moon run cmd/main -- examples/broken.env examples/.env.example
  -> 错误 6 · 警告 5，exit=1（与内置示例输出一致）
moon run cmd/main -- examples/fixed.env examples/.env.example --json
  -> {"passed":true,...}，exit=0
moon run cmd/main -- --gen-template examples/fixed.env
  -> 输出只含键名与占位符的模板，exit=0
moon run cmd/main -- no-such.env examples/.env.example
  -> 读不到文件：no-such.env，exit=2
moon run cmd/main -- only-one.env   -> 用法提示，exit=2
moon run cmd/main -- --bogus        -> 未知参数提示，exit=2
moon run cmd/main -- --help         -> 用法说明，exit=0
moon run cmd/main / --fixed         -> 内置演示保持不变，exit=1 / 0

ENV110 实测：AUTH_VALUE=ghp_FAKEFAKEFAKEFAKE0000（虚构值）
  -> [警告] ENV110 第1行 AUTH_VALUE：值看起来像真实凭据
     （GitHub 个人访问令牌）********（长度 24），exit=1
  -> 文本与 JSON 报告均未出现该虚构值原文
```

CI：新增 `.github/workflows/ci.yml`（官方脚本装工具链，
跑 check/fmt/test，并用真实路径审计 examples 断言退出码）
与 `docs/ci.md`；workflow 本身未在 GitHub 上实际运行，
其命令均已在本地逐条验证。

## 增量验证：ENV111 / CLI 子命令 / BOM / 测试扩充

验证日期：2026-12-10（Asia/Shanghai），工具链同上（moon 0.1.20261207）。

本轮实现：ENV111 模板防泄密（错误级）、ENV102 多余键去重、
is_secret_key 分段匹配并补 AUTH/JWT/COOKIE/CERT/SIGNING/WEBHOOK/DSN
（AUTHOR、MONKEY 不误报）、ENV110 补连接串明文密码与 ASIA 前缀
（gho_ 此前已覆盖）、parser UTF-8 BOM 兼容、JSON 报告加
schema_version、CLI 子命令 check/gen-example/demo 与 --allow-warnings
（旧参数形式兼容，parse_args 纯函数单测）、generate_example
占位符 your_<lowercase_key> 与连接串脱敏、布尔/数字示例保留。

```text
moon check        -> Finished, exit=0
moon fmt --check  -> Finished, exit=0
moon test         -> Total tests: 85, passed: 85, failed: 0
  （原 50 + 新增 35：parser 4、rules 10、report 7、CLI 参数解析 14）

moon run cmd/main -- check examples/broken.env examples/.env.example
  -> 错误 6 · 警告 5，exit=1
moon run cmd/main -- check examples/fixed.env examples/.env.example
  -> 错误 0 · 警告 0 · 提示 2，exit=0
moon run cmd/main -- gen-example examples/fixed.env
  -> APP_PORT=8080、DEBUG=false 保留，密钥类键为 your_<键名> 占位符，
     输出不含任何虚构密钥原文，exit=0
moon run cmd/main -- demo --fixed --json
  -> {"schema_version":1,"passed":true,...}，exit=0
纯警告样本 check -> exit=1；加 --allow-warnings -> exit=0
旧形式（直接传两路径 / --gen-template）-> exit=0，保持兼容
moon run cmd/main -- check no-such.env -> 读不到文件，exit=2
moon run cmd/main -- --help -> 用法说明，exit=0

moon build --target native -> Finished, exit=0
  产物 _build/native/debug/build/cmd/main/main.exe
  直接运行 main.exe check examples/fixed.env examples/.env.example
  -> 检查通过，exit=0
```

注：`.github/workflows/ci.yml` 本地保留；GitHub App 无 workflows
写权限，未推送该文件。

## 增量验证：ENV112 密钥复用 / ENV113 明文 http

验证日期：2026-12-11（Asia/Shanghai），工具链同上（moon 0.1.20261207）。
初审通过后的迭代：新增 ENV112（两个不同密钥类键共用同一密钥值时
警告，值只比较不回显）与 ENV113（非本地主机的明文 http:// 地址
警告，localhost/127.0.0.1/.local 豁免），README 规则表同步，
新增 docs/acceptance-checklist.md 验收自查清单。

```text
moon check        -> Finished, exit=0
moon fmt --check  -> Finished, exit=0
moon test         -> Total tests: 89, passed: 89, failed: 0
  （原 85 + 新增 4：ENV112 复用/不误报 2、ENV113 命中/豁免 2）
```

## 增量验证：--allow-warnings 结论一致性

验证日期：2026-12-11（Asia/Shanghai）。修复纯警告输入在
--allow-warnings 下退出码为 0、但文本结论与 JSON passed 仍为
未通过的不一致：新增 passed_with / render_text_with /
render_json_with，CLI 退出码、文本结论、JSON passed 三者统一；
警告明细保留，默认模式纯警告仍退出 1，有错误时宽松模式也退出 1。

```text
moon check        -> Finished, exit=0
moon fmt --check  -> Finished, exit=0
moon test         -> Total tests: 91, passed: 91, failed: 0
  （原 89 + 新增 2：纯警告宽松通过、含错误宽松仍失败）
CLI 冒烟：纯警告 --allow-warnings 文本通过 exit=0；
  --json --allow-warnings passed:true exit=0；默认模式 exit=1
```
