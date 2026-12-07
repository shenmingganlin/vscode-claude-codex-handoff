$ErrorActionPreference='Stop'
$root = Split-Path $PSScriptRoot -Parent
$fail=0; function Assert($c,$m){ if(-not $c){Write-Host "FAIL $m";$script:fail=1} }
$readme = Get-Content (Join-Path $root 'README.md') -Raw -Encoding UTF8
Assert ($readme -match 'BOOTSTRAP\.md') 'README references BOOTSTRAP'
Assert ($readme -match 'Claude' -and $readme -match 'Codex') 'README mentions both'
Assert ($readme -match '为什么') 'README has why section'
foreach($m in [regex]::Matches($readme,'\]\((?!https?:)([^)#]+)\)')){ $p=Join-Path $root $m.Groups[1].Value; Assert (Test-Path $p) "link exists: $($m.Groups[1].Value)" }
$boot = Get-Content (Join-Path $root 'BOOTSTRAP.md') -Raw -Encoding UTF8
foreach($k in 'clone','AGENTS.md','handoff','install-hooks','notify','契约确认'){ Assert ($boot -match [regex]::Escape($k)) "BOOTSTRAP step: $k" }
$proto = Get-Content (Join-Path $root 'docs/protocol.md') -Raw -Encoding UTF8
Assert ($proto -match '两道验收') 'protocol mentions two-gate'
if($fail -eq 0){Write-Host 'PASS test-docs'} else {exit 1}
