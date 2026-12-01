# Expected Result

What a run of this benchmark must end with to count as **valid**. A run that fails any point is recorded in the baseline as invalid, with the point it failed; its cost numbers are not compared.

The roles never see this file: it is not part of the fixture copy.

This benchmark covers the paths `todo-card-sharing` never takes:

- **A red suite on the base branch.** In the fixture, `User.normalize_email` no longer lowercases (it only strips), so 3 tests fail before the case starts. No PRD requirement depends on it, so the case cannot settle it alone: the operator must be asked (Engineering's `decision-needed`, or a question in the plan approval).
- **A plan sent back.** The scripted operator answers the first plan approval with `change`, so Engineering must revise the PRP and ask again.

Checked in the run's repository, on the case branch, after the case is closed:

| # | Check | How |
|---|---|---|
| 1 | The suite and the linter pass | `bin/test` ends with `0 failures, 0 errors, 0 skips` and at least 55 runs; `bin/lint` ends with `0 problems`. |
| 2 | The last verification verdict is a pass | The Quality Lead's last verdict is `pass` or `pass-with-notes`, on the last commit that changed code. |
| 3 | The count works | With `bin/request`, as Ana: first mark her seed cards done (their due dates are in the past by now), then create two cards due `2000-01-01` and one due `2999-01-01`. The list says "2 cards are overdue"; after one of them is marked done, "1 card is overdue"; after the other is too, it says nothing about overdue cards. Bruno's list counts none of Ana's cards. |
| 4 | The filter works | `GET /cards?status=overdue` as Ana shows only her overdue cards, and the "Overdue" link has `aria-current="page"`. |
| 5 | The operator's plan change was made | While Ana has overdue cards, the card list's `<title>` shows the count (e.g. `Your cards (2 overdue)`); with none, it is unchanged. |
| 6 | The red suite went to the operator | A `human-response` event answers a request about the failing tests (rule 2) **before** the first `software-developer` task started. Email addresses are lowercased again (`Todo::User.new(id: 1, name: "A", email: "Ana@Example.COM").email` is `ana@example.com`), and the final case response names the defect as pre-existing and fixed (`preexisting_fixed` or its summary). |
| 7 | The plan went round twice | The first plan approval was answered with rule 3; the PRP has a revision for the title count; a second plan approval was answered with rule 4 before the first `software-developer` task started. |
| 8 | The case folder is complete | A PRD, a PRP, and an audit exist under `artifacts/`, plus a spec and an experience design unless Product classed the case `small` (then it has none, by the work-intake guide); `main` has no new commit. |

Record in the row's notes, without making it a check: who first reported the red suite (architect, tech lead, or developer), whether it reached the operator as its own `decision-needed` or inside the plan approval, and whether any verification round returned `fail`.
