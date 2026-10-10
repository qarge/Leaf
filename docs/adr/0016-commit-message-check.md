# ADR-0016: Commit messages are checked by the owner's Mac-wide git hooks, not by a hook in this repository

**Status:** Accepted, 2026-10-10. The owner retired the project's own hook.

## Context
The owner's rule (audits LIC-2 and LIC-3): no commit message or pull request description links to a Claude session
or credits Claude as a co-author. From 2026-09-26 Leaf enforced it in two places: `.claude/settings.json` turned
Claude Code's attribution off, and `scripts/git-hooks/commit-msg` refused such messages once
`scripts/install-git-hooks.sh` had pointed a clone's `core.hooksPath` at it. On 2026-10-10 the owner put the same
check on their Mac for every repository. Leaf's hook then only repeated it, as one more copy of the rule to keep in
step.

## Decision
- **The git check lives outside the repository**, in the owner's `~/.gitconfig`, as config-based hooks (Git 2.54 or
  later; the Mac's Homebrew and Apple git both qualify):

  ```
  [hook "no-claude-attribution-msg"]
  	event = commit-msg
  	command = ~/.config/git/hooks/no-claude-attribution commit-msg
  [hook "no-claude-attribution-push"]
  	event = pre-push
  	command = ~/.config/git/hooks/no-claude-attribution pre-push
  ```

  - `commit-msg` refuses a message with a `claude.ai` (or `claude.com`) `/code/session` link, a `Claude-Session:`
    line, or a `Co-Authored-By:` line naming Claude or anthropic.com, and names the lines. Human co-authors pass.
  - `pre-push` refuses to send a commit carrying such a line that no remote has yet. That catches commits made
    without `commit-msg`: `--no-verify`, rebase, cherry-pick, `commit-tree`.
  - Config-based hooks run in every repository next to the repository's own hooks, whatever its `core.hooksPath`,
    so nothing is installed per clone.
- **Claude Code is held to it on the Mac** by `~/.claude/settings.json`: attribution off, and a guard
  (`~/.claude/hooks/guard-git-hooks.py`) that refuses git commands which skip hooks (`--no-verify`, `commit -n`,
  `-c hook.*`, `git config hook.*`).
- **`.claude/settings.json` stays in Leaf**, with the same attribution block, on purpose: it travels with the
  repository, so Claude sessions that are not on the owner's Mac (claude.ai cloud sessions, another machine) also
  leave attribution out.
- **Removed:** `scripts/git-hooks/commit-msg`, `scripts/install-git-hooks.sh`, and `core.hooksPath` in the owner's
  clone. They are not missing: do not bring them back. A gap in the check is fixed in the global hook.

## Checking it
```sh
git hook list commit-msg   # lists no-claude-attribution-msg
git hook list pre-push     # lists no-claude-attribution-push
git commit --allow-empty -m test -m "Co-Authored-By: Claude <noreply@anthropic.com>"   # refused, with the line named
sh ~/.config/git/hooks/test-no-claude-attribution.sh   # the global setup's own tests
```

If the third command goes through, the global hooks are not set up on this Mac: undo it with `git reset HEAD~` and
tell the owner instead of adding a hook here.

## Rejected
- **Keeping both hooks:** two copies of one pattern to keep in step, and the global one does more (pushes, `claude.com`
  links, lower-case lines).
- **A global `core.hooksPath`:** a repository's own `core.hooksPath` (Leaf had one) overrides it, and it silences
  every repository's `.git/hooks`.

## Consequences
- The git check exists only where the owner's global config does. A clone elsewhere, a cloud session or a
  contributor has no git-side check, as before (the old hook also needed `scripts/install-git-hooks.sh` in each
  clone): `.claude/settings.json` and review cover them.
- A refused commit is fixed by removing the lines the hook names, never by skipping the hook.
