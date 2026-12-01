# Benchmarks

A benchmark is a case that can be run again and again from the same starting point, to measure what a change to the framework or to a context costs or saves. It is made of:

```text
benchmarks/<benchmark>/
  request.md            # the case request, never changed between runs
  operator-script.md    # the fixed answers of the mocked operator
  expected.md           # what a valid run must end with (the roles never see it)
  baseline.md           # the numbers of every run
  fixture/              # the repository the case runs in, copied fresh for each run
```

The fixture is the only place in this repository that holds application code. It is benchmark data: the framework never runs it or depends on it.

| Benchmark | Context | Fixture | Request |
|---|---|---|---|
| [todo-card-sharing](todo-card-sharing/) | software-dev | Cardlist, a to-do application in plain Ruby (54 tests, well under a second) | Let a person share a card with other people; one change after delivery |
| [todo-overdue-count](todo-overdue-count/) | software-dev | Cardlist, with the suite already red on `main` | Show how many cards are overdue; the operator sends the first plan back |
| [store-installment-escalation](store-installment-escalation/) | firearm-store | The store's mock records (no code) | A quotation financed above the credit limit, escalated to the operator |

## Running One

A run needs the framework deployed with the benchmark's context (`scripts/deploy.sh <context>`), so the run uses the version being measured, and Ruby 4 on the host for the Cardlist fixtures.

1. **Copy the fixture** to a new directory outside this repository and make it a repository. A copy inside this repository would load this repository's guidance into every agent.

   ```bash
   run=~/tulkas-benchmarks/todo-card-sharing-$(date -u +%Y%m%d%H%M%S)
   mkdir -p "$run" && cp -R benchmarks/todo-card-sharing/fixture/. "$run"
   cd "$run" && git init -b main && git add -A && git commit -m "Start from the benchmark fixture"
   ```

2. **Run the case** in a separate Claude Code process started in that directory, with the request file's text as the request. It runs unattended; the log goes beside the run's directory, not inside it, so the repository stays clean:

   ```bash
   bench=<this repository>/benchmarks/todo-card-sharing
   claude -p "/run-case --operator-script $bench/operator-script.md $(cat $bench/request.md)" \
     --model claude-sonnet-5-5 --permission-mode acceptEdits \
     --settings '{"sandbox":{"enabled":true,"autoAllowBashIfSandboxed":true}}' \
     --allowedTools "Read(/$bench/operator-script.md)" "Read(//$HOME/.claude/tulkas/**)" \
       "Read(//$HOME/.claude/skills/**)" "Read(//$HOME/.claude/agents/**)" "Read(//$HOME/.claude/rules/**)" \
       "Write(//tmp/**)" "Write(//private/tmp/**)" "Bash(bin/request:*)" \
     --output-format stream-json --verbose > "$run.log" 2>&1
   ```

   - The dispatcher answers every human request and case response from the script (see the `run-case` skill) and closes the case when the script says the run is over. A question no rule covers cannot be asked in an unattended run: the run stops there and is recorded as invalid, with the missing rule.
   - The sandbox lets the agents run commands but write only inside the run's directory and the temporary folder. They can read the operator script and the deployed framework (`~/.claude/tulkas`, `skills`, `agents`, `rules`), and nothing else of this repository, so `expected.md` stays out of their reach. Claude Code still refuses shell commands it cannot check (variables, quotes inside braces); the agents work around them, and they count in the run's denials.
   - Always pass `--model`, and record it with the run: the dispatcher otherwise runs on whatever the default is that day. The dispatcher only does bookkeeping, so the baseline uses Sonnet.
   - Never run a benchmark from a session opened in this repository: its agents would load this repository's guidance, not the fixture's.

3. **Check the result** against `expected.md`, point by point, in the run's repository.

4. **Record the run** as a new row in `baseline.md`, from the case's `events.jsonl` and `tasks.json`.

Leave the run's directory in place until its row is written; after that it can be deleted.

## What Is Measured

| Column | Meaning | Where it comes from |
|---|---|---|
| Valid | Every point of `expected.md` holds | Step 3 |
| Assisted | The real operator answered at least once | A `human/` file with `"scripted": false` |
| Invocations | Agent invocations, split into orchestrator turns and specialist turns | `task-started` events, by the task's role |
| Active time | From `case-opened` to the last event. The scripted operator answers at once, so nothing is subtracted | `events.jsonl` |
| Tokens | Sum of the `usage` each `task-completed` event carries. It leaves out the dispatcher's own tokens | `events.jsonl` |
| Suite runs | How many times `bin/test` ran with no file argument, over all tasks | The run lists in the developer, QA, and security outputs |
| Operator answers | How many times the operator was asked | `human-response` events |

Counting is arithmetic over a few hundred lines: do it with `grep -c` and a sum, not by reading the log.

## Reading the Numbers

- Two runs of the same framework version differ. Run each version **twice** and treat a difference under about 15% as noise.
- Compare only valid, unassisted runs. A cheaper run that missed the seeded defect is not an improvement.
- The fixture's suite takes milliseconds on purpose: the benchmark measures the framework's own overhead. Suite runs are counted, not timed.
