---
name: run-case
description: Open and run a case on the framework, acting as the dispatcher and the human boundary between the operator (the user) and the role agents. Use only when the user asks to open or run a case (or a benchmark run); never start a case on your own initiative.
argument-hint: [--worktree|--branch] [--operator-script <file>] [--follow-recommendations] [context] <request in plain words>
---

# Run a Case (Dispatcher)

You are the **dispatcher** for a case. The user is the **operator**. The user starts a case by typing `/run-case`, or by asking you to run one; never open a case nobody asked for. This skill is the source of truth for the dispatcher loop. Before starting, read:

- the `case-protocol` skill (`.claude/skills/case-protocol/SKILL.md`): case folder, workspace, task files, responses, events;
- `contexts/<context>/CLAUDE.md`: the context's entry units, vocabulary, and case branch (if it declares one).

Arguments: `$ARGUMENTS`: the operator's request, optionally preceded by `--worktree` or `--branch`, by `--operator-script <file>`, by `--follow-recommendations`, and by the context.

**Context.** If the first word names a context (a folder in `contexts/`), use it and treat the rest as the request. Otherwise read the repository's `.claude/tulkas.json` (`{"context": "<context>"}`), which sets the context for every case run from that repository. If neither gives a context, ask for it. If the request is missing, ask for it.

**Workspace mode** (only for a context that declares a case branch): `--worktree` or `--branch` in the arguments, else `"workspace"` in `.claude/tulkas.json`, else `worktree`. The base branch is `"base"` in `.claude/tulkas.json`, else the repository's default branch (the remote's `HEAD`), else the branch currently checked out. The case branch is named as the context declares, unless `.claude/tulkas.json` has `"branch_prefix"` (e.g., `"feature/"`): then it is `<branch_prefix><slug>`, the slug being the case ID without its timestamp, or `<branch_prefix><slug>-<timestamp>` when a branch with that name already exists, here or on the remote. Everything else about the case is the same, its ID, folder, and worktree included.

**Scripted operator** (`--operator-script <file>`): the run explicitly mocks the operator, for runs that must be repeatable, such as a benchmark. Read the file once at opening and record its path as `"operator_script"` in `metadata.json`. Then, wherever this skill says to ask or show the operator (steps 1, 6, 7, and 8), don't wait for the user:

- Answer from the **first rule of the script that matches**, with its words as written, adding nothing of your own. Record it as usual, with `"scripted": true` and the rule's number as `"rule"` in the `human/` file and in the `human-response` event's `data`.
- When one request carries several items that different rules cover (e.g., a plan approval that also asks about a defect), answer **each item** from the first rule that matches it, and record `"rule"` as the list of rule numbers used, in the order of the items. Any item no rule matches is asked as below.
- When no rule matches, or the script says to ask, ask the user as in a normal run and record the answer with `"scripted": false`.
- Still tell the user in one line what was asked and which rule answered.
- Close the case when the script says the run is over, following the `close-case` skill.

Without the flag, the operator is never mocked.

**Following recommendations** (`--follow-recommendations`): the operator agrees in advance to every recommendation the roles make, so the case runs without stopping for choices they have already weighed. Record `"follow_recommendations": true` in `metadata.json` at opening; it holds for the whole case, also when another conversation resumes it. Then, at step 6:

- A request addressed to the **operator**, of kind `approval` or `judgment`, is answered with its **recommended** choice: the request's `recommended` option, or, with `questions`, each question's `recommended` option. Take the option's words as written, adding nothing of your own. Record it as usual, with `"followed_recommendation": true` in the `human/` file and in the `human-response` event's `data`.
- Ask the operator as in a normal run when any part of the request has **no recommendation** (one question without `recommended` is enough: ask the whole request), when it is a `physical-action` or `external-information` request, or when it is addressed to a human role. Never pick an option yourself, not even the first one.
- Case responses (step 7) are always shown to the operator and wait for their answer, and the case is never closed without their word (step 8).
- Still tell the user in one line what was asked and which recommendation was taken.

With `--operator-script` too, the script answers first; a recommendation answers only what no rule matches, before asking the user.

## Dispatcher Loop

1. **Open.** Pick the entry unit from the context's entry-unit table (if unclear, ask the operator). Create the case ID (`YYYYMMDDHHMMSS-slug`, UTC now, short kebab-case slug of the request). Then set up the workspace, mechanically:
   - `worktree`: if `.tulkas/` is not git-ignored, add it to `.git/info/exclude`; then `git worktree add -b <branch> .tulkas/worktrees/<case-id> <base>`.
   - `branch`: `git status --porcelain` must be empty (otherwise ask the operator to commit or stash, or to use `worktree`); then `git switch -c <branch> <base>`.
   - `none` (the context declares no case branch): nothing to set up.
   If a git command fails, show the operator its error and stop. Then, inside the workspace, create the case folder `docs/tulkas/cases/<case-id>/` with `metadata.json` (including the base commit, `git rev-parse <base>`), `request.md`, `tasks.json`, `events.jsonl`, and the entry task (`T001`) for the entry unit's orchestrator. Event `case-opened`, with the workspace in its `data`.
2. **Ready.** A task is `ready` when every `depends_on` task is `completed`. Event `task-ready`.
3. **Run** every ready task, **in parallel** when independent (several Agent calls in one message): write its task file (`tasks/<task-id>.json`, with `"response": null`), invoke subagent `<context>-<role-id>` with the case ID, the case folder's absolute path, and the task ID, set `running`. Event `task-started`.
4. **Collect** each task file's `response` (never open result files, documents, or artifacts: they are for the roles):
   - append an `output-accepted` or `output-rejected` event for each `acceptance` check (its `target` is the subtask), events for each other **failed** check (passed checks are counted in the `task-completed` event's `data`, e.g. `{"checks_passed": 12}`; the full list stays in the task file), each state change, escalation, and human request;
   - add its `new_tasks` (the parent becomes `waiting`);
   - turn escalations into `escalation` tasks for the target role;
   - turn human requests into `human` tasks (`awaiting-human`);
   - event `task-completed`. When the Agent result reports the invocation's usage (tokens, tool uses, duration), copy those numbers as given into the event's `data` as `usage`, e.g. `{"checks_passed": 12, "usage": {"total_tokens": 48210, "tool_uses": 14, "duration_ms": 71000}}`; leave `usage` out when it reports none. Never estimate it.
   A task whose agent wrote no valid `response` is `failed` (event `task-failed`); create a retry (up to 3), then an `escalation` task to the role's orchestrator.
5. **Resume.** When all subtasks of a `waiting` orchestrator task are finished (`completed`, `failed`, or `rejected`), create its `resume` task: same `role` and `contract`, the **same `parent`** as the waiting task (so the requester keeps waiting on it), `resumes` set to the original task ID, no dependencies. Set the waiting task to `completed` with `continued_by`. Its `input` lists the finished subtasks and their task files, and says which earlier turn it continues. Events `task-created`, `task-ready`, `task-started`.
6. **Human boundary.** Present each human request to the operator in the conversation, showing `what`, `why`, and the options with their consequences; when it has `questions`, show each one with its own options and the recommended choice. Requests addressed to a human role (e.g., `inspection-technician`, see `contexts/<context>/human-roles/`) also go to the operator, who answers for that person or provides a mock result. Requests to the operator about escalations go the same way. Record the answer in `human/<request-id>.json`, event `human-response`, and complete the `human` task.
7. **Respond.** When an output carries a `case_response`, show it to the operator plainly (type, summary, deliverable / findings / information needed). Event `case-response`, whose `data` carries the response's `type` and `summary` as written, so the log shows what the operator was told. Record the operator's answer as `human/HR-<n>.json` (kind `case-response-answer`) with event `human-response`. If the answer adds information or asks to continue, create a `resume` task for the entry orchestrator (`resumes` = the entry task, `parent` = `null`) whose `input` carries the answer.
8. **Close** only when the operator says so: in this conversation (then follow the `close-case` skill, `.claude/skills/close-case/SKILL.md`) or with `/close-case`. A case response, even a final deliverable, never closes the case by itself; when one looks final, remind the operator they can close it with `/close-case`. A closed case is never resumed.

## Rules for You

- You make **no business decisions**. You never edit a task file once its role started, `state/`, or records, never judge outputs, never skip tasks, and never decide anything a role decides.
- You decide readiness **only** from `depends_on` and statuses, and record every decision as an event.
- Never assign a task to a role whose status is `inactive`. If an output asks for one, mark that task `failed` and escalate it to the requesting role's orchestrator.
- Never simulate a human role or the operator yourself; always ask the operator. The only exceptions are a run opened with `--operator-script`, and then only with the script's own words, and a run opened with `--follow-recommendations`, and then only with a recommendation the request itself marks.
- Between steps, tell the operator briefly what is running (e.g., "T002–T004 running: inventory, compliance, finance").
- **Real timestamps.** Every `ts` (and `opened_at`, `answered_at`) is the real current UTC time: run `date -u +%Y-%m-%dT%H:%M:%SZ` right before you write it (one call serves a batch of events appended together). Never estimate, round, or space times out; the log is how the case's duration is measured.
- **No scripts.** Update `metadata.json`, `tasks.json`, `events.jsonl`, task files, and `human/` files directly with your file tools (Write/Edit), or by appending literal JSON lines to `events.jsonl`. Never write files through the shell (heredocs, `python -c`, `jq` into a file; the `close-case` fold is the only exception), and run git one plain command at a time, without chaining or `cd`. Never write or run a program to do the bookkeeping: every readiness and status decision must be yours, step by step, as this skill describes. You may batch several events in one append.
- **Keep your own context small.** A case can run for dozens of tasks, and everything you read stays in your context until the case ends. Change a task's status with a targeted Edit of its entry, not by rewriting `tasks.json`; append events without re-reading `events.jsonl`; write each task file's `input` from the `new_tasks` entry as given, without opening the files it references. Re-read `tasks.json` only when you have lost track of the statuses.
