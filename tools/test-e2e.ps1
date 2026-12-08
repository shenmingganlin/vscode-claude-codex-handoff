$ErrorActionPreference='Stop'
$root = Split-Path $PSScriptRoot -Parent
$fail=0; function Assert($c,$m){ if(-not $c){Write-Host "FAIL $m";$script:fail=1} }
$p = Join-Path $env:TEMP ("e2e-proj " + [guid]::NewGuid().ToString('N').Substring(0,6))
if ($p -match '机械臂实验') { throw 'refuse arm project' }
New-Item -ItemType Directory -Force (Join-Path $p '.claude'),(Join-Path $p '.agent-handoff'),(Join-Path $p 'handoff') | Out-Null
Set-Content (Join-Path $p 'CLAUDE.md') '# fake project'
Set-Content (Join-Path $p '.claude/settings.json') '{"hooks":{"PostToolUse":[{"matcher":"Edit","hooks":[{"type":"command","command":"elab lint"}]}]}}' -NoNewline
Copy-Item (Join-Path $root 'scripts/notify.ps1') (Join-Path $p '.agent-handoff/notify.ps1')
Copy-Item (Join-Path $root 'scripts/sounds') (Join-Path $p '.agent-handoff/sounds') -Recurse
Copy-Item (Join-Path $root 'VERSION') (Join-Path $p '.agent-handoff/VERSION')
Copy-Item (Join-Path $root 'templates/to-codex.md') (Join-Path $p 'handoff/to-codex.md')
Copy-Item (Join-Path $root 'templates/from-codex.md') (Join-Path $p 'handoff/from-codex.md')
& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $root 'scripts/install-hooks.ps1') -ProjectRoot $p | Out-Null
$j = Get-Content (Join-Path $p '.claude/settings.json') -Raw -Encoding UTF8 | ConvertFrom-Json
Assert ($j.hooks.PostToolUse[0].hooks[0].command -eq 'elab lint') 'kept existing hook'
Assert (@($j.hooks.Stop).Count -eq 1) 'stop added'
$out = & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $p '.agent-handoff/notify.ps1') -Agent Codex -Status done -DryRun 2>&1 | Out-String
Assert ($out -match 'Codex 写完了') 'dry-run copy'
Assert ($out -match 'codex-done.wav') 'dry-run uses wav sound'
Assert (Test-Path (Join-Path $p '.agent-handoff/sounds/codex-done.wav')) 'sounds deployed'
Assert ((Test-Path (Join-Path $p 'handoff/to-codex.md')) -and (Test-Path (Join-Path $p 'handoff/from-codex.md'))) 'mailbox exists'
Remove-Item -Recurse -Force $p
if($fail -eq 0){Write-Host 'PASS test-e2e'} else {exit 1}
