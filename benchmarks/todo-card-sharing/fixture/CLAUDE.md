# CLAUDE.md

Guidance for working on **Cardlist**, a small to-do application.

- [Product](#product)
- [Stack](#stack)
- [Conventions](#conventions)
- [User Interface](#user-interface)
- [Testing](#testing)
- [Environment and Commands](#environment-and-commands)
- [Configuration and Data](#configuration-and-data)
- [Git](#git)
- [Security](#security)
- [Tulkas](#tulkas)

## Product

**Cardlist** lets a person keep a list of things to do. The name people see is "Cardlist"; no other name reaches a person.

- A **person** has a name and an email address. Signing in happens outside this application: every request already says who is making it, or that nobody is signed in.
- A **card** is one thing to do. It has a title (required, up to 120 characters), notes (optional, up to 2000), an optional **due date**, and a status: **open** or **done**. The person who created a card is its **owner**; today nobody else can see or change it.
- A card is **overdue** when it is open and its due date is before today. A card is not overdue on its due day, and a done card is never overdue.

Surfaces:

| Surface | What it does |
|---|---|
| Card list ("Your cards") | The person's cards: open ones first, then by due date (no due date last), then oldest first. A filter shows All, Open, or Done. |
| Card page | One card, with its status, due date, and notes, and the actions: mark as done or reopen, edit, delete. |
| Card form | Create a card or edit one. Errors are listed above the form, which keeps what the person typed. |
| Delete confirmation | Says which card will be deleted, and that it cannot be undone. |
| Messages | "Sign in" for a request from nobody; "Card not found" for a card that does not exist or is not the person's. |

## Stack

Plain **Ruby 4**, standard library and bundled gems only (`erb`, `json`, `date`, `securerandom`, `minitest`). There is no web framework, no database, no JavaScript, no stylesheet, and no background work.

| Part | Where | What it holds |
|---|---|---|
| Models | `lib/todo/user.rb`, `lib/todo/card.rb` | Values and their validation |
| Store | `lib/todo/store.rb` | People and cards in memory; reads and writes one JSON file |
| Application | `lib/todo/app.rb` | Turns one `Request` into one `Response` |
| Views | `lib/todo/views/*.erb`, `lib/todo/view.rb` | One template per page, inside `layout.erb` |
| Texts | `lib/todo/texts.rb` | Every sentence a person can read |

Architectural rules. A change that breaks one needs a PRP arguing for it:

- No gem that is not bundled with Ruby, and no `Gemfile`.
- No JavaScript and no stylesheet: pages are plain HTML that works without either.
- The application reads and writes only through the `Store`; nothing else touches files.
- `App#call` takes a `Request` and returns a `Response`; nothing depends on a running web server.

## Conventions

### Frozen Strings

Every Ruby file MUST start with `# frozen_string_literal: true`. `bin/lint` checks it.

### No Warnings

Every Ruby file MUST parse with `ruby -wc` printing only `Syntax OK`. `bin/lint` checks it.

### Texts in One Place

A sentence a person can read MUST live in `lib/todo/texts.rb` and be read with `t(:key)`. Views and the application MUST NOT contain literal user-facing text.

### Escaped Output

Everything a view prints MUST go through `h(...)`, except the page content the layout inserts.

### Validation in the Model

What makes a value valid MUST be decided by its model (`errors`), with each error named by a text key. The application MUST NOT repeat those checks.

### Routes in One Place

Every path the application answers MUST be listed in `App#route`. One private method per route.

### Comments

A comment says why, in a full sentence. Comments MUST NOT cite case documents (`docs/tulkas/`).

## User Interface

- One column of plain HTML, usable on any screen size and without JavaScript.
- Each page has one `h1`, which is also the start of the page title.
- Every form field has a `label`. A hint is linked to its field with `aria-describedby`. Errors are a list with `role="alert"` above the form.
- A filter or tab shows the chosen option with `aria-current="page"`.
- **A destructive action MUST have its own confirmation page** that names what will be destroyed, reached with a link; the action itself is a `POST` from that page.
- Changes are `POST` requests answered with a redirect (303) to the page that shows the result.
- The only supported language is English.

## Testing

- **Minitest**. Tests live in `test/`, mirroring `lib/todo/`: `test/models/` for models and the store, `test/app/` for requests through `App#call`.
- Every test builds its own data with `Todo::TestData` (`new_store`, `new_card`); nothing is shared between tests, and no test reads `data/`.
- "Today" is passed to the application (`today:`), so no test depends on the real date.
- A model test covers each validation at its boundary (the last valid value and the first invalid one), and each domain method.
- A request test asserts the status, what the page says, and what changed in the store. Every action on a card also has a test that another person cannot perform it.
- There are no outside services, so nothing is faked.

## Environment and Commands

Commands run **on the host**, from the repository root, with the Ruby already installed (`ruby -v` prints 4.x). There is nothing to install, no container, and no database to prepare. Never install gems or change the Ruby version.

| Command | What it does |
|---|---|
| `bin/test` | The full suite (well under a second) |
| `bin/test test/app/cards_test.rb` | One file |
| `bin/test -n /overdue/` | Tests by name |
| `bin/lint` | The linter: warnings and the frozen-string comment. There is no autocorrect |
| `bin/request GET /cards --as ana@example.com status=open` | Send one request to the application and print the response; leave `--as` out for nobody |
| `bin/seed` | Reset the local data to the example people and cards |

There is no system or end-to-end suite, no security scanner, and no dependency audit: request tests and `bin/request` are how behavior is verified. There is **no CI**; `bin/test` and `bin/lint` passing is the gate.

## Configuration and Data

There is no configuration and there are no secrets. `data/seed.json` holds the example people (Ana, Bruno, Carla) and cards, and is tracked. `bin/request` works on `data/dev.json`, a git-ignored copy that it creates when missing; it is the only generated file and is shared by every worktree of this checkout. A change to the shape of stored data MUST keep `data/seed.json` loadable.

## Git

- The base branch is `main`. Never commit to it directly.
- **This repository has no remote**: nothing is pushed and no pull request is opened. A case is delivered as its committed branch.
- Commit messages are one sentence in the imperative, saying what changes for a person using the product.

## Security

- A card is addressed from outside only by its **token** (16 random letters and digits), never by a sequential number.
- **Every action on a card MUST check that the signed-in person may perform it.** A card the person may not see is answered exactly like a card that does not exist ("Card not found", 404), so nobody learns that it exists.
- A request from nobody is answered with "Sign in" (401) and nothing else.
- Email addresses are personal data: a page shows a person's email only to people who already know it.

The failure that cannot be undone in this product is **losing or exposing a person's cards**: a card deleted or changed by someone who may not, or shown to someone who may not see it. Audits rank it at severity 1.

## Tulkas

This repository is run with the **Tulkas** framework, context `software-dev` (set in `.claude/tulkas.json`). Work arrives as cases, opened with `/run-case <request>`: Product turns the request into a spec and a PRD, Engineering writes the PRP and implements it, and Quality audits the result. The operator approves anything beyond the agents' authority.

- **Cases**: each case lives in `docs/tulkas/cases/<case-id>/` (its `metadata.json` names the context and workspace) and is committed with the change: the spec, experience design, PRD, PRP, and audit under its `artifacts/`, plus the case's task log. They are the record of why each change was made. Code comments never cite them.
- **Branches**: each case works on `tulkas/<case-id>`, branched from `main`, in this checkout (`branch` mode). The operator approves the plan before anything is implemented. Agents commit only on the case branch and never commit to `main`. There is no remote, so nothing is pushed and no pull request is opened.

### Repository Profile

| Need | Section |
|---|---|
| `product`, `branding` | [Product](#product) |
| `stack` | [Stack](#stack) |
| `conventions` | [Conventions](#conventions) |
| `ui`, `languages` | [User Interface](#user-interface) |
| `testing` | [Testing](#testing) |
| `environment`, `commands`, `ci`, `dependencies` | [Environment and Commands](#environment-and-commands) |
| `configuration`, `generated-files` | [Configuration and Data](#configuration-and-data) |
| `git`, `deployment` | [Git](#git) (the product is not deployed anywhere) |
| `security`, `irreversible-failures` | [Security](#security) |

Not covered: `audit-sweeps` and `known-drift` (none recorded).
