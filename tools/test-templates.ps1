$ErrorActionPreference='Stop'
$root = Split-Path $PSScriptRoot -Parent
$fail=0; function Assert($c,$m){ if(-not $c){Write-Host "FAIL $m";$script:fail=1} }
$a = Get-Content (Join-Path $root 'templates/AGENTS.md') -Raw -Encoding UTF8
foreach($t in '{{PROJECT_NAME}}','{{PROJECT_ROOT}}','{{RUNTIME}}','{{BUILD_CMD}}','{{TEST_CMD}}','{{SAFETY_BOUNDARIES}}','{{ALLOWED_PATHS}}','{{HANDOFF_DIR}}'){ Assert ($a.Contains($t)) "AGENTS has $t" }
Assert ($a -match '-Agent Codex') 'AGENTS notify clause'
Assert ($a -match '反斜杠' -and $a -match '正斜杠') 'AGENTS notify clause warns backslash-only (Windows cmd)'
Assert ($a -notmatch '\{\{PROJECT_ROOT\}\}/') 'AGENTS notify path must not use forward slash'
$tc = Get-Content (Join-Path $root 'templates/to-codex.md') -Raw -Encoding UTF8
Assert ($tc -match '当前任务' -and $tc -match 'from-codex\.md') 'to-codex content'
$fc = Get-Content (Join-Path $root 'templates/from-codex.md') -Raw -Encoding UTF8
Assert ($fc -match '## 契约确认') 'from-codex has contract-confirm section'
foreach($f in 'templates/AGENTS.md','templates/to-codex.md','templates/from-codex.md'){ Assert (-not ((Get-Content (Join-Path $root $f) -Raw -Encoding UTF8) -match '机械臂实验')) "$f is generic" }
if($fail -eq 0){Write-Host 'PASS test-templates'} else {exit 1}
