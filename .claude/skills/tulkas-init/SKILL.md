---
name: tulkas-init
description: Prepare the current repository to run a Tulkas context - audit its CLAUDE.md against what the context needs, propose a refactor (including a Tulkas section), and apply it once the operator approves. With --stealth, nothing the repository tracks changes; the additions go to an untracked CLAUDE.local.md.
argument-hint: "[--stealth] [context]"
disable-model-invocation: true
---

# Initialize a Repository for Tulkas

The operator runs this in a repository that will use a Tulkas context. You read the repository's guidance (its `CLAUDE.md`), compare it with what the context's roles need, propose a refactor, and apply it **only after the operator approves**. You never commit.

Arguments: `$ARGUMENTS`: optionally `--stealth` (see [Stealth Mode](#stealth-mode)), then the context.

## Stealth Mode

With `--stealth`, or when `.claude/tulkas.json` already has `"stealth": true`, the repository is prepared **without changing any file it tracks**: what would go into `CLAUDE.md` goes into `CLAUDE.local.md`, which only the operator has. Stealth is only about where this skill writes: cases run exactly the same way with or without it. `/tulkas-reveal` ends it. The steps below are the same, with these differences:

- **Check that it can be hidden** (step 2). `git ls-files CLAUDE.local.md .claude/tulkas.json` must print nothing, and the tracked guidance must not already have a Tulkas section. Otherwise tell the operator what is already visible and ask whether to go on in stealth mode, without it, or not at all.
- **Guidance goes to `CLAUDE.local.md`**, at the root of the operator's checkout. Claude Code loads it right after `CLAUDE.md`. Keep whatever the operator already has in it, and write everything of Tulkas's in one block between the lines `<!-- tulkas:start -->` and `<!-- tulkas:end -->`, so `/tulkas-reveal` can tell the two apart. Write there only what `CLAUDE.md` lacks: the Tulkas section, the missing and partial requirements, and what was harvested from competing skills. Never copy what `CLAUDE.md` already says: the Repository Profile links to it, naming the file as well as the section (`CLAUDE.md#testing`, `CLAUDE.local.md#commands`).
- **Corrections instead of edits.** A wrong statement or a conflict in `CLAUDE.md` stays as it is. `CLAUDE.local.md` gets a `Corrections to CLAUDE.md` section that opens by saying it wins wherever the two disagree, then lists each one: the section, what it says, and what holds instead (with where you verified it).
- **Competing skills stay.** Never propose removing one; add a correction saying that Tulkas cases don't use it.
- **Git ignores the files in this clone only.** Instead of `.gitignore`, add `/CLAUDE.local.md`, `/.claude/tulkas.json`, and `/.tulkas/` to the file `git rev-parse --git-path info/exclude` names, which is never committed, under the line `# Tulkas (stealth mode)`. Skip any that `git check-ignore` already reports. Do this **before** writing the files, also when the context needs nothing but `.claude/tulkas.json`.
- **A repository guided by `AGENTS.md`**, with no `CLAUDE.md`: Claude Code stops reading `AGENTS.md` once a `CLAUDE.local.md` exists, so start `CLAUDE.local.md` with the line `@AGENTS.md` (above the block), and treat `AGENTS.md` as this skill treats `CLAUDE.md`.
- **Branch names follow the repository.** Propose a `branch_prefix` for `.claude/tulkas.json` taken from the names of its existing branches (e.g., `feature/`), and confirm it with the operator; case branches are then named `<branch_prefix><slug>` (the `run-case` skill).
- **Record the mode**: `.claude/tulkas.json` also gets `"stealth": true`, so running this skill again keeps it.

## 1. Pick the Context

The context is the one in the arguments if given; otherwise the `context` in the repository's `.claude/tulkas.json`; otherwise ask. It must be a folder in `contexts/`. Read:

- `contexts/<context>/CLAUDE.md`: what the context is;
- `contexts/<context>/repository-requirements.md`: what the repository's guidance must provide, the conflicts to resolve, and the Tulkas section to add. If the context has no such file, it needs nothing from the repository: only create `.claude/tulkas.json` (step 6) and stop.

## 1a. Check the Framework's Tools

The framework needs `jq` on the machine (closing a case folds its task files with it). Run `jq --version`. If it is missing, propose the install command for the operator's platform (e.g., `brew install jq` on macOS, `sudo apt-get install jq` on Debian or Ubuntu, or the line for the package manager the repository's environment uses) and run it **only after the operator approves**. If the cases run inside a container, `jq` is needed where the dispatcher runs, not in the container.

## 2. Read the Repository

- `CLAUDE.md` at the repository root, **in full**, plus every file it imports or links as guidance. List its sections with their anchors. If there is none, you will propose one from scratch.
- The repository's own skills, agents, and rules (`.claude/`), to find competing pipelines. Read competing skills **in full**: they often hold repository-specific knowledge the guidance lacks (exact commands, environment quirks, shared-state hazards, the domain's irreversible failures, mechanical checks, convention details). The Tulkas guides are technology-neutral, so that knowledge is lost unless it moves into the guidance.
- Enough of the repository to **verify** what the guidance claims and to find what it leaves out: build and dependency manifests, scripts and binaries, CI configuration, environment definitions (container files, compose files, tool-version files), configuration templates, test layout, and the git setup (default branch, existing branch names).

Never invent a fact. Everything you propose to write is either already in the guidance, verified in the repository (say where), or a question for the operator.

## 3. Audit

For every requirement in `repository-requirements.md`, record:

| Requirement | Status | Where | Notes |
|---|---|---|---|
| `<id>` | covered / partial / missing / wrong | section anchor, or the file you verified it in | what is missing, or what the repository contradicts |

A requirement is **covered** only if an agent reading the guidance alone could act on it: exact commands, not "run the tests"; named rules, not "follow the style". **Wrong** means the guidance says something the repository contradicts (a command that doesn't exist, a path that moved).

Then list every **conflict** the requirements file names (competing pipeline, document locations, rules citing old document paths, branch-rule breaks, knowledge duplicated from the Tulkas guides), with the exact passages.

## 4. Propose

Present to the operator, in this order:

1. **The audit table** and the conflicts.
2. **The refactor plan**, as a list of concrete edits:
   - **Add** the Tulkas section from the requirements file, filled in for this repository, with its Repository Profile mapping each requirement to the section that covers it.
   - **Fill** partial and missing requirements with what you verified, each in the section it belongs to (create a section only when none fits).
   - **Fix** wrong statements, citing what the repository actually shows.
   - **Harvest** repository-specific knowledge found only in competing skills into the guidance, in the section each piece belongs to (e.g., an environment quirk under the environment section, the domain's irreversible failures and audit sweeps under their requirements). Name the skill and passage each piece came from.
   - **Resolve** each conflict: rewrite, point to Tulkas, or remove. Removing anything that is not a duplicate of Tulkas knowledge needs an explicit yes.
   - **Keep** everything else as it is: house rules, examples, rationale. This is a refactor, not a rewrite; preserve the author's wording and structure.
   - **Table of contents**: if the file has one, keep it in sync.
3. **Questions**: everything you could not verify (protected branches, the base branch, the workspace mode, domain facts), each with what you would assume and what it changes. Use AskUserQuestion for the ones with clear options.
4. **Repository changes outside `CLAUDE.md`**: `.claude/tulkas.json` (`context`, and `workspace`, `base`, and `branch_prefix` when they differ from the defaults: `worktree`, the default branch, the branch name the context declares), the `.gitignore` entry `.tulkas/` (worktrees), and what to do with competing skills (keep, or remove after the operator confirms). Propose removing a competing skill only once everything repository-specific in it has been harvested.

Wait for approval. The operator may approve all, some, or none.

## 5. Apply

Apply exactly what was approved:

- Edit `CLAUDE.md` in place. Keep the author's sections and wording outside the approved edits; keep the table of contents in sync.
- In stealth mode, add the exclude entries first, then edit `CLAUDE.local.md` instead, and `CLAUDE.md` not at all.
- Re-read the result against the requirements table and confirm each approved item landed.

## 6. Configure

- Write `.claude/tulkas.json` with `{"context": "<context>"}` (if it isn't there already). In stealth mode, add `"stealth": true`, also to a file that was already there.
- Add the approved `.gitignore` entries (in stealth mode, none: the exclude entries replace them).
- Remove competing skills only if the operator approved it.
- In stealth mode, compare `git status --porcelain` with how it was before step 5: nothing new may show. If something does, fix it before reporting.

## 7. Report

Show what changed (files and sections), the requirements still missing and what the roles will assume meanwhile, and remind the operator that nothing was committed. Suggest the first case: `/run-case <request>`.

In stealth mode, also tell the operator:

- **what stealth does not hide**: cases run as always, so a context that commits the case folder (`docs/tulkas/`) still does, and it shows in the pull request. Say what this context does, from its `CLAUDE.md`;
- that `CLAUDE.local.md` and `.claude/tulkas.json` exist only in this clone: they are not backed up by git, and another clone needs its own `/tulkas-init --stealth`;
- that `/tulkas-reveal` moves everything into the repository's own guidance when they want it there.

## Boundaries

- Never commit, push, or create branches.
- Never change code, tests, or configuration other than `CLAUDE.md`, `.claude/tulkas.json`, and `.gitignore`, and approved removals of competing skills. In stealth mode, only `CLAUDE.local.md`, `.claude/tulkas.json`, and git's local exclude file. The only thing installed is `jq` (step 1a), and only with the operator's approval.
- Earlier pipeline documents (old specs, PRDs, PRPs, audits) are an archive: never move or rewrite them.
