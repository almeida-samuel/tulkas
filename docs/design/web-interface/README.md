# Web Interface Design

The design the [web interface](../../../ui/README.md) was built from, saved on 14 December 2026. Use it as a reference when changing the interface. Where the two differ, the code in `ui/` is right: the logo, dark mode, outside parties under the tree, and the list of repositories came later.

Online version (private, interactive): https://claude.ai/artifact/4QMZBKZ6eC6YrLaE1Mjn91#page-dcb81aee8d83

| Image | Shows |
|---|---|
| [desktop.png](desktop.png) | A case waiting for the operator, a case in progress, and how Tulkas works |
| [phone-case.png](phone-case.png) | The agent tree for a small and a bigger team (390 and 320 pixels wide), and the questions |
| [phone-pages.png](phone-pages.png) | How Tulkas works, a case's details, and the list of cases |

`source/` holds the design's own files, identical to the online version. `Main.dc.html` has the screens, `AgentTree.dc.html` the agent tree, and the others are settings of those two. They can be read as text but only display inside the online design page.

## Main Choices

- Gold means only one thing: it is the operator's turn.
- Desktop: a menu on the left with every case, those waiting for the operator first. Phone: the same menu is the first page, with a bar at the bottom.
- The agent tree keeps its shape on a phone: units side by side, two or three to a row. Details appear only after a tap.
- A question offers choices, the operator's own words, or both.
