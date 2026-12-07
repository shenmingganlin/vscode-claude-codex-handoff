$ErrorActionPreference='Stop'
$root = Split-Path $PSScriptRoot -Parent
$inst = Join-Path $root 'scripts/install-hooks.ps1'
$fail = 0
function Assert($cond,$msg){ if(-not $cond){ Write-Host "FAIL $msg"; $script:fail=1 } }

function NoBom($path){
  $b = [System.IO.File]::ReadAllBytes($path)
  return -not ($b.Length -ge 3 -and $b[0] -eq 0xEF -and $b[1] -eq 0xBB -and $b[2] -eq 0xBF)
}

# 1) 正常 + 空间路径 + 保留既有钩子 + 幂等 + 备份 + 无 BOM
$p = Join-Path $env:TEMP ("fixture proj " + [guid]::NewGuid().ToString('N').Substring(0,6))
New-Item -ItemType Directory -Force (Join-Path $p '.claude') | Out-Null
New-Item -ItemType Directory -Force (Join-Path $p '.agent-handoff') | Out-Null
Copy-Item (Join-Path $root 'scripts/notify.ps1') (Join-Path $p '.agent-handoff/notify.ps1')
$orig = '{"permissions":{"allow":["Bash(ls:*)"]},"hooks":{"PostToolUse":[{"matcher":"Edit|Write","hooks":[{"type":"command","command":"echo lint"}]}]}}'
Set-Content (Join-Path $p '.claude/settings.json') $orig -NoNewline -Encoding utf8
& powershell -NoProfile -ExecutionPolicy Bypass -File $inst -ProjectRoot $p | Out-Null
$j = Get-Content (Join-Path $p '.claude/settings.json') -Raw -Encoding UTF8 | ConvertFrom-Json
Assert ($j.hooks.PostToolUse[0].hooks[0].command -eq 'echo lint') 'PostToolUse preserved'
$stops = @($j.hooks.Stop)
Assert ($stops.Count -eq 1) 'one Stop entry'
Assert ($stops[0].hooks[0].command -match 'notify\.ps1' -and $stops[0].hooks[0].command -match '-Agent Claude') 'Stop content'
Assert ($stops[0].hooks[0].command -match '"') 'path quoted'
Assert ($stops[0].hooks[0].command -notmatch '/') 'hook path uses backslashes only (no forward slash)'
Assert (@(Get-ChildItem (Join-Path $p '.claude') -Filter 'settings.json.bak.*').Count -eq 1) 'backup created'
Assert (NoBom (Join-Path $p '.claude/settings.json')) 'settings.json written WITHOUT BOM'
& powershell -NoProfile -ExecutionPolicy Bypass -File $inst -ProjectRoot $p | Out-Null
$j2 = Get-Content (Join-Path $p '.claude/settings.json') -Raw -Encoding UTF8 | ConvertFrom-Json
Assert (@($j2.hooks.Stop).Count -eq 1) 'idempotent'

# 2) 缺 .claude 目录：应优雅创建，不崩溃
$m = Join-Path $env:TEMP ("nodir " + [guid]::NewGuid().ToString('N').Substring(0,6))
New-Item -ItemType Directory -Force $m | Out-Null
$eap = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
& powershell -NoProfile -ExecutionPolicy Bypass -File $inst -ProjectRoot $m | Out-Null
$code = $LASTEXITCODE
$ErrorActionPreference = $eap
Assert ($code -eq 0) 'missing .claude dir exits 0'
Assert (Test-Path (Join-Path $m '.claude/settings.json')) 'missing .claude dir creates settings.json'
if (Test-Path (Join-Path $m '.claude/settings.json')) {
  $jm = Get-Content (Join-Path $m '.claude/settings.json') -Raw -Encoding UTF8 | ConvertFrom-Json
  Assert (@($jm.hooks.Stop).Count -eq 1) 'missing dir still gets Stop'
}

# 3) 中文+空格路径
$c = Join-Path $env:TEMP ("机械臂 测试 " + [guid]::NewGuid().ToString('N').Substring(0,4))
New-Item -ItemType Directory -Force (Join-Path $c '.claude') | Out-Null
& powershell -NoProfile -ExecutionPolicy Bypass -File $inst -ProjectRoot $c | Out-Null
Assert ($LASTEXITCODE -eq 0) 'chinese+space path exits 0'
$jc = Get-Content (Join-Path $c '.claude/settings.json') -Raw -Encoding UTF8 | ConvertFrom-Json
Assert ($jc.hooks.Stop[0].hooks[0].command -match '机械臂 测试') 'chinese path preserved in command'
Assert (NoBom (Join-Path $c '.claude/settings.json')) 'chinese path json no BOM'

# 4) 坏 JSON 中止且不改文件
$q = Join-Path $env:TEMP ("badjson " + [guid]::NewGuid().ToString('N').Substring(0,6))
New-Item -ItemType Directory -Force (Join-Path $q '.claude') | Out-Null
Set-Content (Join-Path $q '.claude/settings.json') '{bad json' -NoNewline
$before = Get-Content (Join-Path $q '.claude/settings.json') -Raw
$old = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
& powershell -NoProfile -ExecutionPolicy Bypass -File $inst -ProjectRoot $q 2>$null | Out-Null
$code = $LASTEXITCODE
$ErrorActionPreference = $old
Assert ($code -ne 0) 'bad json exits nonzero'
Assert ((Get-Content (Join-Path $q '.claude/settings.json') -Raw) -eq $before) 'bad json unchanged'

Remove-Item -Recurse -Force $p,$m,$c,$q

# 5) 只有 permissions、没有 hooks：应优雅创建 hooks.Stop
$h1 = Join-Path $env:TEMP ("nohooks " + [guid]::NewGuid().ToString('N').Substring(0,6))
New-Item -ItemType Directory -Force (Join-Path $h1 '.claude') | Out-Null
Set-Content (Join-Path $h1 '.claude/settings.json') '{"permissions":{"allow":["Bash(ls:*)"]}}' -NoNewline
& powershell -NoProfile -ExecutionPolicy Bypass -File $inst -ProjectRoot $h1 | Out-Null
$jh1 = Get-Content (Join-Path $h1 '.claude/settings.json') -Raw -Encoding UTF8 | ConvertFrom-Json
Assert ($jh1.permissions.allow[0] -eq 'Bash(ls:*)') 'no-hooks: permissions preserved'
Assert (@($jh1.hooks.Stop).Count -eq 1) 'no-hooks: Stop created'

# 6) 有 hooks 但无 Stop：追加 Stop，其它钩子保留
$h2 = Join-Path $env:TEMP ("nostop " + [guid]::NewGuid().ToString('N').Substring(0,6))
New-Item -ItemType Directory -Force (Join-Path $h2 '.claude') | Out-Null
Set-Content (Join-Path $h2 '.claude/settings.json') '{"hooks":{"PreToolUse":[{"matcher":"Bash","hooks":[{"type":"command","command":"echo pre"}]}]}}' -NoNewline
& powershell -NoProfile -ExecutionPolicy Bypass -File $inst -ProjectRoot $h2 | Out-Null
$jh2 = Get-Content (Join-Path $h2 '.claude/settings.json') -Raw -Encoding UTF8 | ConvertFrom-Json
Assert ($jh2.hooks.PreToolUse[0].hooks[0].command -eq 'echo pre') 'no-stop: PreToolUse preserved'
Assert (@($jh2.hooks.Stop).Count -eq 1) 'no-stop: Stop added'
Remove-Item -Recurse -Force $h1,$h2

if ($fail -eq 0) { Write-Host 'PASS test-install-hooks' } else { exit 1 }
