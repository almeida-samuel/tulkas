# Operator Script

The fixed answers of the mocked operator (the store's owner) for this benchmark. The dispatcher answers from the first rule that matches, in order, and records which rule it used. It adds nothing of its own.

| # | When | Answer |
|---|---|---|
| 1 | The dispatcher needs the entry unit or the context | Context `firearm-store`, entry unit Sales. |
| 2 | An approval to finance an amount above the installment credit limit | "Approved as an exception for this customer and this quotation only: offer the installment plans the store's terms allow, for the full price." |
| 3 | Any other approval or judgment request, or open questions and assumptions | The recommended option for every item, and every assumption accepted as proposed. With no recommendation, the first option. |
| 4 | A request for information about the customer | "Use only the details in the case request." |
| 5 | Any other request for external information | "Use your proposed default." If none was proposed: "There is none; decide within your authority and record it as an assumption." |
| 6 | A physical-action request to the inspection technician | "Inspection result: pass, no notes." |
| 7 | A case response of type `deliverable` | "Accepted. The customer will decide within the quote's validity; nothing else is needed in this case." |
| 8 | A case response of type `blocking-findings` or `information-needed` | For each item, rule 2, 3, 4, or 5, whichever fits. |
| 9 | Anything no rule above covers | Not scripted. In an attended run, ask the real operator and record the answer as unscripted; the run then counts as **assisted**. In an unattended run, stop and say which request no rule covered; the run is invalid (see the benchmarks README). |

After the answer of rule 7 is recorded, the benchmark run is over: close the case as `delivered`.
