<#
.SYNOPSIS
  Installs the AI Monitor tray app for the current user. No administrator rights needed.
.DESCRIPTION
  Copies the packaged app to %LOCALAPPDATA%\cp-AImonitor\tray, registers a per-user logon task
  ("CP AI Monitor Tray") and starts it. The background service and its "CP AI Monitor" logon task are
  not touched. Use -Build to package the app from source first (needs Node.js 20 or newer).
#>
[CmdletBinding()]
param(
  [string]$Source,
  [switch]$Build,
  [switch]$NoStart
)
$ErrorActionPreference = 'Stop'

# $PSScriptRoot can be empty inside param() when started with "powershell -File" on Windows PowerShell 5.1.
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
if (-not $Source) { $Source = Join-Path $here 'release\AI Monitor-win32-x64' }

$exeName = 'AI Monitor.exe'
$target = Join-Path $env:LOCALAPPDATA 'cp-AImonitor\tray'
$runKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
$runName = 'CP AI Monitor Tray'

if ($Build) {
  Push-Location $here
  try {
    npm ci --ignore-scripts
    if ($LASTEXITCODE -ne 0) { throw 'npm ci failed.' }
    npm run package
    if ($LASTEXITCODE -ne 0) { throw 'Packaging failed.' }
  } finally { Pop-Location }
}

if (-not (Test-Path (Join-Path $Source $exeName))) {
  throw "Packaged app not found in '$Source'. Copy the 'AI Monitor-win32-x64' folder next to this script (in 'release'), or run with -Build."
}

# Stop only a copy that runs from the install folder.
Get-Process -Name 'AI Monitor' -ErrorAction SilentlyContinue |
  Where-Object { $_.Path -and $_.Path.StartsWith($target, [System.StringComparison]::OrdinalIgnoreCase) } |
  Stop-Process -Force
Start-Sleep -Milliseconds 800

New-Item -ItemType Directory -Force $target | Out-Null
robocopy $Source $target /MIR /NFL /NDL /NJH /NJS /NP | Out-Null
if ($LASTEXITCODE -ge 8) { throw "Copy failed (robocopy exit code $LASTEXITCODE)." }
$global:LASTEXITCODE = 0

# When this script runs inside a packaged app (the Claude desktop app is one), Windows silently redirects
# everything written under %LOCALAPPDATA% into that app's private package folder. Logon tasks then look in
# the real folder and find nothing. Detect that with a marker file and, if it happened, move the program
# folders to the real place with a process that runs outside the package (a one-time scheduled task).
$marker = "relocate-$PID.marker"
Set-Content -Path (Join-Path $target $marker) -Value 'x'
$redirected = Get-ChildItem (Join-Path $env:LOCALAPPDATA 'Packages') -Directory -ErrorAction SilentlyContinue |
  ForEach-Object { Join-Path $_.FullName 'LocalCache\Local\cp-AImonitor' } |
  Where-Object { Test-Path (Join-Path $_ "tray\$marker") } | Select-Object -First 1
Remove-Item (Join-Path $target $marker) -Force
if ($redirected) {
  Write-Host 'Running inside a packaged app: moving the files out of its private folder.'
  # Anything of ours still running from the private folder holds the files open.
  Get-CimInstance Win32_Process -Filter "Name='node.exe'" |
    Where-Object { $_.CommandLine -match 'server\.js' -and $_.CommandLine -match 'cp-AImonitor' } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force }
  $cmd = Join-Path $here 'relocate-once.cmd'
  $done = Join-Path $here 'relocate-once.done'
  Remove-Item $done -Force -ErrorAction SilentlyContinue
  $lines = @('@echo off', 'set "DST=%LOCALAPPDATA%\cp-AImonitor"')
  foreach ($folder in 'tray', 'service', 'tray-data') {
    if (Test-Path (Join-Path $redirected $folder)) {
      $lines += "robocopy `"$redirected\$folder`" `"%DST%\$folder`" /MIR /NFL /NDL /NJH /NJS /NP >nul"
    }
  }
  $lines += "dir /b `"%DST%\tray\$exeName`" > `"$done`" 2>&1"
  Set-Content -Path $cmd -Value $lines -Encoding ASCII
  $probe = 'CP AI Monitor relocate'
  Register-ScheduledTask -TaskName $probe -Action (New-ScheduledTaskAction -Execute 'cmd.exe' -Argument "/c `"$cmd`"") -Force | Out-Null
  Start-ScheduledTask -TaskName $probe
  for ($i = 0; $i -lt 120 -and -not (Test-Path $done); $i++) { Start-Sleep -Milliseconds 500 }
  Unregister-ScheduledTask -TaskName $probe -Confirm:$false
  $ok = (Test-Path $done) -and ((Get-Content $done -Raw) -match [regex]::Escape($exeName))
  Remove-Item $cmd, $done -Force -ErrorAction SilentlyContinue
  if (-not $ok) { throw 'Could not move the files out of the packaged app folder. Run this script from a normal PowerShell window instead.' }
  # Drop the private copies so that every program sees the same, real files.
  foreach ($folder in 'tray', 'service', 'tray-data') {
    Remove-Item (Join-Path $redirected $folder) -Recurse -Force -ErrorAction SilentlyContinue
  }
}

$exe = Join-Path $target $exeName
# Start at logon through a per-user scheduled task, like the background service. An HKCU ...\Run entry
# was registered by earlier versions, but Windows on CP-01 never launched it; remove it if it is there.
Remove-ItemProperty -Path $runKey -Name $runName -ErrorAction SilentlyContinue
$action = New-ScheduledTaskAction -Execute $exe
$trigger = New-ScheduledTaskTrigger -AtLogOn -User $env:USERNAME
$trigger.Delay = 'PT20S'   # let the taskbar and the background service come up first
$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit ([TimeSpan]::Zero)
Register-ScheduledTask -TaskName $runName -Action $action -Trigger $trigger -Settings $settings -Description 'AI Monitor tray icon: Claude/Codex/Grok usage limits next to the clock' -Force | Out-Null

try {
  Invoke-WebRequest -UseBasicParsing -TimeoutSec 5 'http://127.0.0.1:43821/snapshot' | Out-Null
  Write-Host 'Background service: answering on 127.0.0.1:43821.'
} catch {
  Write-Warning 'The background service is not answering on 127.0.0.1:43821. Codex and Grok will show as unavailable until it is installed (Shipyard: scripts\Install-UsageMonitor.ps1).'
}

if (-not $NoStart) {
  # Start through the task so the app runs like it will at logon (outside any packaged app).
  Start-ScheduledTask -TaskName $runName -ErrorAction SilentlyContinue
  Start-Sleep -Seconds 4
  if (-not (Get-Process -Name 'AI Monitor' -ErrorAction SilentlyContinue)) { Start-Process -FilePath $exe }
}
Write-Host "Installed to $target and set to start at logon."
Write-Host 'Next: right-click the tray icon (near the clock) and choose "Sign in to Claude".'
