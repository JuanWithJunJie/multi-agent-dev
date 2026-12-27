# multi-agent-dev

`multi-agent-dev` is a quota-aware coding orchestrator for native Codex and Antigravity (`agy`). It can use a local Magpie gateway with DeepSeek as a writer fallback when the native subscriptions cannot reserve both roles.

The pipeline keeps planning, implementation, testing, and review separate.

~~~text
Codex read-only planner
          |
  quota-aware router
      /       \
Codex or agy   DeepSeek fallback writer
writer in an isolated Git worktree
          |
tests in that worktree
          |
different-vendor blind reviewer
          |
approved.patch -> human confirmation -> apply
~~~

## What the MVP provides

- One natural-language requirement through `multi-agent`.
- A read-only Codex planning pass.
- Automatic `simple`, `normal`, or `hard` classification.
- Fresh Codex and Gemini quota checks through Broco.
- A writer and reviewer from different model families.
- Isolated Git worktrees for implementation and review.
- Test command discovery or an explicit test command.
- DeepSeek as an optional writer-only fallback through Magpie.
- An `approved.patch` that is verified before it can be applied.
- A confirmation prompt before the main worktree changes.

DeepSeek is never selected as the reviewer. The router refuses self-review and paid-model review.

## Requirements

- macOS or Linux
- Python 3.11 or newer
- Git 2.35 or newer
- Node.js and npm
- Native `codex` and `agy` CLIs with their own logins
- Broco 1.4.1 and Pi 1.12.0 for a real dispatch
- Magpie only when DeepSeek fallback is enabled

The offline routing preview and the unit tests do not require provider logins.

## Windows native install

The repository includes native PowerShell launchers and a one-click installer. Windows support uses a file lock implemented with the standard library, so WSL is not required for this path.

Open PowerShell in the cloned repository and run:

~~~powershell
Set-ExecutionPolicy -Scope Process Bypass
.\install.ps1
~~~

The installer checks Git, Python 3.11+, and Node.js/npm, creates or reuses `.venv`, installs the package, adds `.venv\Scripts` to the user PATH, installs Broco and Pi into the private state directory, and copies the Skill to `%USERPROFILE%\.codex\skills\multi-agent-dev`.

The installer only warns when Codex or agy are missing. Install and log in to those CLIs before running a real task.

Restart PowerShell and Codex after installation so both the updated PATH and the new Skill are loaded.

Use the PowerShell launchers from the repository root.

~~~powershell
.\bin\multi-agent.ps1 --help
.\bin\madc.ps1 demo examples\sqlbot-task.md --gpt 80 --gemini 65
~~~

Run only the dependency check when preparing a machine.

~~~powershell
.\install.ps1 -CheckOnly
~~~

To migrate from an exported state or another checkout, pass its directory. Policy files and non-secret metadata are copied by default. Pi and Broco directories are skipped unless the explicit secret migration switch is provided.

~~~powershell
.\install.ps1 -MigrateFrom C:\backup\multi-agent-dev
.\install.ps1 -MigrateFrom C:\backup\multi-agent-dev -IncludeSecrets
~~~

The migration writes `migration.json` under the Windows state directory. Task worktrees are not copied because their paths and Git metadata are machine-specific.

## Install

~~~bash
git clone https://github.com/JuanWithJunJie/multi-agent-dev.git
cd multi-agent-dev
python3 -m venv .venv
.venv/bin/python -m pip install -e .
~~~

Install Broco and Pi only when you are ready to dispatch real work.

~~~bash
./bin/madc setup
~~~

The setup command stores runtime tools and private state below `MADC_STATE`. It does not write credentials to this repository.

## Quick start

Run a local routing preview without contacting a model.

~~~bash
./bin/madc demo examples/sqlbot-task.md --gpt 80 --gemini 65
~~~

Run the full pipeline from the root of a clean target repository.

~~~bash
cd /path/to/your/project
/path/to/multi-agent-dev/bin/multi-agent "修复登录失败次数限制，并通过相关测试"
~~~

The command prints the detected test command, difficulty, plan, selected writer and reviewer, test result, review result, and patch path. It asks before applying an approved patch.

For a complete command reference, see [docs/cli.md](docs/cli.md). The architecture and trust boundaries are described in [docs/architecture.md](docs/architecture.md).

## Common commands

Preview a plan and create a task file without dispatching a writer.

~~~bash
multi-agent --dry-run "重构权限校验"
~~~

Override difficulty when the text classifier is not enough.

~~~bash
multi-agent --level hard "迁移鉴权中间件"
~~~

Use an explicit test command. The value is split into arguments and is never evaluated by a shell.

~~~bash
multi-agent --test "pytest -q tests/test_auth.py" "修复登录错误"
~~~

Keep a run on native subscriptions and do not permit DeepSeek.

~~~bash
multi-agent --no-deepseek "修复一个简单 bug"
~~~

Apply an approved patch without the final prompt.

~~~bash
multi-agent --yes "增加一个 API 参数"
~~~

The low-level dispatcher is useful for inspecting each phase. It is also the entry point used by the wrapper.

~~~bash
./bin/madc --help
./bin/madc demo examples/sqlbot-task.md --gpt 80 --gemini 65
./bin/madc plan /path/to/task.md --level normal
./bin/madc run /path/to/task.md --level normal --test "pytest -q"
./bin/madc review mb-xxxxxxxxxxxx
./bin/madc verify mb-xxxxxxxxxxxx
~~~

`plan`, `run`, `review`, and `verify` require the environment created by `./bin/madc setup`. `review` and `verify` resume a retained task by ticket. `batch` can dispatch two independent tasks in parallel and never uses DeepSeek.

## Configuration

The packaged routing policy is [src/multi_agent_dev/policy.json](src/multi_agent_dev/policy.json). A reviewable copy is provided at [examples/policy.json](examples/policy.json). Model IDs must match the current Broco roster before a real run.

The policy reserves separate quota thresholds for writing and review.

| Level | Writer minimum | Reviewer minimum |
| --- | ---: | ---: |
| simple | 7% | 5% |
| normal | 15% | 8% |
| hard | 30% | 15% |

Use [examples/madc.env.example](examples/madc.env.example) as a starting point for private state locations.

~~~bash
cp examples/madc.env.example .env.madc
source .env.madc
~~~

Keep `.env.madc` private. The template contains no provider key. Do not set API override variables such as `OPENAI_API_KEY` or `GEMINI_API_KEY` when using native subscription routing.

## DeepSeek fallback

The default `multi-agent` command allows the router to request DeepSeek when native quotas cannot reserve a writer and an independent reviewer. Use `--no-deepseek` to disable that path for a run.

Configure Magpie and the single-model Pi profile first.

~~~bash
magpie provider add deepseek -
magpie provider models deepseek deepseek-flash
magpie daemon install --no-web --no-tls
./bin/madc init-pi
./bin/madc check-pi
~~~

The gateway key must expose only the configured DeepSeek model. The key is stored in the private Pi state directory and is never committed.

## Codex Skill

The repository includes [skills/multi-agent-dev/SKILL.md](skills/multi-agent-dev/SKILL.md). Copy it into the local Codex skills directory when you want the same workflow to be available as a skill.

~~~bash
mkdir -p ~/.codex/skills/multi-agent-dev
cp skills/multi-agent-dev/SKILL.md ~/.codex/skills/multi-agent-dev/SKILL.md
~~~

Then invoke it from Codex with a requirement such as the following.

~~~text
$multi-agent-dev 实现一个小功能并交叉 review
~~~

## Safety and trust boundaries

The command runs agents and test commands with the current user's permissions. Use it with trusted repositories. Runtime state includes Broco records, retained worktrees, Pi configuration, and an optional local gateway key. Keep it outside Git and private.

The approval flow is a patch gate. It does not sandbox agent processes or replace protected CI checks. A shared branch should still rerun tests and review policy before merge.

## Development

Run the same checks as CI.

~~~bash
python3 -m venv .venv
.venv/bin/python -m pip install -e .
.venv/bin/python -m py_compile src/multi_agent_dev/*.py
.venv/bin/python -B -m unittest discover -s tests -v
.venv/bin/multi-agent --help
./bin/madc demo examples/sqlbot-task.md --gpt 80 --gemini 65
~~~

Contribution guidance is in [CONTRIBUTING.md](CONTRIBUTING.md). The project is licensed under MIT.

