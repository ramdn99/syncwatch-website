#Requires -Version 7.0
<#
.SYNOPSIS
  Turns the raw window captures in screenshots/raw into the optimised images the site uses.

.DESCRIPTION
  For each of the eight figures it reads screenshots/raw/<name>.png (window
  captures from scripts/capture.ps1) and writes, into assets/shots:
    <name>-1600.avif / .webp / .png   (full size)
    <name>-800.avif  / .webp / .png   (half size, for narrow screens)
  All metadata is stripped (no capture time, no software tag, no colour-profile text).

  A figure with no raw capture gets a plain placeholder only when -Placeholders is given,
  so the page never points at a missing file. Real captures always win.

  Needs ImageMagick 7 (magick) with AVIF and WebP support.

.EXAMPLE
  pwsh -NoProfile -File scripts/build-images.ps1
.EXAMPLE
  pwsh -NoProfile -File scripts/build-images.ps1 -Placeholders
#>
[CmdletBinding()]
param(
    [string]$RawDir = (Join-Path $PSScriptRoot '..\screenshots\raw'),
    [string]$OutDir = (Join-Path $PSScriptRoot '..\assets\shots'),
    [switch]$Placeholders
)
$ErrorActionPreference = 'Stop'

# The figures, in page order. The names are the contract between capture.ps1, this script and
# the HTML: change all three together.
$Figures = [ordered]@{
    '01-room'          = 'The room while the video plays'
    '02-chat'          = 'Chat with clickable timestamps'
    '03-member-menu'   = 'The member menu: Make host, permissions, kick and ban'
    '04-handover'      = 'Closing SyncWatch while hosting'
    '05-change-source' = 'Change source: local file or torrent'
    '06-tracks'        = 'Shared audio and subtitle tracks, with an added subtitle file'
    '07-invite-words'  = 'The invite and the four words to compare'
    '08-connection'    = 'Connection setup with the test passing'
}

# Zoomed details for the feature list: one exact part of a figure at 1:1, cut from the same
# trimmed capture (so the coordinates match the 1600 px figure). Written as z-<name>.*.
# The callout point and its label are drawn by the page (css/site.css, .zoom--<name>), not here.
$Crops = [ordered]@{
    'sync'     = @{ From = '01-room';          X = 1200; Y = 80;  W = 376; H = 254 }   # Members, Direct · 3 ms
    'chat'     = @{ From = '02-chat';          X = 0;    Y = 165; W = 400; H = 207 }   # chat lines and their time chips
    'host'     = @{ From = '03-member-menu';   X = 1200; Y = 205; W = 376; H = 361 }   # Mona's badge, Salma's menu
    'handover' = @{ From = '04-handover';      X = 546;  Y = 506; W = 508; H = 166 }   # the close dialog's buttons
    'tracks'   = @{ From = '06-tracks';        X = 1205; Y = 296; W = 380; H = 326 }   # subtitles, the host's file selected
    'source'   = @{ From = '05-change-source'; X = 520;  Y = 372; W = 556; H = 332 }   # Change source: Local file / Torrent
}

if (-not (Get-Command magick -ErrorAction SilentlyContinue)) { throw 'ImageMagick 7 (magick) is not on PATH.' }
New-Item -ItemType Directory -Force $OutDir | Out-Null
$font = 'C:/Windows/Fonts/segoeui.ttf'   # placeholders only; the real figures carry no added text

$n = 0
foreach ($name in $Figures.Keys) {
    $n++
    $raw = Join-Path $RawDir "$name.png"
    $src = $null
    if (Test-Path $raw) {
        $src = $raw
    } elseif ($Placeholders) {
        $src = Join-Path ([IO.Path]::GetTempPath()) "sw-site-placeholder-$name.png"
        $title = "Fig. $n  $($Figures[$name])"
        $args0 = @('-size', '1600x1037', 'xc:#141417',
            '-fill', 'none', '-stroke', '#2A2A31', '-strokewidth', '2', '-draw', 'rectangle 1,1 1598,1035',
            '-stroke', '#E8A33D', '-strokewidth', '6', '-draw', 'circle 800,430 800,382',
            '-strokewidth', '4', '-draw', 'circle 800,430 800,397',
            '-fill', '#E8A33D', '-stroke', 'none', '-draw', 'circle 800,430 800,409',
            '-fill', '#9A9AA5', '-gravity', 'north', '-pointsize', '30')
        if (Test-Path $font) { $args0 += @('-font', $font) }
        $args0 += @('-annotate', '+0+540', $title,
            '-fill', '#6E6E7A', '-pointsize', '24', '-annotate', '+0+600', 'Screenshot pending: scripts/capture.ps1',
            $src)
        & magick @args0
        if ($LASTEXITCODE) { throw "placeholder $name failed" }
    } else {
        Write-Host "skip  $name (no raw capture; use -Placeholders for a stand-in)"
        continue
    }

    foreach ($w in 1600, 800) {
        $base = Join-Path $OutDir "$name-$w"
        # Window captures include the invisible, pure-black resize border: trim it and keep the
        # window's own proportions (1600x1037: a 1600x1000 client area plus the title bar).
        $resize = @($src, '-strip', '-bordercolor', 'black', '-border', '1', '-trim', '+repage', '-resize', "${w}x", '-colorspace', 'sRGB')
        & magick @resize -define png:compression-level=9 -define png:exclude-chunks=all "$base.png"
        & magick @resize -quality 82 -define webp:method=6 "$base.webp"
        & magick @resize -quality 55 -define heic:speed=2 "$base.avif"
        if ($LASTEXITCODE) { throw "encoding $name failed" }
    }
    $kb = [math]::Round((Get-Item (Join-Path $OutDir "$name-1600.avif")).Length / 1KB)
    Write-Host ("done  {0,-18} {1} ({2} KB avif at 1600)" -f $name, $(if ($src -eq $raw) { 'from capture' } else { 'placeholder' }), $kb)
    if ($src -ne $raw) { Remove-Item $src -Force }
}

foreach ($name in $Crops.Keys) {
    $c = $Crops[$name]
    $raw = Join-Path $RawDir "$($c.From).png"
    if (-not (Test-Path $raw)) { Write-Host "skip  z-$name (no raw capture $($c.From))"; continue }
    $base = Join-Path $OutDir "z-$name"
    $cut = @($raw, '-strip', '-bordercolor', 'black', '-border', '1', '-trim', '+repage',
        '-crop', "$($c.W)x$($c.H)+$($c.X)+$($c.Y)", '+repage', '-colorspace', 'sRGB')
    & magick @cut -define png:compression-level=9 -define png:exclude-chunks=all "$base.png"
    & magick @cut -quality 90 -define webp:method=6 "$base.webp"
    & magick @cut -quality 70 -define heic:speed=2 "$base.avif"
    if ($LASTEXITCODE) { throw "encoding z-$name failed" }
    $size = (& magick identify -format '%wx%h' "$base.png")
    Write-Host ("done  z-{0,-16} {1} from {2}" -f $name, $size, $c.From)
}
