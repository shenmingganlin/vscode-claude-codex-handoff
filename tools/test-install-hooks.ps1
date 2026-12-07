$ErrorActionPreference='Stop'
$root = Split-Path $PSScriptRoot -Parent
$inst = Join-Path $root 'scripts/install-hooks.ps1'
$fail = 0
function Assert($cond,$msg){ if(-not $cond){ Write-Host "FAIL $msg"; $script:fail=1 } }

# 1) 正常 + 空间路径 + 保留既有钩子 + 幂等 + 备份
$p = Join-Path $env:TEMP ("fixture proj " + [guid]::NewGuid().ToString('N').Substring(0,6))
New-Item -ItemType Directory -Force (Join-Path $p '.claude') | Out-Null
New-Item -ItemType Directory -Force (Join-Path $p '.agent-handoff') | Out-Null
Copy-Item (Join-Path $root 'scripts/notify.ps1') (Join-Path $p '.agent-handoff/notify.ps1')
$orig = '{"permissions":{"allow":["Bash(ls:*)"]},"hooks":{"PostToolUse":[{"matcher":"Edit|Write","hooks":[{"type":"command","command":"echo lint"}]}]}}'
Set-Content (Join-Path $p '.claude/settings.json') $orig -NoNewline -Encoding utf8
& powershell -NoProfile -ExecutionPolicy Bypass -File $inst -ProjectRoot $p | Out-Null
$j = Get-Content (Join-Path $p '.claude/settings.json') -Raw | ConvertFrom-Json
Assert ($j.hooks.PostToolUse[0].hooks[0].command -eq 'echo lint') 'PostToolUse preserved'
$stops = @($j.hooks.Stop)
Assert ($stops.Count -eq 1) 'one Stop entry'
Assert ($stops[0].hooks[0].command -match 'notify\.ps1' -and $stops[0].hooks[0].command -match '-Agent Claude') 'Stop content'
Assert ($stops[0].hooks[0].command -match '"') 'path quoted'
Assert (@(Get-ChildItem (Join-Path $p '.claude') -Filter 'settings.json.bak.*').Count -eq 1) 'backup created'
& powershell -NoProfile -ExecutionPolicy Bypass -File $inst -ProjectRoot $p | Out-Null
$j2 = Get-Content (Join-Path $p '.claude/settings.json') -Raw | ConvertFrom-Json
Assert (@($j2.hooks.Stop).Count -eq 1) 'idempotent'

# 2) 坏 JSON 中止且不改文件
$q = Join-Path $env:TEMP ("badjson " + [guid]::NewGuid().ToString('N').Substring(0,6))
New-Item -ItemType Directory -Force (Join-Path $q '.claude') | Out-Null
Set-Content (Join-Path $q '.claude/settings.json') '{bad json' -NoNewline
$before = Get-Content (Join-Path $q '.claude/settings.json') -Raw
# 期望该调用在 stderr 报错并非零退出；测试期间放宽容错，只取退出码与文件内容。
$old = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
& powershell -NoProfile -ExecutionPolicy Bypass -File $inst -ProjectRoot $q 2>$null | Out-Null
$code = $LASTEXITCODE
$ErrorActionPreference = $old
Assert ($code -ne 0) 'bad json exits nonzero'
Assert ((Get-Content (Join-Path $q '.claude/settings.json') -Raw) -eq $before) 'bad json unchanged'

Remove-Item -Recurse -Force $p,$q
if ($fail -eq 0) { Write-Host 'PASS test-install-hooks' } else { exit 1 }
