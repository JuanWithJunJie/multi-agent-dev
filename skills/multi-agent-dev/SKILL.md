---
name: multi-agent-dev
description: Use this skill whenever a user asks for multi-model coding, automatic planning, quota-aware model routing, DeepSeek fallback, isolated implementation, or cross-vendor code review. It turns one coding requirement into a plan, writer task, tests, independent review, and an approved patch.
compatibility: Requires the multi-agent CLI from this repository, Git, native Codex and agy CLIs, Broco, and optional Magpie for DeepSeek fallback.
---

# Multi-agent development

Use the repository's multi-agent CLI as the single entry point. Keep the user's requirement intact and run it from the target Git repository.

~~~bash
multi-agent "<user requirement>"
~~~

On Windows, the installer adds the virtual-environment Scripts directory to the user PATH. Restart Codex after installation. If the command is not found, run the request from a PowerShell session where the checkout's `.venv\Scripts` directory is on PATH.

The command performs read-only Codex planning, test-command discovery, quota-aware routing, isolated worktree implementation, tests, a different-vendor blind review, patch verification, and an apply prompt.

Use these options when needed:

- --level simple, normal, or hard
- --test to override test discovery
- --no-deepseek to keep the run on native subscriptions
- --dry-run to plan without writing
- --yes to apply an approved patch automatically

Before execution, report the target repository and test command. Do not manually call the individual models for the same task because that bypasses quota accounting and cross-review checks.

The main worktree must be clean. If it is dirty, report the blocking files and ask the user to commit or stash them. Never reset, stash, or overwrite user changes automatically.

After completion, report the planner, writer, reviewer, test result, review verdict, approved patch path, and whether it was applied. Do not claim success when the CLI returns HOLD, tests fail, or independent review is missing.

