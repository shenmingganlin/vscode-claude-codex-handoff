<#
.SYNOPSIS
    把一条 Claude Stop 钩子并入目标项目的 .claude/settings.json。
    幂等、改前备份、只追加不覆盖既有钩子、坏 JSON 时中止不改文件。
.EXAMPLE
    powershell -File install-hooks.ps1 -ProjectRoot "D:\proj"
    powershell -File install-hooks.ps1 -ProjectRoot "D:\proj" -DryRun
#>
param(
  [string]$ProjectRoot = (Get-Location).Path,
  [switch]$DryRun
)

$ErrorActionPreference = 'Stop'

$settings = Join-Path $ProjectRoot '.claude\settings.json'
# 钩子由 cmd.exe 执行，反斜杠才不会报"路径语法不正确"；统一成正斜杠→反斜杠。
$notify = (Join-Path $ProjectRoot '.agent-handoff\notify.ps1') -replace '/', '\'

$raw = '{}'
if (Test-Path $settings) { $raw = Get-Content $settings -Raw }

try {
  $obj = $raw | ConvertFrom-Json
} catch {
  [Console]::Error.WriteLine("settings.json 解析失败，未修改: $($_.Exception.Message)")
  exit 1
}
if ($null -eq $obj) { $obj = New-Object psobject }

# 确保 hooks 存在
if (-not ($obj.PSObject.Properties.Name -contains 'hooks') -or $null -eq $obj.hooks) {
  $obj | Add-Member -NotePropertyName hooks -NotePropertyValue (New-Object psobject) -Force
}

# 收集现有 Stop 条目
$stops = @()
if ($obj.hooks.PSObject.Properties.Name -contains 'Stop' -and $null -ne $obj.hooks.Stop) {
  $stops = @($obj.hooks.Stop)
}

# 幂等判重
foreach ($entry in $stops) {
  if ($entry.PSObject.Properties.Name -contains 'hooks' -and $entry.hooks) {
    foreach ($h in @($entry.hooks)) {
      if ($h.command -and ($h.command -match 'notify\.ps1')) {
        Write-Output 'already installed'
        exit 0
      }
    }
  }
}

$cmd = 'powershell -NoProfile -ExecutionPolicy Bypass -File "' + $notify + '" -Agent Claude -Status done'
$newEntry = [pscustomobject]@{
  hooks = @(
    [pscustomobject]@{ type = 'command'; command = $cmd; timeout = 15 }
  )
}

if ($DryRun) {
  Write-Output '将追加的 Stop 条目:'
  Write-Output ($newEntry | ConvertTo-Json -Depth 10)
  exit 0
}

# 备份（原文件存在时）
if (Test-Path $settings) {
  $backup = $settings + '.bak.' + (Get-Date -Format 'yyyyMMddHHmmss')
  Copy-Item $settings $backup
  Write-Output "备份: $backup"
}

# 确保 .claude 目录存在（项目从未用过 Claude Code 时）
$settingsDir = Split-Path $settings -Parent
if ($settingsDir -and -not (Test-Path $settingsDir)) {
  New-Item -ItemType Directory -Force -Path $settingsDir | Out-Null
}

# 写回（合并已有 + 新条目）。必须无 BOM：Claude Code 用 Node 的 JSON.parse，遇 BOM 会报错。
$stopList = @($stops) + $newEntry
$obj.hooks | Add-Member -NotePropertyName Stop -NotePropertyValue $stopList -Force

$out = $obj | ConvertTo-Json -Depth 20
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllText($settings, $out, $utf8NoBom)
Write-Output '已追加 Stop 钩子:'
Write-Output ($newEntry | ConvertTo-Json -Depth 10)
exit 0
