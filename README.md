<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/art/midnight.svg" />
  <source media="(prefers-color-scheme: light)" srcset="docs/art/sunset.svg" />
  <img src="docs/art/sunset.svg" width="100%" alt="multi-agent-dev — two pixel robots review a patch together" />
</picture>

[简体中文](README.zh-CN.md) · **[Offline demo](#quick-start)** · [Run](#run-a-task) · [CLI](docs/cli.md)

**multi-agent-dev** gives a patch two sets of eyes. One model writes the change in a separate Git worktree. Tests run there, then a model from another provider reviews the diff. You decide whether to apply it.

## Quick start

Try the router with sample quotas. You need Git and Python 3.11 or later. The demo runs offline after cloning. It skips logins, live quota checks and model calls, and creates no worktree.

```bash
git clone https://github.com/JuanWithJunJie/multi-agent-dev.git
cd multi-agent-dev
./bin/madc demo examples/sqlbot-task.md --gpt 80 --gemini 65
```

On Windows, use PowerShell for the last command.

```powershell
.\bin\madc.ps1 demo examples\sqlbot-task.md --gpt 80 --gemini 65
```

The numbers are **remaining quota percentages**. With the bundled policy and [sample task](examples/sqlbot-task.md), look for these fields in the JSON.

| Codex / Gemini | Status | Who does the work |
| --- | --- | --- |
| 80 / 65 | `READY` | Codex writes, Antigravity (`agy`) reviews. |
| 10 / 8 | `NEED_PAID_PERMISSION` | The router proposes DeepSeek as writer and reserves Codex for review. |
| 5 / 4 | `WAIT` | Neither native account has enough quota to review. |

Swap the percentages and rerun the demo to see the roles change. A preview never authorizes a paid run.

## Run a task

For real work you need Git 2.35+, Python 3.11+, Node.js and npm. Install and sign in to the native `codex` and `agy` CLIs. Check the model IDs in the [routing policy](src/multi_agent_dev/policy.json) against your Broco roster.

### Install

From the cloned directory on macOS or Linux, install the CLI and its runtime tools.

```bash
python3 -m venv .venv
source .venv/bin/activate
python -m pip install -e .
./bin/madc setup
```

Setup installs Broco 1.4.1 and Pi 1.12.0 under `MADC_STATE`. The [Windows installer](#windows-native-install) handles these steps on Windows.

### Your first patch

Switch to the root of a **clean target repository**. Here is an example for a Python project with pytest installed. Replace the test command with the one your project uses.

```bash
multi-agent --no-deepseek --test "python -m pytest -q" "Fix the empty search results view and add a regression test"
```

The example stays on native subscriptions. Without `--no-deepseek`, the wrapper can use a configured paid writer when native quota is tight. See [DeepSeek fallback](#deepseek-fallback) before enabling it.

1. **Plan.** Codex reads the project. The CLI prints the proposed plan, difficulty and test command.
2. **Write and test.** Broco checks quota and starts the writer in a separate worktree. The test command runs against the change.
3. **Review.** A different model family checks the patch independently. DeepSeek can only write. The dispatcher verifies the review, test evidence and patch.
4. **Decide.** Inspect `approved.patch`. Press Enter to keep it unapplied or answer `y` to apply it to the main worktree. The CLI leaves committing and pushing to you.

## Common commands

| Goal | Option |
| --- | --- |
| Ask Codex for a plan without starting the writer | `--dry-run` still invokes planning. Use `madc demo` for offline routing. |
| Set the task size | `--level simple`, `--level normal` or `--level hard` |
| Choose the test suite | `--test "pytest -q tests/test_auth.py"` is split into arguments without shell evaluation. |
| Keep the run on native accounts | `--no-deepseek` |
| Apply a verified patch without the final prompt | `--yes` |

<details>
<summary>Inspect the dispatcher and resume a ticket</summary>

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

</details>

## Windows native install

The repository includes native PowerShell launchers and a one-click installer. Windows support uses a file lock implemented with the standard library, so WSL is not required for this path.

Run the installer in PowerShell from the cloned directory.

~~~powershell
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

To check dependencies without installing, run the following command.

~~~powershell
.\install.ps1 -CheckOnly
~~~

To migrate from an exported state or another checkout, pass its directory. Policy files and non-secret metadata are copied by default. Pi and Broco directories are skipped unless the explicit secret migration switch is provided.

~~~powershell
.\install.ps1 -MigrateFrom C:\backup\multi-agent-dev
.\install.ps1 -MigrateFrom C:\backup\multi-agent-dev -IncludeSecrets
~~~

The migration writes `migration.json` under the Windows state directory. Task worktrees are not copied because their paths and Git metadata are machine-specific.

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

The default `multi-agent` command allows the router to request DeepSeek when native quotas cannot reserve a writer and an independent reviewer. Use `--no-deepseek` to disable that path for a run. The lower-level `madc run` requires an explicit `--allow-deepseek` for paid fallback.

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

Worktrees isolate edits. Recheck tests and review policy in CI before merging.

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

Contribution guidance is in [CONTRIBUTING.md](CONTRIBUTING.md). The project uses the [MIT license](LICENSE).

---

[Jero](https://github.com/JuanWithJunJie) · [Architecture](docs/architecture.md) · To see when a coding agent needs you on macOS, try [NotchPulse](https://github.com/JuanWithJunJie/NotchPulse).
