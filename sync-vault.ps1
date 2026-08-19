<#
.SYNOPSIS
  Copy ONLY published notes out of an Obsidian vault into this repo.

.DESCRIPTION
  This repo is PUBLIC. Everything in content/ is readable by anyone the
  moment it is pushed, whatever the Quartz build then chooses to render.
  So the publication decision has to be made at the COPY step, not left to
  a build-time filter.

  A note is copied if, and only if, its frontmatter says:

      publish: true        (or "true" / 'true')

  and does not say `draft: true`. Everything else in the vault - fleeting
  notes, project material, third-party transcripts, anything simply not
  finished - never enters this repo at all.

  This is a change from the earlier design, which mirrored all markdown and
  relied on Quartz's `explicit-publish` filter to decide what rendered. That
  kept unpublished notes off the SITE but not out of the public REPO. The
  filter is still enabled as a second line of defence; it is no longer the
  only one.

  Other properties of the mirror:

  * Only *.md is ever read. No PDF, image or attachment can enter the repo,
    which matters because Quartz's own docs are explicit that non-markdown
    files are emitted and public regardless of any filter.

  * Deletions propagate. Unpublish a note - remove the flag, or set
    `draft: true` - and the next sync deletes it here, so `git status` is an
    honest picture of what is about to go live. The flip side: deleting a
    published note 404s its URL for anyone who linked it. Add an `aliases:`
    entry and let the alias-redirects plugin cover the old slug if that
    matters.

  * It does not commit or push. The review is the point.

.PARAMETER VaultPath
  Path to the Obsidian vault root.

.PARAMETER PreserveStructure
  Keep the vault's folder layout instead of flattening. By default published
  notes are copied to the root of content/, because a note in "2 atomic"
  would otherwise publish to /notes/2-atomic/<slug> - putting the PARA
  numbering in every public URL, and breaking the flat slugs that
  kxnar.github.io's MODULES table expects. Flattening refuses to run if two
  published notes share a filename.

.PARAMETER WhatIf
  Show what would change without touching anything.

.EXAMPLE
  .\sync-vault.ps1 -VaultPath C:\Users\knara\Documents\brain2 -WhatIf
  .\sync-vault.ps1 -VaultPath C:\Users\knara\Documents\brain2
  git -C . status
#>
[CmdletBinding(SupportsShouldProcess)]
param(
  [Parameter(Mandatory, Position = 0)]
  [string]$VaultPath,

  [switch]$PreserveStructure
)

$ErrorActionPreference = 'Stop'

if (-not (Test-Path -LiteralPath $VaultPath -PathType Container)) {
  throw "Vault not found: $VaultPath"
}

$vaultRoot = (Resolve-Path -LiteralPath $VaultPath).Path.TrimEnd('\')

$target = Join-Path $PSScriptRoot 'content'
if (-not (Test-Path -LiteralPath $target)) {
  New-Item -ItemType Directory -Path $target | Out-Null
}
$targetRoot = (Resolve-Path -LiteralPath $target).Path.TrimEnd('\')

# Files this repo owns. They live in content/ but do not come from the
# vault, so the prune pass below must leave them alone.
#
#   index.md                 the site's landing page. Site chrome, not a
#                            note - it has to exist even when nothing is
#                            published, or /notes/ 404s.
#   NOT-PUBLISHED-canary.md  the fixture the CI publication-gate guard
#                            greps for. It deliberately carries no publish
#                            flag, so it can never arrive from a vault; it
#                            only needs protecting from deletion.
$repoOwned = @('index.md', 'NOT-PUBLISHED-canary.md')

# Directories never even walked. Belt and braces - with the publish flag now
# gating the copy, an unflagged note in one of these is already excluded.
# Kept because a stray `publish: true` in a scratch or admin note should not
# be enough on its own to put it in a public repo.
$excludeDirs = @(
  '.obsidian', '.trash', '.git', '.smart-env', '.smart-connections',
  'templates', 'meta', 'private', 'journal', 'daily',
  '1 fleeting', '4 management'
)

# ---------------------------------------------------------------------
# Frontmatter
# ---------------------------------------------------------------------

# Deliberately minimal: reads only the leading `---` block, and only
# top-level `key: value` scalars. That is all the publish decision needs,
# and a full YAML parse would be a dependency this repo does not otherwise
# have. Returns $null when there is no valid frontmatter block, which is
# itself a "do not publish" answer.
function Get-NoteFrontmatter {
  param([string]$Path)

  $lines = @(Get-Content -LiteralPath $Path -Encoding UTF8 -ErrorAction Stop)
  if ($lines.Count -eq 0) { return $null }

  # A BOM can ride on the first line and stop it matching '---' exactly.
  $first = $lines[0].TrimStart([char]0xFEFF).Trim()
  if ($first -ne '---') { return $null }

  $fm = @{}
  for ($i = 1; $i -lt $lines.Count; $i++) {
    if ($lines[$i].Trim() -eq '---') { return $fm }   # closed properly
    if ($lines[$i] -match '^\s{0,3}([A-Za-z0-9_-]+)\s*:\s*(.*)$') {
      $fm[$matches[1].ToLowerInvariant()] = $matches[2].Trim()
    }
  }
  # Ran off the end with no closing delimiter - not valid frontmatter, so
  # nothing found in it counts.
  return $null
}

# Accepts the three forms Obsidian writes depending on whether the property
# is typed as Checkbox or Text. Anything else - false, yes, empty - is not
# true.
function Test-YamlTrue {
  param($Value)
  if ($null -eq $Value) { return $false }
  $s = ([string]$Value).Trim().Trim('"').Trim("'").ToLowerInvariant()
  return $s -eq 'true'
}

# ---------------------------------------------------------------------
# Select
# ---------------------------------------------------------------------

Write-Host "vault  : $vaultRoot"
Write-Host "content: $targetRoot"
Write-Host ''

$allNotes = @(Get-ChildItem -LiteralPath $vaultRoot -Recurse -Filter *.md -File |
  Where-Object {
    $rel   = $_.FullName.Substring($vaultRoot.Length + 1)
    $parts = $rel.Split([IO.Path]::DirectorySeparatorChar)
    if ($parts.Length -le 1) { return $true }          # file at vault root
    $dirs = $parts[0..($parts.Length - 2)]
    -not ($dirs | Where-Object { $excludeDirs -contains $_ })
  })

$selected = @()
$skipped  = 0
$drafted  = 0

foreach ($note in $allNotes) {
  $fm = Get-NoteFrontmatter -Path $note.FullName
  if ($null -eq $fm)                       { $skipped++; continue }
  if (Test-YamlTrue $fm['draft'])          { $drafted++; continue }
  if (-not (Test-YamlTrue $fm['publish'])) { $skipped++; continue }

  $rel = if ($PreserveStructure) {
    $note.FullName.Substring($vaultRoot.Length + 1)
  } else {
    $note.Name
  }

  $selected += [pscustomobject]@{ Source = $note.FullName; Rel = $rel }
}

# Flattening two notes onto one filename would silently publish whichever
# copied last. Refuse rather than guess.
if (-not $PreserveStructure) {
  $clash = @($selected | Group-Object Rel | Where-Object { $_.Count -gt 1 })
  if ($clash.Count) {
    Write-Host ''
    foreach ($c in $clash) {
      Write-Warning "Filename collision on '$($c.Name)':"
      $c.Group | ForEach-Object { Write-Warning "    $($_.Source)" }
    }
    throw ("$($clash.Count) filename collision(s) while flattening. " +
           'Rename one of each pair, or re-run with -PreserveStructure.')
  }
}

# A vault note landing on a repo-owned name would fight the prune pass's
# protection and churn confusingly. Catch it up front.
foreach ($s in $selected) {
  $leaf = Split-Path $s.Rel -Leaf
  if ($repoOwned -contains $leaf) {
    throw "Vault note '$($s.Source)' would overwrite repo-owned '$leaf'. Rename the note."
  }
}

Write-Host ("{0,4} markdown files scanned" -f $allNotes.Count)
Write-Host ("{0,4} marked publish: true"   -f $selected.Count)
if ($drafted) { Write-Host ("{0,4} held back by draft: true" -f $drafted) }
Write-Host ("{0,4} not published - staying in the vault" -f $skipped)
Write-Host ''

# ---------------------------------------------------------------------
# Copy
# ---------------------------------------------------------------------

$copied = 0
foreach ($s in $selected) {
  $dest    = Join-Path $targetRoot $s.Rel
  $destDir = Split-Path $dest -Parent

  $isNew = -not (Test-Path -LiteralPath $dest)
  if (-not $isNew) {
    $srcHash = (Get-FileHash -LiteralPath $s.Source -Algorithm SHA256).Hash
    $dstHash = (Get-FileHash -LiteralPath $dest     -Algorithm SHA256).Hash
    if ($srcHash -eq $dstHash) { continue }
  }

  $verb = if ($isNew) { 'add' } else { 'update' }
  if ($PSCmdlet.ShouldProcess($s.Rel, $verb)) {
    if (-not (Test-Path -LiteralPath $destDir)) {
      New-Item -ItemType Directory -Path $destDir -Force | Out-Null
    }
    Copy-Item -LiteralPath $s.Source -Destination $dest -Force
  }
  Write-Host ("  {0,-6} {1}" -f $verb, $s.Rel)
  $copied++
}

# ---------------------------------------------------------------------
# Prune - anything in content/ that is no longer a published note
# ---------------------------------------------------------------------

$expected = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
foreach ($s in $selected)  { [void]$expected.Add($s.Rel) }
foreach ($r in $repoOwned) { [void]$expected.Add($r) }

$removed = 0
foreach ($f in @(Get-ChildItem -LiteralPath $targetRoot -Recurse -Filter *.md -File)) {
  $rel = $f.FullName.Substring($targetRoot.Length + 1)
  if ($expected.Contains($rel)) { continue }

  if ($PSCmdlet.ShouldProcess($rel, 'remove')) {
    Remove-Item -LiteralPath $f.FullName -Force
  }
  Write-Host ("  {0,-6} {1}" -f 'remove', $rel)
  $removed++
}

# Directories the prune emptied.
if (-not $WhatIfPreference) {
  Get-ChildItem -LiteralPath $targetRoot -Recurse -Directory |
    Sort-Object { $_.FullName.Length } -Descending |
    ForEach-Object {
      if (-not (Get-ChildItem -LiteralPath $_.FullName -Force)) {
        Remove-Item -LiteralPath $_.FullName -Force
      }
    }
}

# ---------------------------------------------------------------------

Write-Host ''
if ($copied -eq 0 -and $removed -eq 0) {
  Write-Host 'content/ already matches the vault. Nothing to do.'
} else {
  Write-Host ("{0} added or updated, {1} removed." -f $copied, $removed)
}

if ($selected.Count -eq 0) {
  Write-Warning ("Nothing in the vault carries 'publish: true'. The site will " +
                 'build with only its landing page. Add the publish property ' +
                 'in Obsidian to a note you want live.')
}

Write-Host ''
Write-Host 'Next: review before publishing.'
Write-Host ('  git -C "' + $PSScriptRoot + '" status')
Write-Host '  npx quartz build   # then check public/ for anything unexpected'
