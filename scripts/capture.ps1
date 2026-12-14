#Requires -Version 7.0
<#
.SYNOPSIS
  Guided capture of the eight website screenshots from three SyncWatch windows on this PC.

.DESCRIPTION
  The script does everything that needs no mouse or keyboard:
    - builds (with -Build) and sets up three portable TEST builds of the app with the app's own
      scripts/dev/release-pair.ps1 (release-optimised, own data folder each, never
      %LOCALAPPDATA%\SyncWatch);
    - starts them as Karim (host), Mona and Salma, 1600x1000, direct links (or the local coturn),
      no Metered fetch: SYNCWATCH_DEV_BYPASS_CONNECTION=1, SYNCWATCH_DEV_ICE=none|coturn;
    - lets Karim create the room and Mona join through the app's invite-file automation;
    - captures ONLY the SyncWatch windows by handle (PrintWindow), never the screen;
    - sends WM_CLOSE to Karim's window for the hand-over dialog (no input);
    - stops every instance and deletes its folder at the end, even after an error.
  For the rest (opening the film, chat lines, menus, the Metered test) it prints one step at a
  time and waits for Enter: run it only inside an agreed input window.

  The video MUST be a Blender Foundation open film (CC BY) and nothing else. Credit it on the
  site (index.html, #film-credit) after the capture.

  Raw captures go to screenshots/raw (git-ignored). Check every image by eye before
  scripts/build-images.ps1: no real names, IP addresses, invite text, Metered app name, keys
  or file paths.

  Status: written for SyncWatch 0.1.0 without a live run (the first capture run is still owed).
  Two things to confirm on that run: that PrintWindow returns the mpv video window's pixels,
  and which -Composite mode puts dialogs above the video correctly.

.PARAMETER Film
  Full path of the Blender open film (for example Sintel or Tears of Steel, 1080p MKV/MP4).
.PARAMETER Subtitle
  Optional external subtitle for the film (the official SRT), for shot 6.
.PARAMETER Composite
  alpha (default): the main window is drawn over the video where it is not transparent, so
  dialogs show above the video. video-on-top: the video is pasted over the main window, as the
  app's scripts/dev/capture-window.ps1 does (correct for shots without a dialog over the video).

.EXAMPLE
  pwsh -NoProfile -File scripts/capture.ps1 -Film <path to the Blender film> -Build
.EXAMPLE
  pwsh -NoProfile -File scripts/capture.ps1 -Film <path to the Blender film> -Only 04-handover
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Film,
    [string]$Subtitle = '',
    [string]$AppRepo = 'D:\dev\syncwatch',
    [string]$OutDir = (Join-Path $PSScriptRoot '..\screenshots\raw'),
    [ValidateSet('none', 'coturn')][string]$Ice = 'none',
    [ValidateSet('alpha', 'video-on-top')][string]$Composite = 'alpha',
    [int]$Width = 1600,
    [int]$Height = 1000,
    [switch]$Build,
    [string[]]$Only = @()
)
$ErrorActionPreference = 'Stop'

if (-not (Test-Path $Film)) { throw "No film at $Film. Use a Blender Foundation open film (CC BY), nothing else." }
if ($Subtitle -and -not (Test-Path $Subtitle)) { throw "No subtitle at $Subtitle" }
$pair = Join-Path $AppRepo 'scripts\dev\release-pair.ps1'
if (-not (Test-Path $pair)) { throw "No app repo at $AppRepo" }
New-Item -ItemType Directory -Force $OutDir | Out-Null
$OutDir = (Resolve-Path $OutDir).Path
$base = Join-Path ([IO.Path]::GetTempPath()) 'sw-release-pair'
$work = Join-Path ([IO.Path]::GetTempPath()) "sw-site-capture-$PID"
New-Item -ItemType Directory -Force $work | Out-Null

Add-Type -AssemblyName System.Drawing
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public static class SwSiteCapture {
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; }
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr h, IntPtr hdc, uint flags);
    [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint msg, IntPtr w, IntPtr l);
    [DllImport("user32.dll")] static extern IntPtr SetProcessDpiAwarenessContext(IntPtr v);
    public static void PerMonitorAware() { SetProcessDpiAwarenessContext(new IntPtr(-4)); }
}
"@
[SwSiteCapture]::PerMonitorAware()

# Who is who: the dev identities a/b/c of release-pair.ps1.
$people = [ordered]@{
    a = @{ Name = 'Karim'; Role = 'host'; X = 40; Y = 40 }
    b = @{ Name = 'Mona'; Role = 'join'; X = 120; Y = 80 }
    c = @{ Name = 'Salma'; Role = ''; X = 200; Y = 120 }   # joins by hand: shot 7 needs the four words
}
function Data-Dir($w) { Join-Path $base "$w\SyncWatch\data" }

function Get-Bitmap([IntPtr]$h) {
    $r = New-Object SwSiteCapture+RECT
    [void][SwSiteCapture]::GetWindowRect($h, [ref]$r)
    $bmp = New-Object System.Drawing.Bitmap ([math]::Max(1, $r.R - $r.L)), ([math]::Max(1, $r.B - $r.T)), ([System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $hdc = $g.GetHdc()
    [void][SwSiteCapture]::PrintWindow($h, $hdc, 2)   # PW_RENDERFULLCONTENT
    $g.ReleaseHdc($hdc); $g.Dispose()
    return @{ Bitmap = $bmp; Rect = $r }
}

# Captures one person's window (main WebView2 window plus the mpv video window under it).
function Save-Shot([string]$who, [string]$name) {
    if ($Only.Count -and $name -notin $Only) { return }
    $probe = Join-Path (Data-Dir $who) 'dev\layout-probe.json'
    if (-not (Test-Path $probe)) { throw "No layout probe for $who ($probe)" }
    $p = Get-Content $probe -Raw | ConvertFrom-Json
    $m = Get-Bitmap ([IntPtr][long]$p.mainHwnd)
    $out = New-Object System.Drawing.Bitmap $m.Bitmap.Width, $m.Bitmap.Height
    $g = [System.Drawing.Graphics]::FromImage($out)
    $g.Clear([System.Drawing.Color]::Black)
    $v = $null
    if ($p.videoHwnd) { $v = Get-Bitmap ([IntPtr][long]$p.videoHwnd) }
    if ($Composite -eq 'alpha') {
        if ($v) { $g.DrawImage($v.Bitmap, $v.Rect.L - $m.Rect.L, $v.Rect.T - $m.Rect.T) }
        $g.DrawImage($m.Bitmap, 0, 0)
    } else {
        $g.DrawImage($m.Bitmap, 0, 0)
        if ($v) { $g.DrawImage($v.Bitmap, $v.Rect.L - $m.Rect.L, $v.Rect.T - $m.Rect.T) }
    }
    $g.Dispose()
    $file = Join-Path $OutDir "$name.png"
    $out.Save($file, [System.Drawing.Imaging.ImageFormat]::Png)
    Write-Host "  saved $name.png ($($out.Width)x$($out.Height), window $who)" -ForegroundColor Green
}

function Step([string]$text) {
    Write-Host ''
    Write-Host $text -ForegroundColor Cyan
    [void](Read-Host 'Press Enter when the windows look right')
}

$started = @()
try {
    if (Get-Process syncwatch -ErrorAction SilentlyContinue) { throw 'SyncWatch is already running. Close it first (one set of instances at a time).' }

    # 1. Three portable test builds (the app's own script; nothing in %LOCALAPPDATA%\SyncWatch).
    $pairArgs = @('-NoProfile', '-File', $pair, '-Setup', '-Count', '3')
    if ($Build) { $pairArgs = @('-NoProfile', '-File', $pair, '-Build', '-TestBuild', '-Setup', '-Count', '3') }
    & pwsh @pairArgs
    if ($LASTEXITCODE) { throw 'release-pair.ps1 failed' }

    # 2. Window size and place, before the first start (the app restores config\window.json).
    foreach ($w in $people.Keys) {
        $cfg = Join-Path (Data-Dir $w) 'config'
        New-Item -ItemType Directory -Force $cfg | Out-Null
        @{ x = $people[$w].X; y = $people[$w].Y; w = $Width; h = $Height; maximized = $false } |
            ConvertTo-Json | Set-Content -Encoding utf8 (Join-Path $cfg 'window.json')
    }

    # 3. Start them: no Metered fetch, invites through files, the layout probe for the HWNDs.
    $env:SYNCWATCH_DEV_BYPASS_CONNECTION = '1'
    $env:SYNCWATCH_DEV_ICE = $Ice
    $env:SYNCWATCH_HANDSHAKE = 'manual'
    $env:SYNCWATCH_DEV_ROOM_FILE = Join-Path $work 'room.txt'
    $env:SYNCWATCH_DEV_LAYOUT_PROBE = '1'
    $env:SYNCWATCH_LOG = 'info'
    if ($Ice -eq 'coturn') {
        docker compose -f (Join-Path $AppRepo 'deploy\compose.dev.yml') up -d coturn | Out-Null
        if ($LASTEXITCODE) { throw 'Could not start coturn (is Docker Desktop running?)' }
    }
    foreach ($w in $people.Keys) {
        $env:SYNCWATCH_DEV_IDENTITY = $w
        $env:SYNCWATCH_DEV_NAME = $people[$w].Name
        $env:SYNCWATCH_DEV_AUTOROOM = $people[$w].Role
        $started += Start-Process (Join-Path $base "$w\SyncWatch\syncwatch.exe") -PassThru
        Write-Host "Started $($people[$w].Name) (window $w)"
        Start-Sleep -Seconds 4
    }

    # 4. The guided steps. Every capture is one window, by handle.
    Step @"
Shot 7, the four words. Salma joins by hand:
  Karim: Members > Invite a member > Copy.   Salma: Join room, name 'Salma', paste, Create my reply > Copy.
  Karim: Paste a reply > Add reply.  Karim now shows 'Salma wants to join' with four words.
  Do NOT click Admit yet. Make sure no invite or reply text is visible in Karim's window.
"@
    Save-Shot 'a' '07-invite-words'

    Step @"
Admit Salma. Then open the film:
  Karim: Choose a source... > Local file > the film.   Mona and Salma: Choose my file > the film.
  Karim: Mona's menu (the dots) > Make host > confirm.
  $(if ($Subtitle) { "Karim: Subtitles + > add $([IO.Path]::GetFileName($Subtitle)), then select it." } else { 'Karim: pick an audio and a subtitle track.' })
  Karim: play, then pause on a good frame. Expand Subtitles in Host controls so the list shows the added file.
"@
    Save-Shot 'a' '06-tracks'

    Step @"
Shot 1, the room. Chat a few lines with timestamps while it plays, for example:
  Mona: 'this shot, wow'    Salma: 'go back, I missed what she said'    Karim: 'ok, from the gate'
Play, and leave Karim's window showing chat, video, members (Main host and Host badges) and Host controls.
"@
    Save-Shot 'a' '01-room'

    Step @"
Shot 2, chat timestamps. In Mona's window, point at a timestamp chip so its seek-bar marker shows.
"@
    Save-Shot 'b' '02-chat'

    Step @"
Shot 3, the member menu. In Karim's window, open Salma's menu (the dots): Make host, Permissions..., Mute in chat, Kick, Ban.
"@
    Save-Shot 'a' '03-member-menu'

    Step @"
Shot 5, change source. Close the menu (Esc). In Karim's window click Change source... (Local file / Torrent magnet).
"@
    Save-Shot 'a' '05-change-source'

    Step 'Close the Change source dialog. Next the script asks Karim''s window to close (WM_CLOSE, no input).'
    $probeA = Get-Content (Join-Path (Data-Dir 'a') 'dev\layout-probe.json') -Raw | ConvertFrom-Json
    [void][SwSiteCapture]::PostMessage([IntPtr][long]$probeA.mainHwnd, 0x0010, [IntPtr]::Zero, [IntPtr]::Zero)
    Start-Sleep -Seconds 2
    Step 'Shot 4: the dialog should read "Hand over to Mona and quit". Leave it open.'
    Save-Shot 'a' '04-handover'
    Step 'Click Cancel in the dialog.'

    Step @"
Shot 8, connection setup (uses one short Metered test). In Salma's window: Leave the room, then
Settings > Connection > set it up again with your real app name and key, press Test connection.
When it says 'Connected. Your setup is saved.', REPLACE the App name field's text with 'my-app'
(the key field shows dots). Check that no hostname with your app name is visible.
"@
    Save-Shot 'c' '08-connection'

    Write-Host ''
    Write-Host "Done. Raw captures: $OutDir" -ForegroundColor Green
    Write-Host 'Check each image by eye, then: pwsh -NoProfile -File scripts/build-images.ps1'
} finally {
    foreach ($p in $started) { if (-not $p.HasExited) { & taskkill /PID $p.Id /T /F *> $null } }
    & pwsh -NoProfile -File $pair -Stop -Count 3 *> $null
    if ($Ice -eq 'coturn') { docker compose -f (Join-Path $AppRepo 'deploy\compose.dev.yml') rm -sf coturn *> $null }
    foreach ($v in 'BYPASS_CONNECTION', 'ICE', 'ROOM_FILE', 'LAYOUT_PROBE', 'IDENTITY', 'NAME', 'AUTOROOM') { Remove-Item "Env:SYNCWATCH_DEV_$v" -ErrorAction SilentlyContinue }
    Remove-Item Env:SYNCWATCH_HANDSHAKE, Env:SYNCWATCH_LOG -ErrorAction SilentlyContinue
    Remove-Item -Recurse -Force $work -ErrorAction SilentlyContinue
    Write-Host 'All instances stopped and their folders removed.'
}
