<#
.SYNOPSIS
  One-way mirror from an Obsidian vault into this repo's content/ folder.

.DESCRIPTION
  Copies markdown out of the vault and nothing else, then leaves the result
  for you to review with `git diff` before committing.

  Three deliberate choices:

  * Only *.md is copied. Quartz's publish filter gates markdown only - its
    own docs are explicit that images, PDFs and other binaries are emitted
    and public regardless of any filter. Excluding them at the copy step is
    a stronger guarantee than excluding them at the build step, because a
    file that never enters the repo cannot be published by a later config
    mistake.

  * /MIR mirrors deletions. Removing a note from the vault removes it here,
    so `git status` is an honest picture of what is about to go live rather
    than an ever-growing pile. Note the flip side: deleting a published note
    404s its URL for anyone who linked it. Add an `aliases:` entry and let
    the alias-redirects plugin cover the old slug if that matters.

  * It does not commit or push. The review is the point.

  Publication is opt-in: a note ships only if its properties contain
  `publish: true`. Everything else is copied here but filtered at build.

.PARAMETER VaultPath
  Path to the Obsidian vault root.

.PARAMETER WhatIf
  List what would change without touching anything.

.EXAMPLE
  .\sync-vault.ps1 -VaultPath "C:\Users\knara\Documents\vault"
  git -C . status
#>
[CmdletBinding(SupportsShouldProcess)]
param(
  [Parameter(Mandatory, Position = 0)]
  [string]$VaultPath
)

$ErrorActionPreference = 'Stop'

if (-not (Test-Path -LiteralPath $VaultPath -PathType Container)) {
  throw "Vault not found: $VaultPath"
}

$target = Join-Path $PSScriptRoot 'content'
if (-not (Test-Path -LiteralPath $target)) {
  New-Item -ItemType Directory -Path $target | Out-Null
}

# Obsidian's own state, build artefacts, and anything that reads as a
# scratch or admin area. Add to this list rather than relying on the
# publish flag alone - defence in depth is the whole design here.
$excludeDirs = @(
  '.obsidian', '.trash', '.git', '.smart-env',
  'templates', 'meta', 'private', 'journal', 'daily',
  # brain2's own scratch and admin areas. '1 fleeting' is by definition
  # unfinished thinking. '4 management' is the one that matters: it holds
  # verbatim transcripts of other people's YouTube videos, plus prompt
  # files and binaries. The publish flag would keep those off the *site*,
  # but this repo is PUBLIC - copying them here publishes them on GitHub
  # whatever the build then does. The gate has to be the copy, not the build.
  '1 fleeting', '4 management'
)

# OneDrive conflict copies. A vault synced through OneDrive can quietly
# sprout "Note-DESKTOP-AB1CD.md" beside "Note.md"; if the original carried
# publish: true, so does the copy.
$excludeFiles = @(
  '*-DESKTOP-*.md', '*-LAPTOP-*.md', '* - Copy.md', '*.conflict.md',
  # Vault plumbing, not notes.
  'AGENTS.md', 'CLAUDE.md',
  # --- repo-owned files, protected from /MIR ---------------------------
  # /XF excludes a name from the *destination* scan as well as the source,
  # so these survive the mirror instead of being purged as "extras".
  #
  #   index.md               the site's landing page. Site chrome, not a
  #                          note - it has to exist even when the vault is
  #                          empty or `/notes/` 404s.
  #   NOT-PUBLISHED-canary.md the fixture the CI publication-gate guard
  #                          greps for. Without this line the first sync
  #                          deletes it and the guard passes vacuously
  #                          forever - it would be looking for a file that
  #                          no longer exists.
  #
  # Cost of the `index.md` entry: a vault note literally named `index.md`
  # will never sync. Quartz's folder-page plugin generates folder listings
  # on its own, so folder notes are not needed for navigation.
  'index.md', 'NOT-PUBLISHED-canary.md'
)

$roboArgs = @(
  $VaultPath, $target, '*.md',
  '/MIR',
  '/XD') + $excludeDirs + @('/XF') + $excludeFiles + @(
  '/NJH', '/NJS', '/NP'
)

# A dry run exists to show what would change, so keep robocopy's file list
# under -WhatIf and suppress it only on a real run.
if ($WhatIfPreference) { $roboArgs += '/L' }
else { $roboArgs += @('/NFL', '/NDL') }

Write-Host "vault  : $VaultPath"
Write-Host "content: $target"
Write-Host ''

& robocopy.exe @roboArgs | Write-Host

# robocopy exit codes are a bit field: < 8 is success, >= 8 is a real error.
# 0 means nothing changed, 1 means files were copied, 2 extras removed, etc.
$code = $LASTEXITCODE
if ($code -ge 8) { throw "robocopy failed with exit code $code" }

$count = (Get-ChildItem -LiteralPath $target -Recurse -Filter *.md -File |
          Measure-Object).Count
Write-Host ''
Write-Host "$count markdown files in content/"

# The publish flag is the gate, so report it. A sync that leaves this at 0
# builds an empty site.
# Two bugs lived here. PowerShell's -Path globbing does not treat `**` as
# recursive - it behaves like a single `*`, so this only ever looked one
# directory down and missed content/ root entirely. And the pattern required
# a bare `true`, while Obsidian's properties UI writes `publish: "true"` when
# the property is typed as Text rather than Checkbox - which is exactly what
# brain2 currently has. Together they reported 1 where the answer was 8, and
# would report 0 for the real vault. Enumerate recursively, accept both forms
# (the explicit-publish filter itself accepts `true` and `"true"`).
$published = (Get-ChildItem -LiteralPath $target -Recurse -Filter *.md -File |
              Select-String -Pattern '^publish:\s*(true|"true"|''true'')\s*$' -List |
              Measure-Object).Count
Write-Host "$published carry 'publish: true' and will go live"
if ($published -eq 0) {
  Write-Warning "Nothing is marked for publication - the build will be empty. Add the 'publish' property in Obsidian."
}

Write-Host ''
Write-Host 'Next: review before publishing.'
Write-Host '  git -C "' -NoNewline; Write-Host $PSScriptRoot -NoNewline; Write-Host '" status'
Write-Host '  npx quartz build   # then check public/ for anything unexpected'
