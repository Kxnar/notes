# notes

The Obsidian vault behind [kxnar.github.io](https://kxnar.github.io), published
with [Quartz 5](https://quartz.jzhao.xyz) to `https://kxnar.github.io/notes`.

Deployed by GitHub Actions on every push to `main`. Nothing is built locally
for production.

---

## Publication is opt-in

**A note goes live only if its properties contain `publish: true`.** Everything
else in `content/` is filtered out at build time by the `explicit-publish`
plugin, enabled in `quartz.config.yaml`.

This is deliberately the fail-closed direction. The vault holds course
material, marked work, personal feedback and other people's writing, mixed in
with notes that are fine to publish. An ignore-list would put every *future*
note on the public side by default, and would leak the first time something new
landed at the vault root. Opt-in cannot do that.

In Obsidian: open the note, add a property called `publish`, set it to `true`.

`draft: true` overrides it, so a note can be pulled back without losing its
publish flag.

### What the filter does not cover

Quartz's filters gate **markdown only**. Its docs are explicit that images,
PDFs and other binaries are emitted and publicly reachable regardless of any
filter setting. Three separate things stop them here:

1. `sync-vault.ps1` copies `*.md` and nothing else — a PDF never enters the repo.
2. `ignorePatterns` in `quartz.config.yaml` excludes them again at build time.
3. A CI guard fails the build if any document file reaches `public/`.

There is also a canary: `content/NOT-PUBLISHED-canary.md` carries no publish
property, and CI fails if it ever appears in the output. That turns "the gate
works" from an assumption into a test. Don't delete it, and don't publish it.

---

## Everyday use

```powershell
.\sync-vault.ps1 -VaultPath "<path to the vault>"
git status          # review — this is the real safety step
git add -A
git commit -m "notes: sync"
git push
```

The mirror is one-way and destructive in the repo direction: `/MIR` propagates
deletions, so `git status` reflects exactly what is about to change. Read it.

Pass `-WhatIf` to see what would change without touching anything.

Preview locally before pushing:

```powershell
npx quartz build --serve
```

---

## First-time setup

The repository does not exist on GitHub yet. To create it:

1. Create a new **public, empty** repo at `github.com/new` named `notes`
   (no README, no .gitignore, no licence — this repo already has history).
2. Point this clone at it and push:

   ```powershell
   git remote add origin https://github.com/Kxnar/notes.git
   git push -u origin main
   ```

3. In the repo: **Settings → Pages → Source: GitHub Actions**.
4. Wait for the workflow, then check `https://kxnar.github.io/notes/`.

No CNAME and no DNS work — this is a subpath of the `kxnar.github.io` user
site, and a stray CNAME file would break it. The `cname` plugin is disabled in
`quartz.config.yaml` for that reason.

`upstream` points at Quartz itself, so `git fetch upstream && git merge
upstream/v5` pulls in Quartz updates later. The clone is shallow, so run
`git fetch --unshallow upstream` first.

---

## The contract with kxnar.github.io

The main site is a separate repo (`Kxnar/kxnar.github.io`) and depends on this
one in two concrete ways. Both break silently, so they are worth knowing.

### 1. Module slugs

`MODULES` in the site's `script.js` links each module to `notes/<slug>`. A link
resolves only if a **published** note here has that exact slug. Quartz derives
slugs from the file path: lowercased, spaces to hyphens, `&` to `-and-`.

| site expects | needs a published note named |
| --- | --- |
| `probability` | `Probability.md` |
| `discrete-maths` | `Discrete Maths.md` |
| `functional-programming` | `Functional Programming.md` |
| `general-philosophy` | `General Philosophy.md` |
| `intro-to-logic` | `Intro to Logic.md` |
| `logic-and-probability` | `Logic and Probability.md` |
| `algorithms` | `Algorithms.md` |
| `imperative-programming` | `Imperative Programming.md` |
| `proof-systems` | `Proof Systems.md` |
| `alan-turing-philosophy` | `Alan Turing Philosophy.md` |
| `models-of-computation` | `Models of Computation.md` |
| `knowledge-reality` | `Knowledge Reality.md` |
| `linear-algebra` | `Linear Algebra.md` |
| `algos-datastructs` | `Algos Datastructs.md` |
| `continuous-maths` | `Continuous Maths.md` |
| `group-practical` | `Group Practical.md` |

Name the hub notes to match and nothing on the site needs editing. Where a
natural title differs, change the site's `MODULES` entry instead — it is one
line, and it keeps the mapping visible in the file that owns the module list
rather than hidden in frontmatter.

A module with no hub note should have its `notes` key **deleted** from
`MODULES`, not left pointing at a 404.

### 2. The graph index

The site draws the vault as a force-directed graph from
`static/graphIndex.json`, falling back to `static/contentIndex.json`. The slim
one is written by a post-build step in `deploy.yml`; the fallback keeps the
graph working against a stock build.

Both come from the `content-index` plugin, and `crawl-links` is what populates
the `links` array each entry carries. Disabling either empties the graph on the
main site with no error message there — which is why CI guards
`contentIndex.json`.

One subtlety the site handles: Quartz keys folder notes by their **full** slug
(`discrete-maths/index`) but emits links to them as **simple** slugs
(`discrete-maths`). `content/discrete-maths/index.md` exists as a live
regression test for that.

---

## Layout

| path | what |
| --- | --- |
| `content/` | the mirrored vault — **generated, do not hand-edit** |
| `quartz.config.yaml` | site config; the publish gate lives here |
| `sync-vault.ps1` | vault → `content/` mirror |
| `.github/workflows/deploy.yml` | build, guards, deploy |
| `public/` | build output, gitignored |

`content/` currently holds placeholder notes so the pipeline could be tested
before the real vault existed. The first `sync-vault.ps1` run replaces all of
them.
