# CLI reference

This page documents the two command layers.

- `multi-agent` is the user-facing command. It plans the request, calls the dispatcher, verifies the approved patch, and asks whether to apply it.
- `madc` is the lower-level dispatcher. It exposes routing previews and task recovery commands.

Run commands from the target Git repository unless a path is explicitly passed.

## Windows installation

From PowerShell in a cloned checkout:

~~~powershell
Set-ExecutionPolicy -Scope Process Bypass
.\install.ps1
~~~

The installer performs dependency checks, creates `.venv`, adds `.venv\Scripts` to the user PATH, installs the package, installs the Broco and Pi runtime tools under the private state directory, and copies the Skill into the Windows Codex skills directory.

Use `-CheckOnly` to validate the machine without installing runtime tools.

~~~powershell
.\install.ps1 -CheckOnly
~~~

Use `-MigrateFrom` with a previously exported repository or state directory. The default migration copies policy and non-secret metadata. `-IncludeSecrets` also copies the `pi` and `broco` directories. Only use that switch for a private, trusted source.

~~~powershell
.\install.ps1 -MigrateFrom C:\backup\multi-agent-dev
.\install.ps1 -MigrateFrom C:\backup\multi-agent-dev -IncludeSecrets
~~~

The native launchers are `bin\multi-agent.ps1` and `bin\madc.ps1`. They choose the repository virtual environment automatically and fall back to the Python launcher on `PATH`.

Restart PowerShell and Codex after installation so the updated PATH and Skill discovery are applied.

## `multi-agent`

~~~text
multi-agent [--level simple|normal|hard] [--test COMMAND]
            [--no-deepseek] [--dry-run] [--yes] [REQUIREMENT ...]
~~~

If `REQUIREMENT` is omitted, the command reads one line from standard input.

### Options

| Option | Meaning |
| --- | --- |
| `--level LEVEL` | Override automatic difficulty classification. |
| `--test COMMAND` | Override test discovery. The command is split with Python `shlex` and does not use shell evaluation. |
| `--no-deepseek` | Keep the run on native Codex and agy. |
| `--dry-run` | Run planning and write a task file without dispatching a writer. |
| `--yes` | Apply the verified patch without asking at the end. |
| `-h`, `--help` | Show built-in help. |

Examples

~~~bash
multi-agent "增加 CSV 导出并补充测试"
multi-agent --level hard "迁移鉴权中间件"
multi-agent --test "pytest -q tests/test_auth.py" "修复登录错误"
multi-agent --dry-run "整理 README"
multi-agent --no-deepseek "修复一个简单 bug"
multi-agent --yes "增加一个 API 参数"
~~~

The wrapper stops before dispatch when the main worktree has uncommitted changes. It also stops when the approved patch is missing, tests fail, or independent review is unavailable.

## `madc`

~~~text
madc {init-pi,check-pi,demo,plan,run,review,verify,batch} ...
~~~

The `bin/madc` wrapper sets private state paths and the local tool path before invoking the Python dispatcher. Prefer the wrapper over `python src/multi_agent_dev/dispatch.py`.

### `madc demo`

Offline routing preview. It does not read live quotas, start a worktree, or call a model.

~~~text
madc demo TASK_FILE --gpt PERCENT --gemini PERCENT [--level LEVEL]
~~~

`TASK_FILE` contains the natural-language request. The output is JSON with the selected writer, reviewer, thresholds, and status. This is useful for checking policy behavior in CI or before configuring logins.

~~~bash
./bin/madc demo examples/sqlbot-task.md --gpt 80 --gemini 65
~~~

### `madc plan`

Read a task file, refresh native quotas, and print the routing plan. No writer is dispatched.

~~~text
madc plan TASK_FILE [--level simple|normal|hard]
~~~

### `madc run`

Dispatch the writer in an isolated worktree, run tests, and start a blind review from the other native vendor.

~~~text
madc run TASK_FILE --test COMMAND [--level simple|normal|hard]
            [--allow-deepseek]
~~~

`--allow-deepseek` permits DeepSeek to write when the native pair cannot satisfy both thresholds. DeepSeek remains ineligible for review. Without the flag, the dispatcher returns `HOLD` instead of using the paid fallback.

### `madc review`

Resume review for a retained ticket after a temporary quota or provider problem.

~~~bash
./bin/madc review mb-xxxxxxxxxxxx
~~~

The ticket must belong to the current repository and the main worktree must still be at the recorded base commit.

### `madc verify`

Re-check the approved state, test evidence, reviewer identity, and patch hash. The command prints the `approved.patch` path when all checks pass.

~~~bash
./bin/madc verify mb-xxxxxxxxxxxx
~~~

### `madc batch`

Run two independent tasks in parallel. The command reserves both writer and reviewer roles before dispatch and never uses DeepSeek.

~~~text
madc batch TASK_FILE_A TASK_FILE_B --test COMMAND
~~~

Use this only for tasks that do not edit overlapping files or depend on each other's output.

### `madc init-pi`

Create the private Pi configuration for the local Magpie gateway. The gateway key is entered without echo and the command refuses to overwrite an existing file.

~~~bash
./bin/madc init-pi
~~~

### `madc check-pi`

Check that the local gateway key exposes exactly the configured DeepSeek model. No inference request is sent.

~~~bash
./bin/madc check-pi
~~~

## Test command rules

The dispatcher requires an explicit test command for `madc run` and discovers one for `multi-agent` when `--test` is absent. The value is split into arguments with `shlex.split`. Shell operators, pipes, redirects, and command substitution are not interpreted.

Use an `env` prefix when a test needs an environment variable.

~~~bash
multi-agent --test "env APP_ENV=test pytest -q" "补充 API 测试"
~~~

## Environment variables

The wrapper supplies safe defaults. Override them when several checkouts share one machine.

| Variable | Default | Purpose |
| --- | --- | --- |
| `MADC_STATE` | `$XDG_STATE_HOME` or `$HOME/.local/state/multi-agent-dev` | Private runtime state, tools, tasks, and retained worktrees. |
| `MB_STATE` | `$MADC_STATE` | Dispatcher state root. |
| `BROCO_HOME` | `$MADC_STATE/broco` | Broco home directory. |
| `PI_CODING_AGENT_DIR` | `$MADC_STATE/pi` | Pi configuration directory. |
| `PI_OFFLINE` | `1` | Keeps Pi in the local gateway setup used by this project. |
| `MADC_MB` | repository `bin/madc` | Alternate dispatcher wrapper. |

Do not place provider keys in the repository. Native subscription routing also rejects API override variables such as `OPENAI_API_KEY`, `CODEX_API_KEY`, `GEMINI_API_KEY`, and `GOOGLE_API_KEY`.

## Exit status and output

- `0` means the requested phase completed.
- `2` means `HOLD` or a validation failure. The message explains which invariant or prerequisite stopped the run.

The dispatcher emits JSON for routing plans and verification results. The user-facing wrapper also prints human-readable progress and paths. Runtime state is intentionally kept outside the target repository.

