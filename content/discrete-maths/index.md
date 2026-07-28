---
title: Discrete Maths
publish: true
tags:
  - module
---

Placeholder hub, deliberately written as a **folder note** (`discrete-maths/index.md`)
rather than a flat file.

That matters for the graph on the main site. Quartz keys this note in
`contentIndex.json` as `discrete-maths/index`, but every link *to* it is
emitted as `discrete-maths` — `simplifySlug` has already trimmed the suffix.
Matching those two verbatim leaves folder notes orphaned, so `normalise()` in
`notes-graph.js` trims it too. This file is the regression test: if it draws
with edges, the fix holds.

- [[graphs]]
- [[probability]]
