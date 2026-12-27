#!/usr/bin/env python3
"""One-command planning, dispatch, testing, review, and patch acceptance."""

from __future__ import annotations

import argparse
import datetime as dt
import os
import re
import subprocess
import sys
from pathlib import Path


PROJECT_ROOT = Path(__file__).resolve().parents[2]
STATE = Path(
    os.environ.get("MADC_STATE", Path(os.environ.get("XDG_STATE_HOME", Path.home() / ".local/state")) / "multi-agent-dev")
).resolve()
DEFAULT_MADC = PROJECT_ROOT / "bin" / ("madc.ps1" if os.name == "nt" else "madc")
MADC = Path(os.environ.get("MADC_MB", DEFAULT_MADC)).resolve()


def manager_command(*args: str) -> list[str]:
    if MADC.is_file():
        if os.name == "nt" and MADC.suffix.casefold() == ".ps1":
            return ["powershell.exe", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", str(MADC), *args]
        return [str(MADC), *args]
    return [sys.executable, "-m", "multi_agent_dev.dispatch", *args]


def manager_env() -> dict[str, str]:
    env = os.environ.copy()
    env.setdefault("MADC_STATE", str(STATE))
    env.setdefault("MB_STATE", str(STATE))
    env.setdefault("BROCO_HOME", str(STATE / "broco"))
    env.setdefault("PI_CODING_AGENT_DIR", str(STATE / "pi"))
    env.setdefault("PI_OFFLINE", "1")
    env["PATH"] = str(STATE / "tools" / "node_modules" / ".bin") + os.pathsep + env.get("PATH", "")
    return env


def fail(message: str) -> int:
    print(f"HOLD {message}", file=sys.stderr)
    return 2


def git_root() -> Path:
    result = subprocess.run(
        ["git", "rev-parse", "--show-toplevel"],
        cwd=Path.cwd(),
        capture_output=True,
        text=True,
    )
    if result.returncode != 0:
        raise RuntimeError("当前目录不在 Git 仓库中")
    return Path(result.stdout.strip()).resolve()


def git_status(root: Path) -> str:
    result = subprocess.run(
        ["git", "status", "--porcelain", "--untracked-files=normal"],
        cwd=root,
        capture_output=True,
        text=True,
        check=True,
    )
    return result.stdout.strip()


def detect_test(root: Path) -> str:
    cache = STATE / "uv-cache"
    if (root / "tests").is_dir() and (
        (root / "pyproject.toml").is_file() or (root / "backend" / "pyproject.toml").is_file()
    ):
        return f"env UV_CACHE_DIR={cache} uv run --no-project --python 3.11 --with pytest pytest -q tests"
    if (root / "pyproject.toml").is_file():
        return f"env UV_CACHE_DIR={cache} uv run --no-project --python 3.11 --with pytest pytest -q"
    if (root / "package.json").is_file():
        return "npm test"
    if (root / "frontend" / "package.json").is_file():
        return "npm --prefix frontend run build"
    if (root / "Makefile").is_file():
        text = (root / "Makefile").read_text(errors="replace")
        if re.search(r"^test\s*:", text, re.MULTILINE):
            return "make test"
    return "python3 -B -m unittest -q"


def classify_level(requirement: str) -> str:
    if len(requirement) > 1500 or re.search(
        r"鉴权|权限|认证|支付|安全|迁移|架构|跨模块|分布式|并发|事务|重构|"
        r"\b(auth\w*|security|payments?|migrat\w*|concurren\w*|refactor\w*|architect\w*)\b",
        requirement,
        re.IGNORECASE,
    ):
        return "hard"
    if len(requirement) <= 240 and re.search(
        r"错别字|拼写|注释|文案|标点|格式化|改名|文档|\b(typos?|readme|comments?|docs?)\b",
        requirement,
        re.IGNORECASE,
    ):
        return "simple"
    return "normal"


def structure_summary(root: Path) -> str:
    result = subprocess.run(
        ["git", "ls-files"],
        cwd=root,
        capture_output=True,
        text=True,
        check=True,
    )
    rows = []
    for item in result.stdout.splitlines():
        parts = item.split("/")
        if len(parts) <= 2:
            rows.append(item)
    if not rows:
        rows = result.stdout.splitlines()[:80]
    return "\n".join(rows[:120])


def make_plan(root: Path, requirement: str, test_command: str) -> tuple[str, str]:
    prompt = f"""你是只读的软件工程规划者。不要修改文件，不要运行会改变仓库的命令。
请为下面的开发需求生成一份简洁、可执行的实现计划，包含：目标、受影响文件、实现步骤、测试策略、风险与回滚边界。
不要编写补丁，不要批准代码。

项目根目录：{root}
项目结构摘要：
{structure_summary(root)}

用户需求：
{requirement}

候选验收命令：
{test_command}
"""
    result = subprocess.run(
        [
            "codex",
            "exec",
            "--ephemeral",
            "--sandbox",
            "read-only",
            "-m",
            "gpt-6.3-astra",
            "-C",
            str(root),
            "-",
        ],
        input=prompt,
        capture_output=True,
        text=True,
        timeout=900,
    )
    plan = result.stdout.strip()
    if result.returncode == 0 and plan:
        return "codex/gpt-6.3-astra", plan
    fallback = (
        "1. 阅读与需求相关的现有实现和测试。\n"
        "2. 只修改完成需求所需的源文件，保留现有接口和行为。\n"
        "3. 运行候选验收命令，记录失败原因并修复实现。\n"
        "4. 交给另一家模型独立检查范围、回归和测试证据。"
    )
    return "local-safe-fallback", fallback


def write_task(root: Path, requirement: str, plan_provider: str, plan: str, test_command: str) -> Path:
    task_dir = STATE / "local" / "tasks"
    task_dir.mkdir(mode=0o700, parents=True, exist_ok=True)
    stamp = dt.datetime.now().strftime("%Y%m%d-%H%M%S")
    path = task_dir / f"task-{stamp}.md"
    content = f"""原始需求如下。

{requirement}

项目根目录：{root}

自动规划来源：{plan_provider}
自动规划：
{plan[:16000]}

验收命令：{test_command}

执行约束：
- 只在隔离 worktree 中实现需求。
- 只修改需求所需的源文件，不修改测试来规避失败。
- 不提交、推送、合并或更改 Git 配置。
- 完成后运行验收命令，并保留真实测试证据。
"""
    path.write_text(content)
    os.chmod(path, 0o600)
    return path


def stream(command: list[str], cwd: Path) -> int:
    process = subprocess.Popen(
        command,
        cwd=cwd,
        env=manager_env(),
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
    )
    assert process.stdout is not None
    for line in process.stdout:
        print(line, end="")
    return process.wait()


def parse_ticket(text: str) -> str | None:
    matches = re.findall(r"工单\s+(mb-[0-9a-f]{12})", text)
    return matches[-1] if matches else None


def main() -> int:
    parser = argparse.ArgumentParser(description="统一多模型协作开发命令")
    parser.add_argument("requirement", nargs="*", help="一句话需求。省略时从终端读取")
    parser.add_argument("--level", choices=("simple", "normal", "hard"))
    parser.add_argument("--test", help="覆盖自动发现的测试命令")
    parser.add_argument("--no-deepseek", action="store_true", help="本次不允许 DeepSeek 后备")
    parser.add_argument("--dry-run", action="store_true", help="只规划和预览，不派工")
    parser.add_argument("--yes", action="store_true", help="审批通过后自动应用补丁")
    args = parser.parse_args()

    requirement = " ".join(args.requirement).strip()
    if not requirement:
        requirement = input("需求：").strip()
    if not requirement:
        return fail("需求为空")

    try:
        root = git_root()
        dirty = git_status(root)
        if dirty:
            return fail("主工作区有未提交改动，请先保存或提交后再派工。\n" + dirty)
        test_command = args.test or detect_test(root)
        level = args.level or classify_level(requirement)
        print(f"项目：{root}")
        print(f"测试：{test_command}")
        print(f"难度：{level}")
        print("规划中：Codex 只读规划会话")
        plan_provider, plan = make_plan(root, requirement, test_command)
        print(f"规划来源：{plan_provider}")
        print(plan)
        task = write_task(root, requirement, plan_provider, plan, test_command)
        if args.dry_run:
            print(f"任务文件：{task}")
            return 0

        plan_command = manager_command("plan", str(task))
        plan_command += ["--level", level]
        print("\n调度预览：")
        if stream(plan_command, root) != 0:
            return 2

        run_command = manager_command("run", str(task))
        run_command += ["--level", level]
        if not args.no_deepseek:
            run_command.append("--allow-deepseek")
        run_command += ["--test", test_command]
        print("\n开始写入、测试和交叉 Review：")
        process = subprocess.Popen(
            run_command,
            cwd=root,
            env=manager_env(),
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            text=True,
        )
        output = []
        assert process.stdout is not None
        for line in process.stdout:
            output.append(line)
            print(line, end="")
        return_code = process.wait()
        ticket = parse_ticket("".join(output))
        if return_code != 0 or not ticket:
            return fail("派工未完成，请根据上面的工单状态处理")

        patch = STATE / "local" / "runs" / ticket / "approved.patch"
        verify_command = manager_command("verify", ticket)
        if stream(verify_command, root) != 0 or not patch.is_file():
            return fail("工单没有生成可应用的 approved.patch")

        print(f"\n已通过独立 Review。补丁：{patch}")
        if args.yes:
            answer = "y"
        else:
            try:
                answer = input("现在应用补丁到主工作区吗？[y/N] ").strip().lower()
            except EOFError:
                answer = "n"
        if answer in {"y", "yes"}:
            subprocess.run(["git", "apply", "--check", str(patch)], cwd=root, check=True)
            subprocess.run(["git", "apply", str(patch)], cwd=root, check=True)
            print("补丁已应用。未提交或推送。")
        else:
            print("保留补丁未应用。")
        return 0
    except (OSError, subprocess.SubprocessError, RuntimeError, ValueError) as exc:
        return fail(str(exc))


if __name__ == "__main__":
    raise SystemExit(main())
