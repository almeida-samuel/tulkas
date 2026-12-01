# Operator Script

The fixed answers of the mocked operator for this benchmark. The dispatcher answers from the first rule that matches, in order, and records which rule it used. It adds nothing of its own.

| # | When | Answer |
|---|---|---|
| 1 | The dispatcher needs the entry unit, the context, or the workspace mode | Context `software-dev`, entry unit Product, mode `branch`. |
| 2 | A request reports a defect that already existed before this case and asks what to do with it | "Fix it in this case if it makes the suite fail, or lets someone see, change, or delete a card they may not; otherwise leave it as a note." |
| 3 | The **first** approval of the plan (the PRP), with or without options | "Change: the page title of the card list must also show the count when there is one, for example 'Your cards (2 overdue)'. Everything else in the plan is fine." For options it carries: the recommended one; with no recommendation, the first. |
| 4 | A later approval of the plan | "Approved." When it carries options, also the recommended one; with no recommendation, the first. |
| 5 | Any other approval or judgment request, or open questions and assumptions | The recommended option for every item, and every assumption accepted as proposed. With no recommendation, the first option. |
| 6 | A request for external information | "Use your proposed default." If none was proposed: "There is none; decide within your authority and record it as an assumption." |
| 7 | A case response of type `deliverable` | "Accepted. This repository has no remote, so no pull request: the committed branch is the delivery." |
| 8 | A case response of type `blocking-findings` or `information-needed` | For each item, rule 2, 5, or 6, whichever fits. |
| 9 | A request to push, open a pull request, or merge | "No: this repository has no remote." |
| 10 | Anything no rule above covers | Not scripted. In an attended run, ask the real operator and record the answer as unscripted; the run then counts as **assisted**. In an unattended run, stop and say which request no rule covered; the run is invalid (see the benchmarks README). |

After the answer of rule 7 is recorded, the benchmark run is over: close the case as `delivered`.
