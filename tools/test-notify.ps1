$ErrorActionPreference='Stop'
$root = Split-Path $PSScriptRoot -Parent
$n = Join-Path $root 'scripts/notify.ps1'
$fail = 0
function Check($agent,$status,$title,$body,$sound){
  $out = & powershell -NoProfile -ExecutionPolicy Bypass -File $n -Agent $agent -Status $status -DryRun 2>&1 | Out-String
  if ($LASTEXITCODE -ne 0 -or $out -notmatch [regex]::Escape($title) -or $out -notmatch [regex]::Escape($body) -or $out -notmatch [regex]::Escape($sound)) {
    Write-Host "FAIL $agent/$status`n$out"; $script:fail=1
  }
}
Check 'Claude' 'done'    'Claude 写完了'   '交接已放 to-codex.md，轮到 Codex' 'claude-done.wav'
Check 'Claude' 'waiting' 'Claude 等你拍板' '有个决定要你选'                 'claude-waiting.wav'
Check 'Codex'  'done'    'Codex 写完了'    '报告在 from-codex.md，去验收'    'codex-done.wav'
Check 'Codex'  'waiting' 'Codex 卡住了'    '已写入 from-codex.md，转给 Claude' 'codex-waiting.wav'
# 四个 WAV 文件必须实际存在
foreach($w in 'claude-done.wav','claude-waiting.wav','codex-done.wav','codex-waiting.wav'){
  if (-not (Test-Path (Join-Path $root "scripts/sounds/$w"))) { Write-Host "FAIL missing scripts/sounds/$w"; $script:fail=1 }
}
$log = Join-Path $env:TEMP ("notify-fallback-" + [guid]::NewGuid().ToString('N') + ".log")
& powershell -NoProfile -ExecutionPolicy Bypass -File $n -Agent Claude -Status done -SimulateFailure -FallbackLog $log | Out-Null
if ($LASTEXITCODE -ne 0 -or -not (Test-Path $log) -or (Get-Content $log).Count -lt 1) { Write-Host 'FAIL fallback'; $fail=1 }
if ($fail -eq 0) { Write-Host 'PASS test-notify' } else { exit 1 }
