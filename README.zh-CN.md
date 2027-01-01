<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/art/midnight.svg" />
  <source media="(prefers-color-scheme: light)" srcset="docs/art/sunset.svg" />
  <img src="docs/art/sunset.svg" width="100%" alt="multi-agent-dev · 两个像素机器人交叉审查补丁" />
</picture>

[English](README.md) · **[离线演示](#离线演示)** · [安装](#安装) · [选项](#常用选项)

**multi-agent-dev** 让一个模型写补丁，另一个模型独立审查。代码和测试都在单独的 Git 工作区里运行。最后，你决定是否把通过审查的补丁应用到当前项目。

## 离线演示

准备好 Git 和 Python 3.11 或更高版本。克隆后即可离线试跑，无需登录。演示使用你给出的模拟额度，不会调用模型或创建工作区。

```bash
git clone https://github.com/JuanWithJunJie/multi-agent-dev.git
cd multi-agent-dev
./bin/madc demo examples/sqlbot-task.md --gpt 80 --gemini 65
```

在 Windows PowerShell 中，将最后一行换成下面这条命令。

```powershell
.\bin\madc.ps1 demo examples\sqlbot-task.md --gpt 80 --gemini 65
```

两个数字表示**剩余额度的百分比**。使用[示例任务](examples/sqlbot-task.md)和默认策略时，难度是 `normal`。调整数字，再看 JSON 里的 `status`、`writer` 和 `reviewer`。

| Codex / Gemini | 状态 | 分工 |
| --- | --- | --- |
| 80 / 65 | `READY` | Codex 写，Antigravity（`agy`）审。 |
| 10 / 8 | `NEED_PAID_PERMISSION` | 建议改用 DeepSeek 写，留出 Codex 的额度做审查。 |
| 5 / 4 | `WAIT` | 两边都不够做独立审查，等待额度恢复。 |

## 安装

真实任务需要 Git 2.35+、Python 3.11+、Node.js 和 npm。先安装并登录 `codex`、`agy`，核对 [策略文件](src/multi_agent_dev/policy.json) 中的模型 ID 是否在 Broco 的可用列表里。

### macOS 和 Linux

进入克隆好的 `multi-agent-dev` 目录，执行以下命令。

```bash
python3 -m venv .venv
source .venv/bin/activate
python -m pip install -e .
./bin/madc setup
```

安装脚本会把 Broco 1.4.1 和 Pi 1.12.0 放在 `MADC_STATE` 指定的私有目录。

### Windows

在仓库根目录打开 PowerShell。第一条命令只检查依赖，第二条开始安装。

```powershell
.\install.ps1 -CheckOnly
.\install.ps1
```

脚本会准备虚拟环境、用户 PATH、Broco、Pi 和 Codex Skill。安装后重启 PowerShell 和 Codex。迁移旧状态时参阅 [Windows 迁移说明](README.md#windows-native-install)，默认跳过包含凭据的目录。

## 跑一次真实任务

进入没有未提交改动的目标仓库。下面的例子适用于已装好 pytest 的 Python 项目，请把测试命令换成项目实际使用的命令。

```bash
multi-agent --no-deepseek --test "python -m pytest -q" "修复搜索结果为空时的界面，并补充回归测试"
```

1. **先看计划。** Codex 以只读模式分析项目，终端会显示任务难度、测试命令和计划。
2. **隔离改动。** 调度器检查剩余额度，在独立的 Git 工作区里写代码并跑测试。
3. **交叉审查。** 另一家模型独立检查补丁。调度器核对审查结果、测试证据和补丁内容。
4. **决定是否应用。** 检查 `approved.patch` 后，直接回车可保留补丁，输入 `y` 才应用。提交和推送由你完成。

## 额度与费用

| 难度 | 写代码最低剩余额度 | 审查最低剩余额度 |
| --- | ---: | ---: |
| `simple` | 7% | 5% |
| `normal` | 15% | 8% |
| `hard` | 30% | 15% |

示例中的 `--no-deepseek` 只使用原生订阅。省略它时，如果原生额度不足，`multi-agent` 可使用已配置的 Magpie 和 DeepSeek 付费后备。DeepSeek 只写代码，审查仍由原生模型完成。底层的 `madc run` 需要显式加上 `--allow-deepseek` 才能启用付费后备。

## 常用选项

| 目的 | 用法 |
| --- | --- |
| 只做计划，不派发写入任务 | `--dry-run` 仍会调用 Codex 做规划。离线预览请用 `madc demo`。 |
| 手动指定难度 | `--level simple`、`--level normal`、`--level hard` |
| 选择测试命令 | `--test "pytest -q tests/test_auth.py"`，按参数拆分，不执行 shell 表达式。 |
| 自动应用已验证补丁 | `--yes` 会跳过最后一次确认。 |
| 恢复保留的任务 | 使用 [CLI 参考](docs/cli.md) 中的 `review`、`verify` 和原工单号。 |

## 运行边界

Git 工作区隔离文件改动。模型和测试进程仍以当前用户的权限运行，请只在可信项目中使用。妥善保存私有状态目录中的凭据、任务记录和工作区，合并前在 CI 重新验证。

[配置](README.md#configuration) · [DeepSeek 后备](README.md#deepseek-fallback) · [Codex Skill](skills/multi-agent-dev/SKILL.md) · [贡献指南](CONTRIBUTING.md) · [MIT 许可](LICENSE)

---

[Jero](https://github.com/JuanWithJunJie) · [工作原理](docs/architecture.md) · 想在 Mac 上看到哪个编程助手正等你回复？试试 [NotchPulse](https://github.com/JuanWithJunJie/NotchPulse)。
