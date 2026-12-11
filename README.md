# EnvGuard-MBT

`.env` 配置体检与密钥卫生检查工具，用 [MoonBit](https://www.moonbitlang.com/) 编写。

对比你的 `.env` 与项目模板 `.env.example`，在本地找出缺失、重复、空值、占位符和疑似明文密钥等问题，输出**不泄露真实值**的中文文本报告或 JSON 报告。工具不联网、不上传配置、不会自动修改你的文件。

## 为什么做这个

开发者和 AI 编程用户经常复制 `.env.example` 后漏填、重复定义、把 `changeme` / `your_api_key` 之类的占位符带上生产环境，或者在日志和截图里暴露密钥。现有的 dotenv 库解决的是"解析"，EnvGuard-MBT 解决的是"提交前自查"：每条问题都有规则编号、行号、严重级别和修改建议，密钥类值只以掩码和长度出现，报告可以放心贴到 Issue 或聊天里。

## 快速开始

需要 MoonBit 工具链（`moon` 命令）。安装方式见 [MoonBit 官网下载页](https://www.moonbitlang.com/download)。

```bash
# 检查你自己的真实文件（不传路径默认 .env 与 .env.example）
moon run cmd/main -- check .env .env.example
moon run cmd/main -- check .env .env.example --json            # JSON 报告，适合 CI
moon run cmd/main -- check .env .env.example --allow-warnings  # 只有错误才算未通过

# 从现有 .env 生成脱敏模板（密钥类键变成 your_<键名>，布尔/数字示例保留）
moon run cmd/main -- gen-example .env > .env.example

# 内置示例演示：一份故意写错的配置（退出码 1）
moon run cmd/main -- demo
# 修正后的示例（退出码 0）
moon run cmd/main -- demo --fixed

# 类型检查与测试
moon check
moon test
```

旧参数形式仍兼容：直接传两个路径（`moon run cmd/main -- .env .env.example`）、`--gen-template <env文件>`、`--fixed`。

退出码：`0` 检查通过，`1` 检查未通过，`2` 用法或读文件错误。CI 集成示例见 `docs/ci.md` 与 `.github/workflows/ci.yml`。

示例文件在 `examples/` 目录：`.env.example` 是模板，`broken.env` 是故意写错的配置，`fixed.env` 是修正后的配置，全部为虚构值。可以直接用真实文件路径审计它们：`moon run cmd/main -- check examples/broken.env examples/.env.example`。

### 示例输出（broken）

```text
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
```

### 示例输出（fixed）

```text
EnvGuard-MBT 配置体检报告
错误 0 · 警告 0 · 提示 2
[提示] ENV107 第5行 API_KEY：密钥类键已设置 ********（长度 30）
    建议：确保 .env 已加入 .gitignore，不要截图或提交到仓库
[提示] ENV107 第6行 SESSION_SECRET：密钥类键已设置 ********（长度 33）
    建议：确保 .env 已加入 .gitignore，不要截图或提交到仓库
✅ 检查通过：只有提示项，没有错误和警告。
```

## 规则表

| 编号 | 级别 | 规则 |
| --- | --- | --- |
| ENV001 | 错误 | 行内没有 `=`，无法识别为配置项 |
| ENV002 | 错误 | 键名不合法（只允许字母、数字、下划线，且不以数字开头） |
| ENV003 | 错误 | 引号未闭合，值可能被截断 |
| ENV004 | 警告 | 闭合引号后还有多余字符 |
| ENV005 | 警告 | 值包含 `${...}` 变量展开，本工具不做展开、按字面值检查 |
| ENV101 | 错误 | 模板里有这个键，但 `.env` 里缺失 |
| ENV102 | 警告 | `.env` 里有这个键，但模板里没有声明 |
| ENV103 | 错误 | 键重复定义 |
| ENV104 | 错误 | 值为空 |
| ENV105 | 错误 | 值看起来还是占位符（如 `changeme`、`your_api_key`、`<...>`） |
| ENV106 | 警告 | 密钥类键的值过短（少于 12 个字符） |
| ENV107 | 提示 | 密钥类键已设置（只显示掩码与长度，提醒不要提交/截图） |
| ENV108 | 警告 | 无引号值里包含空格 |
| ENV109 | 警告 | 键名不是全大写下划线风格 |
| ENV110 | 警告 | 值本身像真实凭据（`sk-`、`ghp_`、`gho_`、`github_pat_`、`AKIA…`/`ASIA…`、`xoxb-`、PEM 私钥、连接串明文密码等格式），即使键名普通也报警，只显示掩码与长度 |
| ENV111 | 错误 | 模板 `.env.example` 本身疑似包含真实凭据（同 ENV110 的指纹识别），模板是要提交到仓库的，命中即阻断，只显示掩码与长度 |
| ENV112 | 警告 | 两个不同的密钥类键使用了相同的密钥值，一次泄露同时危及两处，只显示掩码与长度 |
| ENV113 | 警告 | 值是明文 `http://` 地址且主机非本地（localhost/127.0.0.1/`.local` 除外），传输内容不加密 |

密钥类键的判定：按下划线分段匹配 `KEY`、`AUTH`、`JWT`、`CERT`、`DSN`、`TOKEN`、`SECRET`、`PASSWORD`、`PASSWD`、`PRIVATE`、`CREDENTIAL`、`COOKIE`、`SIGNING`、`WEBHOOK`（不区分大小写），短关键词须是完整分段，所以 `AUTHOR`、`MONKEY` 不会误报。ENV110/ENV111 不看键名、看值的格式：匹配已知服务商凭据前缀、连接串明文密码等指纹时报警。

## 架构

核心逻辑是纯函数，不依赖文件系统，方便测试和复用：

- `parser/` — dotenv 子集解析：空行、`#` 注释、可选 `export` 前缀、`KEY=VALUE`、单/双引号值（双引号支持 `\n` `\t` `\"` `\\` 转义）、行内注释、UTF-8 BOM 兼容；保留行号与顺序，坏行给出诊断而不是整份失败。
- `rules/` — 对比模板与值检查：缺失/多余/重复/空值/占位符/密钥卫生/格式建议；提供 `mask_value` 掩码函数。
- `report/` — 中文文本报告、JSON 报告（带 `schema_version`）、一键入口 `audit(env_text, template_text)`，以及脱敏模板生成 `generate_example(env_text)`（别名 `generate_template`）。
- `cmd/main/` — 薄入口：用标准库 `moonbitlang/core/async/fs` 读取真实文件路径，或运行内置示例；子命令 `check` / `gen-example` / `demo`，参数解析是可单测的纯函数 `parse_args`，旧参数形式兼容。

只使用 MoonBit 标准库，无第三方依赖。原创实现，未移植任何现有 dotenv 库代码。

## 测试

```bash
moon test
```

89 个测试覆盖解析（引号、转义、注释、CRLF、BOM、空文件、坏行诊断）、每条规则（含 ENV110 凭据指纹与连接串密码、ENV111 模板防泄密、ENV112 密钥复用、ENV113 明文 http、ENV102 去重）、掩码不泄露、脱敏模板生成防泄露、JSON 结构、CLI 参数解析与示例端到端结果。验证记录见 `docs/verification.md`。

## 已知限制

- 只支持上文写明的 dotenv 子集，不兼容全部方言：多行值、`${...}` 变量展开不做求值（会给出 ENV005 警告），单引号内不处理转义。
- `cmd/main` 文件读取走标准库 async fs，当前只支持 native 目标；核心库 API `audit` 仍接受文本，可在其他目标复用。
- 占位符与密钥判定是启发式规则，可能有误报/漏报；它不联网校验密钥真伪，也不做加密存储。
- 工具只报告问题，不会自动修改你的 `.env`。

## 许可证

MIT，见 [LICENSE](LICENSE)。
