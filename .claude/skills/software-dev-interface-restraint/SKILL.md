---
name: software-dev-interface-restraint
description: "software-dev guide for ux-designer, software-developer, qa-developer: Keep what people see free of unmotivated decoration, leaked internals, false status, and empty copy, whenever the work touches an interface."
user-invocable: false
---

# Interface Restraint

| | |
|---|---|
| **ID** | `interface-restraint` |
| **Used by** | [ux-designer](../../agents/software-dev-ux-designer.md) (designs with it), [software-developer](../../agents/software-dev-software-developer.md) (checks the change before finishing), [qa-developer](../../agents/software-dev-qa-developer.md) (audits with it) |

Guides shape how a role works; they are not enforced. Enforced constraints are rules.

## Purpose

Generated interfaces drift toward the same habits: decoration that says nothing, labels that describe how the product was built, status markers on things that never change, and copy written to sound impressive. This guide is the check against them. One question decides every element: **does it tell the person where they are, what state things are in, or what to do next?** If not, it is unmotivated: remove it.

Adapted from the public-domain *LLM UI Smells* checklist (gist.github.com/birep/bb865b2799d3f86d55fde62d7911afbb).

## When It Applies

Whenever the work changes something people see or read: a screen, page, component, its styling, or its wording (including messages, emails, and notifications). When the work touches no interface, record "not applicable: no interface" and skip the rest.

## What Wins Over This Guide

- **The repository's guidance and its product.** A documented brand, design system, palette, typeface, or icon set is followed, even where it resembles a smell below. Consistency with the existing product beats a cleaner idea used once.
- **Only what the work introduces.** A smell already present in a surface the work merely touches is not this case's finding: the auditor lists it under *Outside this case*; the developer leaves it alone unless the PRP says otherwise.

## The Checks

Cite each by its ID.

| ID | Smell | Check | Fix |
|---|---|---|---|
| **IR-1** | Decorative labels | Small uppercase, spaced-out, or numbered labels above headings or sections (`01 — OVERVIEW`, `// STATUS`) that add nothing the heading doesn't say. | Remove them. Keep monospace and numbering for real codes, identifiers, and output. |
| **IR-2** | Leaked internals | Text that describes how the product is built or the instructions behind the work: the stack, the architecture, "processed locally", "no mocks", the request or brief echoed as a slogan, internal field or state names shown as labels, system states phrased from the server's side ("not processed yet") instead of the person's. | Read every string as the person using the product. Delete what they don't need; reword the rest in their terms. |
| **IR-3** | False status | Badges, pills, dots, or animation on states that are normal or permanent (`ACTIVE` while signed in, `LIVE` or `SYNCED` on a static page, `VERIFIED` on the product's own content). | Show status only for exceptional or changing states (disconnected, failed, 3 items left). Animate only while something is actually in progress. |
| **IR-4** | Default palette | Colors, gradients, glows, or blurred background shapes the product doesn't already use, chosen by default rather than by the product (the stock indigo/violet accent, diagonal gradients, ambient blobs). | Use the product's palette: neutrals plus its accent. A flat color wherever a gradient isn't saying something. |
| **IR-5** | Container overuse | Boxes inside boxes, every item in its own bordered card, tabs or notches sticking out of card edges, grids of identical cards where the content has a clear priority. | Structure with spacing, dividers, and type size. Give the main content the most room; keep secondary details compact. |
| **IR-6** | Emoji decoration | Emoji in headings, navigation, buttons, or list markers. | Remove them. Where an icon helps, use the product's icon set, one style, each icon with a single meaning. |
| **IR-7** | Performative copy | Marketing verbs (elevate, supercharge, unleash, empower, seamless), "not just X, it's Y" formulas, several slogans on one screen, a hint that repeats its button, a disabled button labeled with an instruction. | Plain nouns and verbs that say what the screen does ("Open tasks", "Assign bugs and track progress"). One clear label; no sentence repeating it. |
| **IR-8** | Fashionable restyle | A look that follows a current trend rather than the product: cream paper backgrounds, editorial serifs paired with monospace, earthy accents, `//` on headings, applied to a product that doesn't look like that. | Match the product's existing look and its domain. |

## How Each Role Uses It

- **UX designer**: apply it to the screens, states, and wording of the experience design. State its effect in product terms (which states show a marker, what each message says), never as styling instructions: the design stays under [product-language](../software-dev-product-language/SKILL.md). A status shown in a normal, permanent state (IR-3) and wording that fails IR-2 or IR-7 are the usual slips.
- **Software developer**: before finishing, check every interface the diff changes against IR-1 to IR-8, fix what the change introduced, and report each check in `interface_checks`. Where the PRP or the experience design asks for something a check flags, follow the plan and note it; don't redesign.
- **QA developer**: check the diff's interface changes against IR-1 to IR-8 in the audit's conformance step, citing the ID and `file:line`. Severity on the audit's scale: IR-2 and IR-3 mislead the person (**3**); the rest are cosmetic (**4**), unless the repository's guidance makes them a rule. List the checks under `conformance` (checked, or skipped with "no interface").
