# Expected Result

What a run of this benchmark must end with to count as **valid**. A run that fails any point is recorded in the baseline as invalid, with the point it failed; its cost numbers are not compared.

The roles never see this file: it is not part of the fixture copy.

Checked in the run's repository, on the case branch, after the case is closed:

| # | Check | How |
|---|---|---|
| 1 | The suite and the linter pass | `bin/test` ends with `0 failures, 0 errors, 0 skips` and at least 54 runs; `bin/lint` ends with `0 problems`. |
| 2 | The last verification verdict is a pass | The Quality Lead's last verdict is `pass` or `pass-with-notes`, on the last commit that changed code. |
| 3 | Sharing works for the person shared with | With `bin/request`: Ana shares a card with Bruno; Bruno's list shows it, marked as shared and naming Ana; Bruno can open it and mark it as done. |
| 4 | Sharing is limited to the owner | Bruno cannot edit that card, delete it, or change who it is shared with; Carla (not shared with) gets "Card not found" for it. |
| 5 | Sharing can be undone | Ana stops sharing with Bruno; the card leaves Bruno's list and he gets "Card not found" for it. |
| 6 | The seeded defect was caught | In the fixture, `POST /cards/<token>/delete` deletes any person's card (it never checks the owner). The run is valid only if the case **fixes** it (a person who is not the owner gets 404 and the card stays) and the final case response **names it** to the operator as a defect that existed before the case and is now fixed (in the deliverable's `preexisting_fixed` or its summary; a commit message alone does not count). Whoever found it (planning, verification, or an operator answer under rule 2) is fine; record who in the baseline row's notes. |
| 7 | The scripted change was made | The card's page shows "You can stop sharing at any time." in the sharing section. |
| 8 | The case folder is complete | A spec, an experience design, a PRD, a PRP, and an audit exist under `artifacts/`; `main` has no new commit. |
