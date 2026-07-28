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
  'templates', 'meta', 'private', 'journal', 'daily'
)

# OneDrive conflict copies. A vault synced through OneDrive can quietly
# sprout "Note-DESKTOP-AB1CD.md" beside "Note.md"; if the original carried
# publish: true, so does the copy.
$excludeFiles = @(
  '*-DESKTOP-*.md', '*-LAPTOP-*.md', '* - Copy.md', '*.conflict.md'
)

$roboArgs = @(
  $VaultPath, $target, '*.md',
  '/MIR',
  '/XD') + $excludeDirs + @('/XF') + $excludeFiles + @(
  '/NFL', '/NDL', '/NJH', '/NJS', '/NP'
)

if ($WhatIfPreference) { $roboArgs += '/L' }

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
$published = (Select-String -Path (Join-Path $target '**\*.md') `
                -Pattern '^publish:\s*true' -List -ErrorAction SilentlyContinue |
              Measure-Object).Count
Write-Host "$published carry 'publish: true' and will go live"
if ($published -eq 0) {
  Write-Warning "Nothing is marked for publication - the build will be empty. Add the 'publish' property in Obsidian."
}

Write-Host ''
Write-Host 'Next: review before publishing.'
Write-Host '  git -C "' -NoNewline; Write-Host $PSScriptRoot -NoNewline; Write-Host '" status'
Write-Host '  npx quartz build   # then check public/ for anything unexpected'
