#Requires -Version 7.0
<#
.SYNOPSIS
  Secret scan for the SyncWatch website, the same layers as the app's scripts/secret-scan.ps1.
  Never prints a secret value or a matching line.

.DESCRIPTION
  1. Value scan: loads the REAL secret values from the app repo's git-ignored .env.local and
     .env.ice.local (-AppRepo) and looks for them (raw, URL-encoded, lower-case) in this repo.
  2. gitleaks (the same pinned Docker image as the app, --redact) for generic secret patterns.
  3. Site rules: nothing on this site may show an IP address, a Metered hostname
     (<app-name>.metered.live), a Windows user path or an e-mail address. Reported by file and
     line number only.

  Images cannot be text-scanned: check every screenshot by eye (README, "Screenshots").

  Modes: Staged (pre-commit), Tree, History (pre-push), All (Tree + History).

.EXAMPLE
  pwsh -NoProfile -File scripts/secret-scan.ps1 -Mode All
#>
[CmdletBinding()]
param(
    [ValidateSet('Staged', 'Tree', 'History', 'All')]
    [string]$Mode = 'All',
    [string]$AppRepo = 'D:\dev\syncwatch',
    [switch]$SkipGitleaks
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$GitleaksImage = 'zricethezav/gitleaks:v8.28.0@sha256:cdbb7c955abce02001a9f6c9f602fb195b7fadc1e812065883f695d1eeaba854'
$MinSecretLength = 6
$repo = (git -C $PSScriptRoot rev-parse --show-toplevel).Trim()
$failed = $false

function Get-SecretValues([string]$Root) {
    $values = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $envFile = Join-Path $Root '.env.local'
    if (Test-Path $envFile) {
        foreach ($line in Get-Content $envFile) {
            if ($line -match '^\s*#' -or $line -notmatch '=') { continue }
            $v = ($line -split '=', 2)[1].Trim().Trim('"').Trim("'")
            if ($v) { [void]$values.Add($v) }
        }
    }
    $iceFile = Join-Path $Root '.env.ice.local'
    if (Test-Path $iceFile) {
        $text = Get-Content $iceFile -Raw
        foreach ($m in [regex]::Matches($text, '(?i)["'']?(username|credential)["'']?\s*:\s*["'']([^"'']+)["'']')) { [void]$values.Add($m.Groups[2].Value) }
    }
    $out = [System.Collections.Generic.List[string]]::new()
    foreach ($v in $values) {
        if ($v.Length -lt $MinSecretLength) { continue }
        $out.Add($v)
        $enc = [uri]::EscapeDataString($v); if ($enc -ne $v) { $out.Add($enc) }
        $low = $v.ToLowerInvariant(); if ($low -ne $v) { $out.Add($low) }
    }
    return , $out
}

# --- 1. Value scan -------------------------------------------------------------------------
$secrets = Get-SecretValues $AppRepo
$patternFile = $null
try {
    if ($secrets.Count -eq 0) {
        Write-Host "WARN  value scan: no secret values found in $AppRepo\.env.local / .env.ice.local (nothing to look for)."
    } else {
        $patternFile = [IO.Path]::GetTempFileName()
        [IO.File]::WriteAllLines($patternFile, $secrets)
        Write-Host "INFO  value scan: checking $($secrets.Count) secret variants (values not shown)."
        $hits = [System.Collections.Generic.List[string]]::new()
        if ($Mode -eq 'Staged') {
            $r = git -C $repo grep --cached -l -I -F -f $patternFile 2>$null
            if ($r) { $r | ForEach-Object { $hits.Add("staged:$_") } }
        }
        if ($Mode -in 'Tree', 'All') {
            $r = git -C $repo grep --untracked -l -I -F -f $patternFile 2>$null
            if ($r) { $r | ForEach-Object { $hits.Add("tree:$_") } }
        }
        if ($Mode -in 'History', 'All') {
            $revs = @(git -C $repo rev-list --all 2>$null)
            foreach ($rev in $revs) {
                $r = git -C $repo grep -l -I -F -f $patternFile $rev 2>$null
                if ($r) { $r | ForEach-Object { $hits.Add("commit:$_") } }
                $msg = git -C $repo log -1 --format=%B $rev
                foreach ($s in $secrets) { if ($msg -and $msg.Contains($s)) { $hits.Add("commit-message:$($rev.Substring(0, 12))"); break } }
            }
            Write-Host "INFO  value scan: $($revs.Count) commit(s) checked."
        }
        if ($hits.Count) {
            $failed = $true
            Write-Host 'FAIL  value scan: a real secret value was found in:' -ForegroundColor Red
            $hits | Sort-Object -Unique | ForEach-Object { Write-Host "        $_" -ForegroundColor Red }
        } else { Write-Host 'PASS  value scan: no secret values found.' -ForegroundColor Green }
    }
} finally {
    if ($patternFile -and (Test-Path $patternFile)) { Remove-Item $patternFile -Force }
}

# --- 2. Site rules -------------------------------------------------------------------------
# Text files only; this script itself is skipped (it names the patterns).
$rules = [ordered]@{
    'IPv4 address'        = '\b(?!127\.0\.0\.1\b)(?:(?:25[0-5]|2[0-4]\d|1?\d?\d)\.){3}(?:25[0-5]|2[0-4]\d|1?\d?\d)\b'
    'Metered hostname'    = '(?i)\b(?!app-name\b)[a-z0-9-]+\.metered\.live\b'
    'Windows user path'   = '(?i)\b[a-z]:\\users\\[^\\<"\s]+'
    'Local media path'    = '(?i)\b[a-z]:\\media\\'
    'E-mail address'      = '(?i)\b[a-z0-9._%+-]+@(?!instapay\b)[a-z0-9-]+\.[a-z]{2,}\b'
}
$textExt = '\.(html|css|js|mjs|json|txt|md|svg|ps1|xml|yml|yaml)$'
$files = @(switch ($Mode) {
    'Staged' { @(git -C $repo diff --cached --name-only --diff-filter=ACMR) }
    default { @(git -C $repo ls-files --cached --others --exclude-standard) }
})
$ruleHits = [System.Collections.Generic.List[string]]::new()
foreach ($f in $files) {
    if ($f -notmatch $textExt -or $f -like 'scripts/secret-scan.ps1' -or $f -like 'assets/licences/*') { continue }
    $text = if ($Mode -eq 'Staged') { (git -C $repo show ":$f") -join "`n" } else { Get-Content (Join-Path $repo $f) -Raw }
    if (-not $text) { continue }
    $lines = $text -split "`n"
    foreach ($name in $rules.Keys) {
        for ($i = 0; $i -lt $lines.Count; $i++) {
            if ($lines[$i] -match $rules[$name]) { $ruleHits.Add("${f}:$($i + 1)  $name") }
        }
    }
}
if ($ruleHits.Count) {
    $failed = $true
    Write-Host 'FAIL  site rules (file:line, content not shown):' -ForegroundColor Red
    $ruleHits | ForEach-Object { Write-Host "        $_" -ForegroundColor Red }
} else { Write-Host "PASS  site rules: $($files.Count) file(s), no IP address, relay hostname, local path or e-mail." -ForegroundColor Green }

# --- 3. gitleaks ---------------------------------------------------------------------------
if (-not $SkipGitleaks) {
    $docker = Get-Command docker -ErrorAction SilentlyContinue
    $dockerOk = $false
    if ($docker) { & $docker.Source info *> $null; $dockerOk = ($LASTEXITCODE -eq 0) }
    if (-not $dockerOk) {
        Write-Host 'FAIL  gitleaks: Docker is not running. Start Docker Desktop, or re-run with -SkipGitleaks.' -ForegroundColor Red
        $failed = $true
    } else {
        $hasCommits = [bool](git -C $repo rev-list -n 1 --all 2>$null)
        $common = @('run', '--rm', '-v', "${repo}:/repo:ro", '-e', 'GIT_CONFIG_COUNT=1', '-e', 'GIT_CONFIG_KEY_0=safe.directory', '-e', 'GIT_CONFIG_VALUE_0=*', $GitleaksImage)
        $runs = @()
        if ($Mode -eq 'Staged') { $runs += , @('git', '--pre-commit', '--staged', '--redact', '--no-banner', '/repo') }
        if ($Mode -in 'Tree', 'All') { $runs += , @('dir', '--redact', '--no-banner', '/repo') }
        if ($Mode -in 'History', 'All' -and $hasCommits) { $runs += , @('git', '--redact', '--no-banner', '/repo') }
        foreach ($a in $runs) {
            & $docker.Source @common @a
            if ($LASTEXITCODE) { $failed = $true; Write-Host "FAIL  gitleaks ($($a[0]))" -ForegroundColor Red }
            else { Write-Host "PASS  gitleaks ($($a[0]))" -ForegroundColor Green }
        }
    }
}

if ($failed) { exit 1 }
exit 0
