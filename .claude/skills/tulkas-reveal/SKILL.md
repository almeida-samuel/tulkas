---
name: tulkas-reveal
description: Take the current repository out of stealth mode - move what /tulkas-init --stealth kept in the untracked CLAUDE.local.md into the tracked guidance, and stop hiding the Tulkas files from git - once the operator approves. In a repository that is not in stealth mode, it only says so.
disable-model-invocation: true
---

# Reveal Tulkas in a Repository

The operator runs this in a repository prepared with `/tulkas-init --stealth` (the `tulkas-init` skill, **Stealth Mode**) to end up where `/tulkas-init` without the flag would have left it. You propose the changes and apply them **only after the operator approves**. You never commit. Cases are not touched: they run the same way before and after.

## 1. Check the Mode

Read `.claude/tulkas.json` at the root of the operator's checkout (from inside a case's worktree, that is the folder that holds `.tulkas/`). Unless it has `"stealth": true`, **say so and stop**, changing and proposing nothing:

- the file is there: the repository is not in stealth mode, and which context it uses;
- there is no file: the repository is not prepared for Tulkas; `/tulkas-init` does that.

## 2. Read

- `CLAUDE.local.md`: the Tulkas block, between `<!-- tulkas:start -->` and `<!-- tulkas:end -->`. Everything outside it is the operator's own. If the markers are missing, show which sections look like Tulkas's and ask; never guess.
- The tracked guidance: `CLAUDE.md`, or `AGENTS.md` in a repository guided by it.
- The file `git rev-parse --git-path info/exclude` names: the lines under `# Tulkas (stealth mode)`.
- The current branch, and the open cases (`metadata.json` without `closed_at`, in `.tulkas/worktrees/*/docs/tulkas/cases/*/` and `docs/tulkas/cases/*/`).

## 3. Propose

Present to the operator, as a list of concrete edits:

1. **Move** each section of the block into the tracked guidance, where it belongs: the Tulkas section whole, and each requirement in the section it completes (a new section only when none fits). Links that named a file (`CLAUDE.local.md#commands`) point to the section in its new place.
2. **Correct** the tracked guidance: each entry of `Corrections to CLAUDE.md` becomes an edit of the passage it corrects. Check first that the passage still says that; drop a correction that no longer applies, and say so. A correction about a competing skill becomes a sentence in the Tulkas section; removing the skill is not part of this.
3. **Stop hiding**: remove the lines under `# Tulkas (stealth mode)` from the exclude file, and add `.tulkas/` to `.gitignore` if nothing else ignores it. `/CLAUDE.local.md` stays excluded when the operator has notes of their own in it.
4. **Clean up**: remove the block from `CLAUDE.local.md`, and delete the file if nothing of the operator's is left in it (an `@AGENTS.md` line that `tulkas-init` added doesn't count, but stays while the file does). Remove `"stealth"` from `.claude/tulkas.json`; its other settings stay, `branch_prefix` included.

Keep the author's sections and wording outside these edits, and the table of contents in sync. Also say, when it applies:

- the checkout is on a case's branch (`branch` mode): the edits would mix with that case's work, so suggest switching to the base branch first;
- there are open cases: they carry on, but their worktrees get the revealed guidance only once it reaches their branch.

Wait for approval. The operator may approve all, some, or none. A section they don't want revealed stays in the block; the repository then stays in stealth mode, and you say so.

## 4. Apply

Apply exactly what was approved, in this order, so nothing is lost if a step fails:

1. Edit the tracked guidance. Re-read it and confirm that every approved section and correction is there.
2. Remove the block from `CLAUDE.local.md` (or delete the file).
3. Edit `.gitignore`, then the exclude file, then `.claude/tulkas.json`.
4. Run `git status --porcelain`: compared with before, only the tracked guidance, `.claude/tulkas.json`, and `.gitignore` may be new. `.tulkas/` and a `CLAUDE.local.md` with the operator's notes must not show.

## 5. Report

Show what changed (files and sections), and remind the operator that nothing was committed: a case's worktree is created from the base branch, so the guidance should be committed there before the next case.

## Boundaries

- Never commit, push, or create or switch branches.
- Never change anything other than the tracked guidance, `CLAUDE.local.md`, `.claude/tulkas.json`, `.gitignore`, and git's local exclude file.
- Never touch a case: its folder, its branch, or its worktree.
