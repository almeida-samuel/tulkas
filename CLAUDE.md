# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

This file covers the **framework**. The case protocol (how agents read and write cases) is the `case-protocol` skill (`.claude/skills/case-protocol/SKILL.md`); the dispatcher loop is the `run-case` skill, closing a case is the `close-case` skill, and an orchestrator's turn is the `orchestrator-turn` skill. Each context that runs on the framework has its own guidance file at `contexts/<context>/CLAUDE.md`. When working on a context, read its file as well. Contexts so far:

- [Current State](#current-state)
- [Project Overview](#project-overview)
- [Framework Concepts](#framework-concepts)
  - [Framework vs. Context](#framework-vs-context)
  - [Context Definition](#context-definition)
  - [Rules, Guides, and Expected Outputs](#rules-guides-and-expected-outputs)
  - [Operator](#operator)
  - [Role](#role)
  - [Authority](#authority)
  - [Escalation](#escalation)
  - [Human Boundary](#human-boundary)
  - [Interaction Contract](#interaction-contract)
  - [Case, Task, and Event](#case-task-and-event)
  - [Template](#template)
- [Architecture and Technology Stack](#architecture-and-technology-stack)
  - [Runtime](#runtime)
  - [Persistence](#persistence)
  - [Workspace](#workspace)
  - [Execution Model](#execution-model)
  - [Web Interface](#web-interface)
- [Code Style & Patterns](#code-style--patterns)
  - [Conventions](#conventions)
- [Development Workflow](#development-workflow)
  - [The Pipeline](#the-pipeline)
  - [The Technical Boundary](#the-technical-boundary)
  - [Benchmarks](#benchmarks)
- [Roadmap and Future](#roadmap-and-future)

## Current State

**Version 1.4.0** (see `VERSION`). The framework concepts, the case protocol, and the Claude Code runtime adapter are 1.0 (see [Roadmap and Future](#roadmap-and-future) for what 1.0 covers); changes from here follow the version number (see [Runtime](#runtime)). There is no code, build, lint, or test tooling, only Markdown. **No programming language will be used**: the framework is executed by agents and skills following Markdown instructions and reading/writing case files. There are four exceptions: the deploy script (`scripts/deploy.sh`), which copies files; the benchmark fixtures (`benchmarks/<benchmark>/fixture/`), small applications that benchmark cases run on (see [Benchmarks](#benchmarks)); one `jq` command in the `close-case` skill, which folds a closed case's task files into `tasks.json` (mechanical, no decision); and the optional [web interface](#web-interface) (`bin/tulkas` and `ui/`), which shows cases and passes the operator's requests and answers to Claude Code, and takes no part in running them. The framework therefore needs `jq` on the operator's machine; `/tulkas-init` checks for it and offers to install it. Keep framework knowledge in this file. Each context keeps a short guidance file (`contexts/<context>/CLAUDE.md`) plus its definition files (units, roles, contracts, and so on) next to it.

Context organizational maps are still drafts, and fixed workflow templates and dynamic extensions are not started; both come after 1.0 (see [Roadmap and Future](#roadmap-and-future)).

Cost and run time are measured with two benchmarks, each run unattended with a scripted operator (see [Benchmarks](#benchmarks); every run's numbers are in its `baseline.md`): `todo-card-sharing` (software-dev, the success path and one change after delivery), `todo-overdue-count` (software-dev, a red suite on the base branch, a plan sent back, and failed verification rounds). The latest change, the software-dev **direct change** (a change the operator states exactly after delivery skips the product revision pass, the architect, and a new plan approval), halved the cost of its change round. `/run-case --follow-recommendations` lets a case take every option its roles recommend (approvals and judgments with a marked recommendation) without stopping; anything without one, and every case response, still goes to the operator. Two other changes cut permission denials in unattended runs from 65 to 2: role agents write files only through their file tools and run plain shell commands, and the benchmark's permission allowlist now covers the fixture's request command. Closing was then the largest remaining cost (folding the task files into `tasks.json` by hand took about a fifth of a run's time), so the fold now runs as one `jq` command, and closing takes under a minute.

**Do not** create workflow templates or dynamic extensions until the user explicitly changes scope.

## Project Overview

**Tulkas** is a framework in which **agents run an entire operation, with humans at the boundary** wherever they are needed (approval, judgment, physical action, real-world information). It explores delegation, orchestration, collaboration across units, escalation, and structured artifacts.

The framework is **context-agnostic**. It has no notion of a business, company, or any particular kind of organization. Whatever runs on it (a store, a software team, a lab, anything else) is a **context**: a pluggable definition package. Nothing context-specific belongs in the framework, and adding a context must never require changing the framework.

The framework is also:

- **Operator-agnostic**: whatever uses the framework is an abstract [operator](#operator). The framework makes no assumptions about what or who the operator is (in general it is a human). People otherwise appear only as abstract [human](#role) roles. Both are reached through the [human boundary](#human-boundary).
- **Runtime-agnostic in concept**: its concepts make no assumptions about which agent platform executes it. In this POC, though, the role, guide, and protocol definitions are written directly as Claude Code agents and skills (see [Runtime](#runtime)).

By default all data is mocked and there are no integrations with live services. A context may declare **live integrations** instead: it names which roles may call which real services (HTTP, MCP), and the orchestrator still validates whatever comes back.

Design priorities: settle concepts and organization (roles and how they interact) before designing any workflow. Aim for variety of interactions, not a large number of roles.

## Framework Concepts

Status: **1.0**. This section defines vocabulary and responsibilities only. Case data formats are defined by the `case-protocol` skill; formal schemas for context definitions come after 1.0 (see [Roadmap and Future](#roadmap-and-future)). Use this vocabulary consistently. Context-specific terms ("department", "order", "customer", "CEO", and so on) may appear only as examples of how a context names a framework concept, never as framework concepts themselves.

### Framework vs. Context

| Layer | Owns |
|---|---|
| **Framework** | The definitions of the concepts in this section: what the operator, a unit, role, contract, rule, guide, expected output, case, task, event, and template are, plus authority, escalation, and the human boundary |
| **Context definition** | Concrete instances of those concepts for one context: its units, roles, interaction contracts, rules, guides, expected outputs, and templates |
| **Runtime adapter** | Binding framework concepts and context definitions to one agent platform. In this POC, the Claude Code adapter (`.claude/`) also *holds* the role, guide, and protocol definitions |
| **Case data** | State produced while running a context: `docs/tulkas/cases/<case-id>/`, with the context named in its `metadata.json` |

Context definitions depend on the framework, and case data depends on its context. Because roles and guides live in `.claude/`, the context's shared files (units, contracts, rules, organization) link to the agent and skill files, and agents read the context's shared files.

### Context Definition

A context is a set of declarative definitions (format TBD):

- **Entry units**: which unit receives each kind of case request and assembles the case response.
- **Units**: groups of roles, each with one orchestrator. A context maps units to its own terms (departments, teams, squads...). A context with more than one unit also defines a **cross-unit orchestrator**, or assigns that function to the operator (see [Role](#role)).
- **Roles**: one spec per role (see [Role](#role)).
- **Interaction contracts**: how roles in different units ask each other for work.
- **Rules**, **guides**, and **expected outputs**: the extension points (below).
- **Templates**: fixed sequences of tasks for a kind of case (later stage).

### Rules, Guides, and Expected Outputs

These are the three **extension points** for adding context knowledge. They can be attached at the context, unit, role, or contract level. A narrower scope adds to a broader one and must not contradict it.

- **Rules**: constraints that must hold. A rule states a condition and the consequence of breaking it (block, reject, escalate). Written as explicit, mechanical checks (the "Check" line) that an agent applies to the case files, not as open-ended prose. *Example: a task whose verification result is inconclusive must not be marked complete; escalate to the unit orchestrator.*
- **Guides**: instructions and domain knowledge that tell a role how to do its work well. They influence agent reasoning but are not enforced. In this POC each guide is a Claude Code skill, preloaded into the roles that use it. *Example: how to research and compare reference sources for an assessment.*
- **Expected outputs**: the output contract for a task: the artifact or data it must produce, its structure, and **acceptance criteria**. An orchestrator uses the acceptance criteria to decide whether to accept a result and move on without escalating. *Example: an assessment report must include the subject, sources used, a result, and a confidence level; confidence below the threshold → escalate.*

### Operator

The operator is whatever uses the framework to run a context. It is outside the agent system and, in general, a human. The operator:

- **orchestrates cases**: opens each one with a **case request** (e.g., "a quotation for X"), sees its progress, and receives anything blocked, escalated, or awaiting a human;
- receives a **case response** from the case's entry unit: the requested deliverable, the findings that block it, or the information still needed. When information is needed, the operator answers and the case resumes, so a case can go back and forth several times before it closes;
- **closes each case**, as delivered or abandoned, whenever it decides; no case response closes a case by itself, and a closed case is never resumed;
- is the **top authority**: the last step of every escalation chain and the final decision-maker on anything no role has authority for.

The operator is not a role and is not defined by a context; a context may only give it a local name (e.g., "owner"). It is reached through the [human boundary](#human-boundary).

### Role

A role is a responsibility, not a person. One agent may fill several roles, and one role may be filled by several agent invocations.

| Kind | Description |
|---|---|
| **Orchestrator** | Supervises a unit. Delegates tasks, validates outputs against expected outputs, and is the only role kind that changes state (case state and shared records), within its authority. Escalates otherwise. An entry unit's orchestrator also sends the case response. |
| **Cross-unit orchestrator** | An orchestrator whose scope spans several units. It knows how the units fit together, coordinates work and resolves conflicts and escalations that involve more than one unit, so those matters don't need the operator. Required whenever a context has more than one unit, unless the context assigns this function to the operator: then cross-unit conflicts and escalations go straight to the operator. Escalates to the operator only what is outside its authority. |
| **Specialist** | Does one focused kind of work and returns an output to its orchestrator. Never changes case state or shared records; when a change is needed, its output proposes it and the orchestrator applies it. |
| **External party** | Someone outside the context's own units (a provider, an independent expert), simulated by an agent. Less trusted: the requesting orchestrator always validates its outputs. |
| **Human** | A function only a person may perform. Reached through the [human boundary](#human-boundary). Never simulated by an agent unless the run explicitly mocks the human. |

Every role spec defines: **kind, status (`active` or `inactive`), mission, scope, authority, required inputs, produced outputs (expected outputs), guides, dependencies, escalation triggers, reporting line, collaboration interfaces (contracts)**, plus any rules attached to the role. An `inactive` role stays defined but is never assigned tasks, and no active role may depend on it; a context activates it by changing its status.

### Authority

Authority is the explicit list of state changes an orchestrator may make on its own. The operator may delegate extra authority to the cross-unit orchestrator; by default it delegates nothing (e.g., "mark a review task complete", "reserve a resource"). Anything not listed requires escalation. Specialists, external parties, and humans have no state-changing authority; they return outputs or responses, and the orchestrator applies any change once it accepts them. Orchestrators have **bounded autonomy**: if a specialist's output meets the acceptance criteria and no rule is violated, the orchestrator applies it and advances the case without asking.

### Escalation

An escalation is raised when:

- an action is outside the role's authority,
- an output still fails acceptance criteria after **3 retries**,
- a rule says to escalate,
- the result is ambiguous, conflicting, or inconclusive,
- the matter is high-risk or needs physical verification.

Escalations go up the reporting line (specialist → unit orchestrator → cross-unit orchestrator, if the context has one → operator) or straight to the human boundary when a rule or role kind requires a person. Each escalation is recorded as an event with its reason, and the affected task stays in the `escalated` state until it is resolved.

### Human Boundary

The single gateway between the agent system and anything outside it that is not an external party: the [operator](#operator) and human roles. Case requests come in and case responses go out through it. A **human request** is written to the case and addressed to either the operator or a human role: what is needed, why, which options exist, and what happens with each answer. The affected task waits in the `awaiting-human` state; the human's response is recorded as an event and the case resumes. Request kinds:

- **Approval**: authorize something beyond agent authority.
- **Judgment**: resolve ambiguity agents cannot settle.
- **Physical action**: something done in the real world; the human records the result.
- **External information**: facts available only outside the system.

In the POC, human responses are mocked or entered by hand.

### Interaction Contract

A request/response agreement between two roles, usually across units: who may ask, the input it requires, the expected output it returns, the possible outcomes (including failure and "cannot determine"), and the rules that apply. Units interact **only** through contracts and escalations, which keeps them self-contained.

### Case, Task, and Event

- **Case**: a piece of work a context processes (whatever the context calls it: an order, a ticket, a request). The operator opens each case with a case request; people or organizations mentioned in it (e.g., a customer) are information, not roles. Each case has its own folder holding current state, an append-only event log, input documents, and produced artifacts. The case ID (and folder name) is a UTC timestamp (`YYYYMMDDHHMMSS`) followed by a human-readable kebab-case slug, e.g., `20261106192210-steve-rogers-orders-shield`. State always lives in files, never in agent memory, so any agent invoked later can pick up the case.
- **Task**: one step of a case, assigned to a role, with declared dependencies. Candidate states: `pending`, `ready`, `running`, `blocked`, `awaiting-human`, `escalated`, `completed`, `rejected`, `failed`. Blocked, escalated, and awaiting-human tasks must be visible to the operator.
- **Event**: an append-only record of something that happened (task started/completed, output accepted/rejected, rule triggered, escalation raised/resolved, human request/response, state change). The event log is the audit trail; the state file is a view of it.

### Template

A fixed, reusable plan of tasks and dependencies for a kind of case. Workflows start as fixed templates because most steps repeat with minor differences. Later, orchestrators may make **controlled dynamic extensions** (inserting a small extra step for an unusual situation), recorded as events.

## Architecture and Technology Stack

### Runtime

The framework's concepts don't depend on any agent platform. For this POC the only runtime is **Claude Code**, and to keep a **single source of truth** its files are the definitions themselves, not copies:

- `.claude/agents/<context>-<role-id>.md`: one agent per non-human role, holding its full role spec and expected outputs.
- `.claude/skills/<context>-<guide-id>/`: one skill per guide, holding the full guide.
- `.claude/skills/case-protocol/`, `run-case/`, `close-case/`, `orchestrator-turn/`: the case protocol, the dispatcher loop, closing a case, and the orchestrator turn (including the case response and human request).
- `.claude/skills/tulkas-init/`: prepares a repository for a context: audits its `CLAUDE.md` against the context's `repository-requirements.md` (if it has one), proposes a refactor, and applies it once the operator approves. With `--stealth`, no tracked file changes: the additions go to an untracked `CLAUDE.local.md`. Stealth is only about where this skill writes; cases run the same either way.
- `.claude/skills/tulkas-reveal/`: ends stealth mode: moves those additions into the tracked `CLAUDE.md` once the operator approves. In a repository that isn't in stealth mode, it only says so.
- `.claude/rules/<context>/`: one rule file per context rule, path-scoped to `**/docs/tulkas/**` so it loads whenever an agent touches case data or records. The path no longer names the context, so each rule says which roles it binds and other roles ignore it.

Shared context files (units, contracts, organization, mock data, human roles) stay in `contexts/<context>/`. Moving to another runtime later means converting the `.claude/` files. `runtimes/claude-code/README.md` describes the mapping.

**Deployment.** This repository is the source. `scripts/deploy.sh [context...]` copies the framework skills and the chosen contexts (all by default) to `~/.claude` (agents, skills, and rules in their usual folders; shared context files in `~/.claude/tulkas/contexts/`), rewriting links to absolute paths. It records the deployed version and file list in `~/.claude/tulkas/`, so a redeploy replaces the previous one cleanly. Bump `VERSION` for each release, as `<major>.<minor>.<patch>`: the patch for fixes and wording, the minor for new behavior that keeps existing cases and contexts working, the major for a change that breaks them (the betas were `1.0.0-beta.1` to `1.0.0-beta.11`). Each repository that uses the framework picks its context in `.claude/tulkas.json` (`{"context": "<context>", "workspace": "worktree | branch", "base": "<branch>", "branch_prefix": "<prefix>", "stealth": true}`; only `context` is required, `branch_prefix` replaces the case branch name the context declares, and `stealth` is set by `/tulkas-init --stealth`) and keeps its case data in `docs/tulkas/`.

### Persistence

The local filesystem is the database, kept as inspectable folders. Layout (`docs/tulkas/` is created by running cases in a repository using the framework):

```text
CLAUDE.md                   # framework guidance (this file)
VERSION                     # framework version
scripts/deploy.sh           # deploys the framework and contexts to ~/.claude
bin/tulkas                  # the tulkas command (optional web interface)
ui/                         # the web interface: Ruby, in a Docker container (compose.yaml)
docs/design/web-interface/  # the design the web interface was built from
benchmarks/
  README.md                 # how to run a benchmark and what is measured
  <benchmark>/              # request, operator script, expected result, baseline, and fixture
contexts/
  <context>/
    CLAUDE.md               # context guidance
    organization.md         # org diagram, interaction matrix, escalation paths
    mock-data.md            # what must be mocked, its owner and location
    units/
    human-roles/            # human roles (no agent)
    interaction-contracts/
    templates/              # not written yet
docs/tulkas/
  records/<unit>/           # shared records, changed only by the unit's orchestrator
  external/<party>/         # mock data behind each external party
  cases/
    <case-id>/              # inside the case's workspace (see Workspace)
      metadata.json         # context and workspace
      request.md
      tasks.json            # task list; at closing, also every task's input, response, and result
      events.jsonl
      state/<unit>.json
      tasks/<task-id>.json  # input and response of one task (open cases only)
      tasks/<task-id>.result.json  # long expected output, when needed (open cases only)
      human/
      documents/
      artifacts/
runtimes/
  claude-code/README.md     # how .claude/ maps to the framework
.claude/
  agents/                   # one per non-human role: spec + expected outputs
  skills/                   # guides, case-protocol, run-case, close-case, orchestrator-turn (+ case response, human request)
  rules/<context>/          # context rules, path-scoped to **/docs/tulkas/**
```

### Workspace

A context whose cases change the repository they run in declares a **case branch** (named from the case ID). The dispatcher creates it when the case opens, in one of two modes: `worktree` (default: the branch is checked out in its own worktree under `.tulkas/worktrees/`, and the operator's checkout is untouched) or `branch` (the branch is checked out in the operator's clean checkout). The mode comes from `/run-case --worktree|--branch`, else `.claude/tulkas.json`. The case folder lives inside the workspace, so it travels with the case branch; how and when it is committed is up to the context. A context with no case branch keeps its cases in the current checkout. Details: the `case-protocol` skill.

### Execution Model

- Agents are invoked on demand, never kept running.
- An invocation reads the case files, does its task, writes outputs and events, and exits.
- When the operator opens a case, determine which tasks can run in parallel and which depend on others. Independent tasks run in parallel; dependent tasks wait for prerequisites.
- Deciding which tasks are ready follows declared dependencies and task states only. It is performed by an agent following strict instructions, not by code, and each decision is recorded as an event so it can be audited.
- Rule checks and acceptance-criteria checks are also performed by agents. Each result is recorded in the task's output; failed checks are also recorded as events, and passed ones are counted in the task's completion event.
- Agents read only what a step needs: task outputs stay small, long results and documents live in their own files and are referenced by path, so the dispatcher's context does not grow with every task.

### Web Interface

`tulkas web` (`bin/tulkas`) starts an optional, local web page that shows the cases of every repository with a running Claude Code session: their agents as a tree with what each one is doing, their tasks, activity, documents, and whatever waits for the operator. It also explains how the framework works. How to use and test it: `ui/README.md`. The design it was built from: `docs/design/web-interface/`.

- **Optional.** The framework runs the same without it. Nothing in `.claude/` or `contexts/` may refer to it.
- **Never writes a case file.** It reads the files the `case-protocol` skill defines. To start or answer a case it gives the operator's words to Claude Code, where the dispatcher records them as usual. When the protocol changes, `ui/lib/case.rb` follows it.
- **Pray to Tulkas.** Its praying-hands tab is a conversation with Claude Code in this repository, run in the background and shown from its transcript. It takes no part in running cases.
- **Ruby in Docker.** The application is Ruby (Sinatra, Puma, ERB), with no Node and no build step for the page. It has no database: the case files are the data. The container is defined in `ui/compose.yaml`, which only `tulkas web` can start. The Bash launcher on the host finds the sessions, gives the container a copy of their case folders and of the deployed role files (never the repositories), and how full each agent's context window got, from the transcripts, and runs Claude Code as background sessions: Claude always runs on the host.
- **Context-agnostic.** It shows any context's cases and knows none of them: the agent tree comes from the fields every role file has (kind, unit, reporting line, mission) and the order of the diagram in `organization.md`.

## Code Style & Patterns

### Conventions

- Framework concepts stay context-agnostic. Anything specific to a context (vocabulary, units, roles, contracts, rules, guides, expected outputs, templates) belongs in `contexts/<context>/`, never in the framework or this file.
- Case data lives in `docs/tulkas/`. Nothing references a specific operator.
- Each piece of knowledge lives in exactly one file: roles, guides, rules, and protocol in `.claude/`; shared definitions in `contexts/<context>/`. Never copy content between them; link instead.

## Development Workflow

### The Pipeline

1. **Framework concepts (1.0):** this file.
2. **Context organizational maps (current, draft):** per context, see its `CLAUDE.md`.
3. Fixed workflow templates.
4. Controlled dynamic extensions.
5. **Runtime adapters (1.0):** `runtimes/claude-code/`, run a case with `/run-case <context> <request>` and close it with `/close-case [case-id]`.

Do not move to a later stage without the user's direction.

### The Technical Boundary

Concepts, shared context definitions, state, and artifacts are platform-neutral. Role, guide, rule, and protocol definitions are Claude Code files (a deliberate POC trade-off for a single source of truth).

### Benchmarks

A **benchmark** is a case that can be run again from the same starting point, to measure what a change to the framework or to a context costs or saves (`benchmarks/README.md`). Each one holds a fixed case request, an **operator script** (the mocked operator's fixed answers, used with `/run-case --operator-script <file>`), the expected result that makes a run valid, the numbers of every run, and a **fixture**: the repository the case runs in, copied fresh outside this repository for each run. Run the benchmark before and after a change that claims to save tokens or time, and record both runs.

A fixture is benchmark data for one context. The framework never reads it, and nothing in `.claude/` or `contexts/` may refer to a fixture's content.

## Roadmap and Future

**Scope of 1.0.** Version 1.0 is the framework concepts, the case protocol, and the Claude Code runtime adapter (pipeline stages 1 and 5), proven by the benchmarks: the success path, a red base branch, a plan sent back, and failed verification rounds. Fixed workflow templates and controlled dynamic extensions (stages 3 and 4) come after 1.0, as do the context organizational maps' reviews (stage 2), which each context tracks in its own `CLAUDE.md`.

**Next task:** decide with the user which of the post-1.0 items below comes first.

**Settled for 1.0:**
- How human requests and case responses reach the operator: in the dispatcher's conversation, showing what is needed, why, and the options with their consequences (the `run-case` skill, steps 6 and 7).
- Case data formats: the JSON files and fields the `case-protocol` skill defines (`metadata.json`, `tasks.json`, task files, `events.jsonl`, `human/`).

**Deferred until after 1.0 (ask the user before starting any):**
- Formal schemas for context definitions, which stay Markdown with a fixed structure until then.
- Fixed workflow templates, and the rules for dynamic extensions: when an orchestrator may insert a step, and where in a template that is allowed.
- **A second runtime: Kiro** (Amazon), chosen by the user as the next one after Claude Code. Not started. Findings below are from its documentation in December 2026, not from a trial:
  - *Fit.* Kiro has role files in Markdown (`.kiro/agents/`), skills, parallel subagents, and sessions that can be continued by ID. Differences to handle: skills listed for a role load on demand instead of being preloaded; a role with its own file doesn't get the steering files (our rules) unless it lists them; and with no person at the terminal, any action not allowed in advance is refused.
  - *Plan.* (1) A trial outside the framework: convert only the roles one case needs and run the `todo-card-sharing` benchmark. (2) Keep `.claude/` as the single source and have `scripts/deploy.sh` generate the Kiro files; this needs the user's approval, since that script may only copy files today. (3) Add Kiro to the web interface (next item).
  - *To check in the trial.* Whether a case started in one runtime can continue in the other, since its state lives in files.
- **Other tools in the web interface** (Kiro first, then Codex and similar ones). Showing a case depends only on its files, but finding sessions, starting cases, and sending answers call `claude` in `bin/tulkas`, and the agent tree reads the role files in `~/.claude`. A tool can be added only once it is a runtime that can run cases. Then: move those commands to one file per tool, show which tool runs each session, and let the operator choose one for a new case. Codex keeps its roles in TOML files, so they would need converting.

**Ideas (not scheduled):**
- **A run mode for changes.** A context can handle a change to delivered work in two ways. In **full-cycle**, a change goes back through every stage it affects: product documents revised by their authors, a revised technical plan, and a new approval. In **forward-only**, a change the operator states exactly moves straight ahead: the orchestrator records it as a revision of the documents it touches, it is implemented and verified, and nothing earlier is reopened. software-dev today does both, choosing per change: forward-only for a *direct change* (the `software-dev-work-intake` guide, *After Delivery*), full-cycle for the rest. A later version could let the operator pick the mode for a case (e.g., `/run-case --full-cycle | --forward-only`), when a team wants every change reviewed by every role, or as few turns as possible.
