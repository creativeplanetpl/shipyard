# Remove-FolderSafe.ps1 - bezpieczne kasowanie folderu: odmawia, jesli w srodku jest junction/symlink.
# (Plik celowo bez polskich znakow: Windows PowerShell 5.1 czyta UTF-8 bez BOM jako ANSI i psuje cudzyslowy.)
# Uzycie: powershell -File Remove-FolderSafe.ps1 -Path C:\tmp\folder [-WhatIf]
param([Parameter(Mandatory)][string]$Path, [switch]$WhatIf)
$ErrorActionPreference = 'Stop'

$full = [System.IO.Path]::GetFullPath($Path).TrimEnd('\')
if (-not (Test-Path -LiteralPath $full)) { Write-Host "Brak folderu: $full"; exit 1 }

# 1) Nigdy dysk glowny, plytko (mniej niz 3 segmenty), dyski produkcyjne, foldery glowne skryptow
if ($full.Length -le 3 -or ($full -split '\\').Count -lt 3) { Write-Host "ODMOWA: za plytka sciezka: $full"; exit 1 }
if ($full -match '^(X|Y|S):\\') { Write-Host "ODMOWA: dyski produkcyjne, kasuj recznie: $full"; exit 1 }
if ($full -match '^C:\\Scripts(\\Workflow|\\Node)?$') { Write-Host "ODMOWA: folder glowny skryptow: $full"; exit 1 }

# 2) Sam folder nie moze byc junctionem
$item = Get-Item -LiteralPath $full -Force
if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) {
  Write-Host "ODMOWA: to junction/symlink. Usun samo lacze: cmd /c rmdir `"$full`""
  exit 1
}

# 3) W srodku nie moze byc zadnego junctiona/symlinka
$links = @(Get-ChildItem -LiteralPath $full -Recurse -Force -Attributes ReparsePoint -ErrorAction SilentlyContinue)
if ($links.Count -gt 0) {
  Write-Host "ODMOWA: w folderze sa junctiony/symlinki:"
  $links | ForEach-Object { Write-Host "  $($_.FullName) -> $($_.Target)" }
  Write-Host "Usun kazdy osobno: cmd /c rmdir <link> (bez /s), potem uruchom ponownie."
  exit 1
}

# 4) Kasowanie
Write-Host "Kasuje: $full"
Remove-Item -LiteralPath $full -Recurse -Force -WhatIf:$WhatIf
