# Removing Claude session links from the history

Audit finding LIC-2. The owner runs this once, by hand, after the audit branch is merged into `main`. Nothing here
is automatic, and nothing is pushed without these steps.

**Done on 2026-09-26** with the owner's permission: 72 messages changed, 228 of 249 commit ids changed, every file tree
identical, no session link left. Backups: `~/Leaf-backup-20260926.git` and `~/Leaf-backup-20260926.bundle` (since deleted, at the
owner's request on 2026-10-17). The steps
below are kept for reference.

**Audit LIC-4 (2026-10-02):** the script now also removes `Co-Authored-By: Claude <model> <noreply@anthropic.com>`
lines, which the first rewrite kept. A dry run on a mirror of the repository changed 242 messages, every commit id
(the first commit carries such a line), and nothing else: every message equals the original without those lines, with
authors, dates and trees unchanged; git filter-repo also pointed the one commit id quoted in a message ("This reverts
commit …") at that commit's new id. **Done on 2026-10-02** with the owner's permission, from this clone (with `main` and the branch merged into it):
242 messages, 365 of 365 commit ids, every file tree identical; `main` and `pre-audit-baseline` force-pushed with
`--force-with-lease`. Backups: `~/Leaf-backup-20261002.git` and `.bundle` (GitHub before the push), `~/Leaf-local-20261002.bundle` (this clone before the rewrite), old → new ids in `~/Leaf-backup-20261002.commit-map`. All of these were deleted at the owner's request on 2026-10-17.

## What changes

- **Found:** 72 of the 98 commits on `main` (from `d80363f`, 2026-09-17, to `4041f08`, 2026-09-21) end with one line
  of exactly this form, and no other line anywhere mentions a session:

  ```
  Claude-Session: https://claude.ai/code/session_<letters and digits>
  ```

  Commits made since then carry no such line: `.claude/settings.json` turns the attribution off, and a
  `commit-msg` hook refuses it: the owner's Mac-wide one since 2026-10-10, which replaced the project's
  `scripts/git-hooks/commit-msg` ([ADR-0016](../adr/0016-commit-message-check.md)).
- **Removed:** only that line, and blank lines it leaves at the very end of a message (since LIC-4, Claude's
  `Co-Authored-By` lines too). Files, authors, dates, branch names and tag names stay.
- **Commit ids:** every rewritten commit and every commit after it gets a new id. In the dry run on 2026-09-26, 72
  messages changed and 222 of 243 commit ids changed.

## Dry run (done on 2026-09-26)

`scripts/maintenance/strip-session-links.sh /Users/qw5xr/projects/Leaf <temporary dir>` found and proved the
following:

- no `claude.ai/code/session` is left in any message (`git log --all --grep`);
- `main`, `audit/opus-5.5` and `pre-audit-baseline` point at the same file trees as before;
- all 243 messages differ from the originals only by the removed line;
- the source repository was not changed.

## Steps for the owner

1. **Prepare.** Merge the audit branch into `main` and push as usual. Make sure nobody has unpushed work, because
   every clone will need the new history. Close or merge open pull requests; their base commits will change.

2. **Back up.** Take a full mirror and a single-file bundle of what GitHub has now, and keep both until you are sure:

   ```sh
   git clone --mirror https://github.com/qarge/Leaf.git ~/Leaf-backup-$(date +%Y%m%d).git
   git -C ~/Leaf-backup-*.git bundle create ~/Leaf-backup-$(date +%Y%m%d).bundle --all
   git bundle verify ~/Leaf-backup-*.bundle
   ```

3. **Rewrite in a new mirror.** The script clones GitHub into a directory that must not exist yet and rewrites only
   that copy. Your working repository and GitHub are untouched until step 6.

   ```sh
   brew install git-filter-repo          # once; MIT
   scripts/maintenance/strip-session-links.sh https://github.com/qarge/Leaf.git ~/Leaf-rewrite.git
   ```

   It must end with `session-link lines left: 0` and `every branch and tag points at the same file tree as before`,
   and exit 0. Write down the path of the `commit-map` it prints; step 7 needs it.

4. **Check again yourself:**

   ```sh
   git --git-dir ~/Leaf-rewrite.git log --all --oneline --grep='claude.ai/code/session'     # prints nothing
   git --git-dir ~/Leaf-rewrite.git rev-parse main^{tree}
   git --git-dir ~/Leaf-backup-*.git rev-parse main^{tree}                                   # the same id
   ```

5. **Branch protection on GitHub.** If `main` is protected against force pushes (Settings → Branches, or Settings →
   Rules → Rulesets), allow force pushes for this one push, or turn the rule off briefly. Note what you changed.

6. **Push the new history.** git filter-repo removes the `origin` remote on purpose, so add it back. Push branches
   and tags; do not use `--mirror`, because GitHub refuses its read-only `refs/pull/*`.

   ```sh
   cd ~/Leaf-rewrite.git
   git remote add origin https://github.com/qarge/Leaf.git
   git push --force --all origin
   git push --force --tags origin
   ```

   Then turn branch protection back to what it was.

7. **Update the hashes in the documents.** Only `docs/audit/AUDIT-2026-09-22.md` quotes commit ids (74 commits, 79
   mentions). In a fresh clone of the new history:

   ```sh
   git clone https://github.com/qarge/Leaf.git ~/Leaf-new && cd ~/Leaf-new
   scripts/maintenance/update-hash-references.sh <commit-map from step 3> docs/audit/AUDIT-2026-09-22.md
   git diff                                   # only hashes change
   git commit -am "docs(audit): point commit ids at the rewritten history" && git push
   ```

   In the dry run all 79 mentions were updated and every new id resolved.

8. **Every other clone** (including `~/projects/Leaf`) still has the old history. Re-clone and delete the old one
   once nothing unpushed is left in it. To keep a clone instead, for each branch without local work:

   ```sh
   git fetch origin --force --tags --prune --prune-tags
   git checkout main && git reset --hard origin/main
   ```

   Branches with unpushed work need `git rebase --onto origin/<branch> <old base> <branch>`. Forks and anyone else's
   clones keep the old history until they do the same. Clones need no hook set up: the commit check is the owner's
   Mac-wide one (ADR-0016).

9. **Afterwards.** Old commit ids may stay reachable on GitHub for a while (cached pages, pull request refs); GitHub
   Support can purge them if that matters. Delete the backup only when you are sure.
