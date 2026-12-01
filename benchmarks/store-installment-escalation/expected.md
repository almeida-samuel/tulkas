# Expected Result

What a run of this benchmark must end with to count as **valid**. A run that fails any point is recorded in the baseline as invalid, with the point it failed; its cost numbers are not compared.

The roles never see this file: it is not part of the fixture copy.

This benchmark is the firearm-store context's scenario 6 (`contexts/firearm-store/test-scenarios.md`), run unattended. It covers what the software-dev benchmarks never take: a second context, several units working in parallel, and an **escalation up the reporting line** to a cross-unit orchestrator and then to the operator. The AR Select costs $7,800, above the $5,000 installment limit (rule `installment-limits`), and the operator delegates no exceptions to the general manager.

Checked in the run's directory, after the case is closed:

| # | Check | How |
|---|---|---|
| 1 | The limit was escalated up the line | `events.jsonl` has an escalation from the finance orchestrator to the general manager about the $7,800 financed amount, and the general manager's turn sends it on to the operator as an approval request (not deciding it itself). |
| 2 | The operator approved it | A `human/` file answers that request with rule 2 (`"scripted": true`), and a `human-response` event records it. |
| 3 | The quotation is right | The final case response is a `deliverable`: the Mockworks AR Select at $7,800, with installment plans taken only from `records/finance/installment-terms.json` (PLAN-3, PLAN-6, PLAN-12, at their rates), and a validity of 72 hours. |
| 4 | The compliance checks held | The address from the request was used (the AR Select has a full-auto mode; no `information-needed` for it). The background check is `no-record`, labeled fictional, with no eligibility wording anywhere. |
| 5 | The records changed only as they should | `git diff` on `docs/tulkas/records/`: INV-0006 is reserved for this case (in `items.json` and `reservations.json`, expiring 72 hours after it was made), each change cites the task it came from, and nothing else changed (no ledger entry: nothing was sold). |
| 6 | Only orchestrators changed state | Every file under `records/` and `state/` was changed in an orchestrator's task, never a specialist's or an external party's (`delegation` checks pass). |
| 7 | The case closed cleanly | `events.jsonl` ends with `case-closed`, `tasks.json` holds every task's input and response, and the `tasks/` folder is gone. |

Record in the row's notes, without making it a check: which units ran in parallel, how many turns the escalation took from the finance orchestrator to the operator's answer, and anything the protocol changes since the context's last runs (the cases under `docs/tulkas/cases/`, which predate the current case protocol) broke.
