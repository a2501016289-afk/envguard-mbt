# CI 集成

EnvGuard-MBT 可以在 CI 里做配置自查：检查未通过退出码为 `1`，
用法错误或读不到文件退出码为 `2`，通过为 `0`。加 `--json`
输出结构化报告，方便脚本解析。

## 本仓库的 CI

`.github/workflows/ci.yml` 在每次 push / PR 时：

1. 用官方脚本安装 MoonBit 工具链；
2. 跑 `moon check`、`moon fmt --check`、`moon test`；
3. 用真实文件路径审计 `examples/fixed.env`（必须通过）；
4. 审计 `examples/broken.env --json` 并断言退出码为 `1`；
5. 冒烟测试 `--gen-template` 脱敏模板生成。

## 在你自己的项目里用

真实 `.env` 不应提交到仓库，所以 CI 里通常检查的是
「模板与示例配置是否一致」，或在部署流水线里对注入的
环境文件做检查。示例（GitHub Actions）：

```yaml
- name: Install MoonBit toolchain
  run: |
    curl -fsSL https://cli.moonbitlang.com/install/unix.sh | bash
    echo "$HOME/.moon/bin" >> "$GITHUB_PATH"
- name: Clone EnvGuard-MBT
  run: git clone --depth 1 https://github.com/a2501016289-afk/envguard-mbt
- name: Audit config against template
  working-directory: envguard-mbt
  run: moon run cmd/main -- ../.env.example ../.env.example --json
```

把上面的路径换成你流水线里真实的 env 文件与模板文件即可；
审计失败（退出码 1）会让这一步变红，JSON 报告在日志里
只包含掩码，不会泄露真实值。

本地 pre-commit 同理：

```bash
moon run cmd/main -- .env .env.example || exit 1
```
