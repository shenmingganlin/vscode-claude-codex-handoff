$ErrorActionPreference='Stop'
$root = Split-Path $PSScriptRoot -Parent
$fail = 0
if ((Get-Content (Join-Path $root 'VERSION') -Raw).Trim() -ne '1.0.0') { Write-Host 'FAIL VERSION'; $fail=1 }
if (-not (Test-Path (Join-Path $root '.gitignore'))) { Write-Host 'FAIL .gitignore'; $fail=1 }
if ($fail -eq 0) { Write-Host 'PASS test-repo' } else { exit 1 }
