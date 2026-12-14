#Requires -Version 7.0
<#
.SYNOPSIS
  Captures the eight website screenshots from three SyncWatch windows on this PC, with no mouse
  or keyboard input.

.DESCRIPTION
  First used for 0.1.0 on 2026-12-14; every step below ran in that capture.
  1. Sets up three portable TEST builds with the app's scripts/dev/release-pair.ps1 (own data
     folder each, never %LOCALAPPDATA%\SyncWatch). -Build builds the test build first.
  2. Starts them as Karim (host), Mona (joins through the app's invite-file automation) and
     Salma (joins by invite, driven below), 1600x1000 client area, direct links, no Metered fetch.
     Each window gets a WebView2 DevTools port (WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS, with the
     app's own browser arguments kept), so this script drives the real UI and the app's own
     commands from scripts/cdp.mjs: no OS input and no native file dialog.
  3. Shots, in this order:
       07  Karim's card "Salma wants to join" with the four words (before Admit);
       01  the room playing (chat, video, members, Host controls), Mona a co-host, subtitles off;
       02  Mona's window, paused: chat chips and their markers on the seek bar;
       03  Karim: Salma's member menu;
       05  Karim: the Change source dialog;
       06  Karim: an external subtitle added and selected, the list scrolled to it;
       04  Karim: WM_CLOSE (posted, not typed) brings up "Hand over to Mona and quit";
       08  Salma: Settings, Connection after a real Test (this one uses a short Metered test; the
           app shows the key as dots and no app name).
  4. Stops every instance and deletes its folder, even after an error.

  Capture is by window handle (PrintWindow), never the screen. PrintWindow returns the main
  window opaque with its see-through video area as pure black, so the video window is drawn
  first and the main window over it with pure black keyed out: dialogs and controls stay on top.
  scripts/build-images.ps1 then trims the invisible window border (1600x1037 per figure).

  Use a neutrally named COPY of the video (for example episode-01.mkv), so no title shows in the
  window, the room's media name or the chat's "Now playing". Choose -FrameMs / -PauseMs in a
  stretch without subtitle cues, credits, title cards or logos. Check every raw image by eye.

.EXAMPLE
  pwsh -NoProfile -File scripts/capture.ps1 -Video <neutral copy of the video> -Subtitle <its .srt> -Build
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Video,
    [Parameter(Mandatory)][string]$Subtitle,
    [string]$AppRepo = 'D:\dev\syncwatch',
    [string]$OutDir = (Join-Path $PSScriptRoot '..\screenshots\raw'),
    # Room positions (ms): where the three chat lines are sent, and the frame for the room shot.
    [int[]]$ChatAtMs = @(745000, 872000, 1004000),
    [int]$FrameMs = 1047000,
    [switch]$Build
)
$ErrorActionPreference = 'Stop'
foreach ($f in $Video, $Subtitle) { if (-not (Test-Path $f)) { throw "Missing $f" } }
$pair = Join-Path $AppRepo 'scripts\dev\release-pair.ps1'
if (-not (Test-Path $pair)) { throw "No app repo at $AppRepo" }
New-Item -ItemType Directory -Force $OutDir | Out-Null
$OutDir = (Resolve-Path $OutDir).Path
$cdp = Join-Path $PSScriptRoot 'cdp.mjs'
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

$people = [ordered]@{
    a = @{ Name = 'Karim'; Role = 'host'; X = 0; Y = 0; Port = 9301 }
    b = @{ Name = 'Mona'; Role = 'join'; X = 60; Y = 30; Port = 9302 }
    c = @{ Name = 'Salma'; Role = ''; X = 120; Y = 60; Port = 9303 }
}
$appBrowserArgs = '--disable-features=msWebOOUI,msPdfOOUI,msSmartScreenProtection --disable-background-timer-throttling --disable-renderer-backgrounding --disable-backgrounding-occluded-windows'

# Runs JavaScript in one window's page; $I is the app's command call.
function Js([string]$who, [string]$body) {
    $expr = "(async()=>{const I=(c,a)=>window.__TAURI_INTERNALS__.invoke(c,a);const act=(a)=>I('room_action',{action:a});const w=(ms)=>new Promise(r=>setTimeout(r,ms));$body})()"
    $out = & node $cdp $people[$who].Port $expr
    if ($LASTEXITCODE -or "$out" -like 'EXC*') { throw "page script failed in ${who}: $out" }
    return $out
}
function Probe($who) { Get-Content (Join-Path $base "$who\SyncWatch\data\dev\layout-probe.json") -Raw | ConvertFrom-Json }
function Get-Bitmap([IntPtr]$h) {
    $r = New-Object SwSiteCapture+RECT
    [void][SwSiteCapture]::GetWindowRect($h, [ref]$r)
    $b = New-Object System.Drawing.Bitmap ([math]::Max(1, $r.R - $r.L)), ([math]::Max(1, $r.B - $r.T)), ([System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($b); $hdc = $g.GetHdc()
    [void][SwSiteCapture]::PrintWindow($h, $hdc, 2)   # PW_RENDERFULLCONTENT
    $g.ReleaseHdc($hdc); $g.Dispose()
    @{ B = $b; R = $r }
}
function Save-Shot([string]$who, [string]$name) {
    $p = Probe $who
    $m = Get-Bitmap ([IntPtr][long]$p.mainHwnd)
    $o = New-Object System.Drawing.Bitmap $m.B.Width, $m.B.Height
    $g = [System.Drawing.Graphics]::FromImage($o); $g.Clear([System.Drawing.Color]::Black)
    if ($p.videoHwnd) { $v = Get-Bitmap ([IntPtr][long]$p.videoHwnd); $g.DrawImage($v.B, $v.R.L - $m.R.L, $v.R.T - $m.R.T) }
    $ia = New-Object System.Drawing.Imaging.ImageAttributes
    $ia.SetColorKey([System.Drawing.Color]::FromArgb(0, 0, 0), [System.Drawing.Color]::FromArgb(0, 0, 0))
    $g.DrawImage($m.B, (New-Object System.Drawing.Rectangle 0, 0, $m.B.Width, $m.B.Height), 0, 0, $m.B.Width, $m.B.Height, [System.Drawing.GraphicsUnit]::Pixel, $ia)
    $g.Dispose()
    $o.Save((Join-Path $OutDir "$name.png"), [System.Drawing.Imaging.ImageFormat]::Png)
    Write-Host "  saved $name.png ($($o.Width)x$($o.Height), window $who)" -ForegroundColor Green
}
function JsString([string]$s) { ConvertTo-Json $s -Compress }

$started = @()
try {
    if (Get-Process syncwatch -ErrorAction SilentlyContinue) { throw 'SyncWatch is already running. Close it first (one set of instances at a time).' }
    $pairArgs = @('-NoProfile', '-File', $pair) + $(if ($Build) { @('-Build', '-TestBuild') } else { @() }) + @('-Setup', '-Count', '3')
    & pwsh @pairArgs
    if ($LASTEXITCODE) { throw 'release-pair.ps1 failed' }

    foreach ($w in $people.Keys) {
        $cfg = Join-Path $base "$w\SyncWatch\data\config"
        New-Item -ItemType Directory -Force $cfg | Out-Null
        @{ x = $people[$w].X; y = $people[$w].Y; w = 1600; h = 1000; maximized = $false } | ConvertTo-Json | Set-Content -Encoding utf8 (Join-Path $cfg 'window.json')
    }
    $env:SYNCWATCH_DEV_BYPASS_CONNECTION = '1'
    $env:SYNCWATCH_DEV_ICE = 'none'
    $env:SYNCWATCH_HANDSHAKE = 'manual'
    $env:SYNCWATCH_DEV_ROOM_FILE = Join-Path $work 'room.txt'
    $env:SYNCWATCH_DEV_LAYOUT_PROBE = '1'
    $env:SYNCWATCH_LOG = 'info'
    foreach ($w in $people.Keys) {
        $env:SYNCWATCH_DEV_IDENTITY = $w
        $env:SYNCWATCH_DEV_NAME = $people[$w].Name
        # An empty AUTOROOM would still join: remove it for Salma, who joins by invite below.
        if ($people[$w].Role) { $env:SYNCWATCH_DEV_AUTOROOM = $people[$w].Role } else { Remove-Item Env:SYNCWATCH_DEV_AUTOROOM -ErrorAction SilentlyContinue }
        $env:WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS = "$appBrowserArgs --remote-debugging-port=$($people[$w].Port)"
        $started += Start-Process (Join-Path $base "$w\SyncWatch\syncwatch.exe") -PassThru
        Write-Host "Started $($people[$w].Name)"
        Start-Sleep -Seconds 5
    }
    Remove-Item Env:WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS
    for ($i = 0; $i -lt 40 -and (Js 'a' "return (await I('room_state')).members.length") -ne '2'; $i++) { Start-Sleep -Seconds 1 }

    # 07: Salma joins by invite; Karim shows her four words. The texts stay inside the pages.
    Js 'a' "const before=(await I('room_state')).invites.map(i=>i.id);await I('room_invite_create',{forMember:null});for(let k=0;k<60;k++){await w(300);const n=(await I('room_state')).invites.find(i=>!before.includes(i.id)&&i.text);if(n){window.__swInvite=n.text;return 'ok'}}throw 'no invite'" | Out-Null
    $invite = Js 'a' 'return window.__swInvite'
    Js 'c' "await I('room_join_invite',{name:'Salma',invite:$invite,password:null});for(let k=0;k<80;k++){await w(300);const s=await I('room_state');if(s.reply&&s.reply.text){window.__swReply=s.reply.text;return 'ok'}}throw 'no reply'" | Out-Null
    $reply = Js 'c' 'return window.__swReply'
    Js 'a' "await I('room_invite_reply',{text:$reply});await w(1500);return 'ok'" | Out-Null
    Remove-Variable invite, reply
    Save-Shot 'a' '07-invite-words'

    # Admit, load the video everywhere, Mona co-host, subtitles off, chat at three positions.
    $v = JsString $Video
    Js 'a' "const r=(await I('room_state')).invites.find(i=>i.status==='replied');await I('room_invite_decide',{id:r.id,decision:'admit'});await w(3000);await I('room_set_local_media',{path:$v});await w(2500);return 'ok'" | Out-Null
    foreach ($who in 'b', 'c') { Js $who "await I('room_choose_file',{path:$v});return 'ok'" | Out-Null }
    Start-Sleep -Seconds 3
    Js 'a' "await act({type:'setCoHost',member:1,on:true});await I('room_select_track',{kind:'sub',trackId:null});await act({type:'seek',ms:$($ChatAtMs[0])});await w(1500);await act({type:'play'});await w(2500);return 'ok'" | Out-Null
    Js 'b' "await act({type:'chat',clientId:101,text:'this shot, wow'});return 'ok'" | Out-Null
    Js 'a' "await act({type:'seek',ms:$($ChatAtMs[1])});await w(2500);return 'ok'" | Out-Null
    Js 'c' "await act({type:'chat',clientId:201,text:'go back, I missed what she said'});return 'ok'" | Out-Null
    Js 'a' "await act({type:'seek',ms:$($ChatAtMs[2])});await w(2500);await act({type:'chat',clientId:301,text:'ok, from here'});return 'ok'" | Out-Null
    Start-Sleep -Seconds 3
    Js 'b' "await act({type:'chat',clientId:102,text:'love the colours in this one'});return 'ok'" | Out-Null

    # 01: playing.
    Js 'a' "await act({type:'seek',ms:$FrameMs});return 'ok'" | Out-Null
    Start-Sleep -Milliseconds 3500
    Save-Shot 'a' '01-room'

    # 02: paused, so the seek bar and its chat markers show.
    Js 'a' "await act({type:'pause'});return 'ok'" | Out-Null
    Start-Sleep -Seconds 2
    Save-Shot 'b' '02-chat'

    # 03: Salma's member menu.
    Js 'a' "document.querySelector('button[aria-label=""Actions for Salma""]').click();return 'ok'" | Out-Null
    Start-Sleep -Seconds 1
    Save-Shot 'a' '03-member-menu'

    # 05: Change source.
    Js 'a' "document.querySelector('button[aria-label=""Actions for Salma""]').click();[...document.querySelectorAll('button')].find(b=>b.textContent.trim().startsWith('Change source')).click();return 'ok'" | Out-Null
    Start-Sleep -Seconds 1
    Save-Shot 'a' '05-change-source'

    # 06: the external subtitle, added and selected, the list scrolled to it.
    $s = JsString $Subtitle
    Js 'a' "[...document.querySelectorAll('button')].find(b=>b.textContent.trim()==='Cancel').click();await I('room_add_external',{kind:'sub',path:$s,noLimit:false,policy:'all'});await w(2500);[...document.querySelectorAll('button')].find(b=>/^Subtitles/.test(b.textContent.trim())).click();await w(600);const t=[...document.querySelectorAll('button,li')].filter(x=>/host-.*\.srt/.test(x.textContent)&&x.children.length<6);t[t.length-1].click();await w(800);[...document.querySelectorAll('button')].find(b=>b.textContent.trim().startsWith('Subtitles')).scrollIntoView({block:'start'});const l=[...document.querySelectorAll('*')].filter(e=>e.scrollHeight>e.clientHeight+20&&getComputedStyle(e).overflowY!=='visible'&&e.textContent.includes('Add subtitle file'));const box=l[l.length-1];box.scrollTop=box.scrollHeight;return 'ok'" | Out-Null
    Start-Sleep -Milliseconds 700
    Save-Shot 'a' '06-tracks'

    # 04: the close dialog, through WM_CLOSE (no input). Then Cancel.
    [void][SwSiteCapture]::PostMessage([IntPtr][long](Probe 'a').mainHwnd, 0x0010, [IntPtr]::Zero, [IntPtr]::Zero)
    Start-Sleep -Seconds 2
    Save-Shot 'a' '04-handover'
    Js 'a' "[...document.querySelectorAll('button')].find(b=>b.textContent.trim()==='Cancel').click();return 'ok'" | Out-Null

    # 08: Salma leaves; Settings, Connection, a real Test (shows OK per relay, the key as dots).
    Js 'c' "await I('room_leave');await w(2500);[...document.querySelectorAll('button')].find(b=>b.textContent.trim()==='Settings').click();await w(800);const c=[...document.querySelectorAll('button,[role=tab]')].find(b=>b.textContent.trim()==='Connection');if(c)c.click();await w(800);[...document.querySelectorAll('button')].find(b=>b.textContent.trim()==='Test').click();for(let k=0;k<60;k++){await w(500);if(k>3&&!/Testing/i.test(document.body.innerText))break}return /relay works/.test(document.body.innerText)?'passed':'NOT PASSED'" | Write-Host
    Save-Shot 'c' '08-connection'

    Write-Host "Done. Raw captures: $OutDir" -ForegroundColor Green
    Write-Host 'Check each image by eye, then: pwsh -NoProfile -File scripts/build-images.ps1'
} finally {
    foreach ($p in $started) { if (-not $p.HasExited) { & taskkill /PID $p.Id /T /F *> $null } }
    & pwsh -NoProfile -File $pair -Stop -Count 3 *> $null
    foreach ($n in 'BYPASS_CONNECTION', 'ICE', 'ROOM_FILE', 'LAYOUT_PROBE', 'IDENTITY', 'NAME', 'AUTOROOM') { Remove-Item "Env:SYNCWATCH_DEV_$n" -ErrorAction SilentlyContinue }
    Remove-Item Env:SYNCWATCH_HANDSHAKE, Env:SYNCWATCH_LOG, Env:WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS -ErrorAction SilentlyContinue
    Remove-Item -Recurse -Force $work -ErrorAction SilentlyContinue
    Write-Host 'All instances stopped and their folders removed.'
}
