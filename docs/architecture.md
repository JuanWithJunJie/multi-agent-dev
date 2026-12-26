# Architecture

## Request flow

1. The CLI accepts one user requirement.
2. A read-only Codex session produces a plan.
3. The router classifies difficulty and reads native quotas from Broco.
4. A writer is selected from Codex, agy, or the explicit DeepSeek fallback.
5. Broco starts the writer in an isolated Git worktree.
6. The supplied test command runs in that worktree.
7. Broco starts a blind reviewer from a different vendor in the same worktree.
8. The router validates the reviewer response, test evidence, model identity, base commit, and patch hash.
9. The approved patch is exported. The CLI asks before applying it to the main worktree.

## State and trust boundaries

Repository source lives in this checkout. Runtime state lives under MADC_STATE and contains Broco databases, task records, retained worktrees, Pi configuration, and the optional local gateway key. Runtime state must stay private and must never be committed.

The router checks native login status, fresh quota timestamps, provider families, model IDs, and local Magpie model exposure. It does not claim to verify a provider's hidden model weights. Git worktrees isolate edits and review context. They do not provide a security sandbox.

## Routing rules

For each difficulty level, the policy reserves enough remaining quota for both implementation and independent review. The writer and reviewer must come from different model families. When native pairs are unavailable, DeepSeek may write only when the caller passes the explicit paid fallback flag. DeepSeek is never a reviewer.

## Extension points

- Add a provider adapter in the roster and identity checks.
- Add a project-specific test detector in the CLI.
- Add a policy profile for a different model catalog.
- Add CI checks that rerun tests and require an approved patch hash before merge.

