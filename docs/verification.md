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
