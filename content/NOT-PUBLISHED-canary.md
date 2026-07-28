---
title: Canary
---

**This note has no `publish` property and must never appear in the build.**

It exists so the publication gate can be tested rather than assumed. If
`public/not-published-canary.html` exists after a build, or this title shows
up in `static/contentIndex.json`, then `explicit-publish` is not doing its
job and the vault must not be synced until it is.

The CI workflow greps for exactly this and fails the build.

It also links to [[probability]], so a leak would be visible in the graph too.
