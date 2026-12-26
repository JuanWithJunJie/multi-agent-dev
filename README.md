# multi-agent-dev

Quota-aware multi-model coding for native Codex, Antigravity (agy), and an optional DeepSeek fallback through Magpie.

The project keeps planning, implementation, testing, and review in separate roles:

~~~text
Codex read-only planner
        |
quota router
   /           \
Codex or agy writer
        |
isolated Git worktree + tests
        |
different-vendor reviewer
        |
approved.patch -> human confirmation -> apply
~~~

## What the MVP does

- Accepts one natural-language coding requirement through a CLI or Codex Skill.
- Uses a read-only Codex planning pass.
- Classifies task difficulty as simple, normal, or hard.
- Reads fresh native quotas through Broco.
- Assigns a writer and a different-vendor reviewer.
- Uses Git worktrees so the main worktree stays untouched during execution.
- Runs the caller-provided or auto-detected test command.
- Supports DeepSeek as an explicit fallback writer through a local Magpie gateway.
- Exports and verifies an approved.patch.
- Prompts before applying the patch.

The writer and reviewer are never the same model family. DeepSeek can write, but it is never selected as the reviewer.

## Requirements

- macOS or Linux
- Python 3.11+
- Git 2.35+
- Node.js and npm
- Native codex and agy CLIs with their own logins
- Broco 1.4.1 and Pi 1.12.0, installed by bin/madc setup
- Magpie only when DeepSeek fallback is enabled

## Install from a checkout

~~~bash
git clone https://github.com/<your-account>/multi-agent-dev.git
cd multi-agent-dev
python3 -m venv .venv
.venv/bin/pip install -e .
bin/madc setup
~~~

The command stores Broco, Pi, credentials, logs, worktrees, and task state under the user's local state directory. Set MADC_STATE to choose another private directory.

Register a target project once:

~~~bash
cd /path/to/project
/path/to/multi-agent-dev/bin/madc broco init \
  --allow codex,agy,pi:magpie \
  --default-worker codex \
  --concurrency 2 \
  --no-agents-md
~~~

## Use it

From a clean Git worktree:

~~~bash
cd /path/to/project
/path/to/multi-agent-dev/bin/multi-agent "修复登录失败次数限制，并通过相关测试"
~~~

The command prints the plan, selected models, tests, review result, and patch path. It asks before applying an approved patch.

Useful options:

~~~bash
# Preview only
multi-agent --dry-run "重构权限校验"

# Force a difficulty level
multi-agent --level hard "迁移鉴权中间件"

# Override test discovery
multi-agent --test "pytest -q tests/test_auth.py" "修复登录错误"

# Keep the run on native subscriptions
multi-agent --no-deepseek "修复一个简单 bug"

# Apply an approved patch without an interactive prompt
multi-agent --yes "增加一个 API 参数"
~~~

The test value is split into argv without shell evaluation. Use env NAME=value command ... when a test needs an environment variable.

## DeepSeek fallback

The unified multi-agent command allows DeepSeek as a fallback by default. Pass --no-deepseek to keep a run on native subscriptions. The router only chooses DeepSeek when native subscriptions cannot reserve both a writer and an independent reviewer. Configure Magpie first:

~~~bash
magpie provider add deepseek -
magpie provider models deepseek deepseek-flash
magpie daemon install --no-web --no-tls
~~~

Create a gateway key restricted to the single model and initialize Pi with that local gateway key. Never commit provider keys, gateway keys, local state, or models.json.

## Policy

The default policy lives in src/multi_agent_dev/policy.json.

| Level | Writer minimum | Reviewer minimum |
|---|---:|---:|
| simple | 7% | 5% |
| normal | 15% | 8% |
| hard | 30% | 15% |

Adjust model IDs only after checking the current Broco roster. The router rejects stale quota data, API overrides, unready workers, self-review, and paid review.

## Codex Skill

The repository includes skills/multi-agent-dev/SKILL.md. Copy it into your Codex skills directory or reference the checkout from your local Skill setup. Then invoke:

~~~text
$multi-agent-dev 实现一个小功能并交叉 review
~~~

## Development

~~~bash
PYTHONPATH=src python3 -B -m unittest discover -s tests -v
python3 -m py_compile src/multi_agent_dev/*.py
~~~

## Security boundaries

This tool runs agents and test commands with the current user's permissions. Use it only with trusted repositories. Keep secrets in native login stores or Magpie's private configuration. The project does not send secrets to reviewers and never stores credentials in Git.

The approval flow is a patch gate, not a permissions boundary. A protected CI check should re-run tests and review policy before merging into a shared branch.

## License

MIT

