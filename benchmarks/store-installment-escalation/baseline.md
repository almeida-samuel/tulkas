# Baseline

One row per run. Compare a row only with rows of the same fixture state; when the fixture, the request, or the operator script changes, start a new table and say what changed.

Columns are defined in the [benchmarks README](../README.md#what-is-measured). This context has no code and no suite, so Suite runs is always `n/a`.

## Fixture as of 1.0.0-beta.11

| Date | Framework version | Dispatcher model | Valid | Assisted | Invocations (orchestrator / specialist) | Active time (min) | Tokens | Suite runs | Operator answers | Notes |
|---|---|---|---|---|---|---|---|---|---|---|
| 2026-12-01 | 1.0.0-beta.11 | Sonnet 5.5 | yes | no | 19 (13 / 6) | 8.0 | 0.71M (subagents only) | n/a | 2 | First run of this context on the current case protocol: nothing broke, no retries, no rejected outputs. Inventory, compliance and finance ran in parallel, then their specialists. Finance escalated the $7,800 financed amount to the general manager, who sent it on to the operator as an approval request instead of deciding it; with the scripted answer (rule 2), the escalation took 4 turns end to end (finance, GM, GM, finance) and 3.1 min. The quote offers PLAN-3, PLAN-6 and PLAN-12 (amortization checked) for 72 hours; the background check is `no-record`, labeled fictional. Only INV-0006 and RES-0003 changed in the records, written by the inventory orchestrator. Closing ran 30 s after `case-closed`: one `jq` fold, no helper. The process ran 8.8 min. The dispatcher used 0.26M tokens + 6.19M cache reads over 53 messages, not counted. 11 permission denials, all specialists reading `~/.claude/rules/firearm-store/` (not in the run's allowlist; added since). $4.86 at list price. |
