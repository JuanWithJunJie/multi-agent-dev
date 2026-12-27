# Contributing

## Local checks

Run the same checks as CI:

~~~bash
python3 -m py_compile src/multi_agent_dev/*.py
PYTHONPATH=src python3 -B -m unittest discover -s tests -v
~~~

Windows checks can be run from PowerShell after the repository is installed.

~~~powershell
.\install.ps1 -CheckOnly
.\bin\multi-agent.ps1 --help
.\bin\madc.ps1 demo examples\sqlbot-task.md --gpt 80 --gemini 65
~~~

## Changes to routing policy

Keep model IDs exact and verify them against the current Broco roster. Do not commit credentials, local state, retained worktrees, or Magpie configuration.

## Pull requests

Describe the routing behavior changed, the test command used, and whether writer and reviewer remain on different model families.
