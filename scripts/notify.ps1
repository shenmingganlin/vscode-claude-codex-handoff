<#
.SYNOPSIS
    双 AI 协作通知：弹一条 Windows toast，区分「谁写完了 / 谁在等你」。
    任何失败都不影响上游（恒退出 0），必要时把未弹出的通知写进 fallback 日志。
.DESCRIPTION
    用 Windows PowerShell 5.1 运行（WinRT toast 仅在 5.1 可用）。
    示例：
      powershell -File notify.ps1 -Agent Claude -Status done
      powershell -File notify.ps1 -Agent Codex  -Status waiting
#>
param(
  [Parameter(Mandatory)][ValidateSet('Claude','Codex')] [string]$Agent,
  [ValidateSet('done','waiting')] [string]$Status = 'done',
  [string]$Title,
  [string]$Body,
  [string]$Sound,
  [string]$FallbackLog,
  [switch]$DryRun,
  [switch]$SimulateFailure
)

$ErrorActionPreference = 'Stop'
if (-not $FallbackLog) { $FallbackLog = Join-Path $PSScriptRoot 'notify.log' }

# 执行痕迹：每次被调用都记一行，与通知成败无关，用于确认 Stop 钩子是否真的运行。
try {
  $traceLog = Join-Path $PSScriptRoot 'notify-trace.log'
  Add-Content -Path $traceLog -Value ("[{0}] invoked {1}/{2}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Agent, $Status) -Encoding utf8
} catch { }

# 风格一默认文案 + 提示音（用 WAV 文件，不用 SystemSounds：
# 本机系统音效方案为空会导致 SystemSounds 无声或回退成刺耳蜂鸣）。
# WAV 在脚本目录的 sounds/ 下，四个声音各不同、清脆不刺耳。
$defaults = @{
  'Claude/done'    = @{ Title='Claude 写完了';   Body='交接已放 to-codex.md，轮到 Codex'; Sound='claude-done.wav' }
  'Claude/waiting' = @{ Title='Claude 等你拍板'; Body='有个决定要你选';                    Sound='claude-waiting.wav' }
  'Codex/done'     = @{ Title='Codex 写完了';    Body='报告在 from-codex.md，去验收';       Sound='codex-done.wav' }
  'Codex/waiting'  = @{ Title='Codex 卡住了';    Body='已写入 from-codex.md，转给 Claude';  Sound='codex-waiting.wav' }
}

$key = "$Agent/$Status"
$entry = @{ Title=$defaults[$key].Title; Body=$defaults[$key].Body; Sound=$defaults[$key].Sound }

# 可选配置文件覆盖（项目可自定义文案/路径）
$cfgPath = Join-Path $PSScriptRoot 'notify-config.json'
if (Test-Path $cfgPath) {
  try {
    $cfg = Get-Content $cfgPath -Raw | ConvertFrom-Json
    $a = $Agent.ToLower()
    if ($cfg.$a -and $cfg.$a.$Status) {
      if ($cfg.$a.$Status.title) { $entry.Title = $cfg.$a.$Status.title }
      if ($cfg.$a.$Status.body)  { $entry.Body  = $cfg.$a.$Status.body }
      if ($cfg.$a.$Status.sound) { $entry.Sound  = $cfg.$a.$Status.sound }
    }
  } catch { }
}

# 显式参数最优先
if ($Title) { $entry.Title = $Title }
if ($Body)  { $entry.Body  = $Body }

function Write-Fallback([string]$reason) {
  try {
    $line = "[{0}] {1}/{2} 通知未弹出: {3} | {4} ({5})" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Agent, $Status, $entry.Title, $entry.Body, $reason
    $dir = Split-Path $FallbackLog -Parent
    if ($dir -and -not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    Add-Content -Path $FallbackLog -Value $line -Encoding utf8
  } catch { }
}

# XML 转义
function Esc([string]$s) {
  if ($null -eq $s) { return '' }
  $s.Replace('&','&amp;').Replace('<','&lt;').Replace('>','&gt;').Replace('"','&quot;').Replace("'",'&apos;')
}

$scenario = ''
if ($Status -eq 'waiting') { $scenario = ' scenario="reminder"' }
$xml = @"
<toast$scenario><visual><binding template="ToastGeneric">
  <text>$(Esc $entry.Title)</text><text>$(Esc $entry.Body)</text>
</binding></visual>
<audio silent="true"/></toast>
"@

if ($DryRun) {
  Write-Output "TITLE: $($entry.Title)"
  Write-Output "BODY: $($entry.Body)"
  Write-Output "SOUND: $($entry.Sound)"
  Write-Output "XML: $xml"
  exit 0
}

if ($SimulateFailure) {
  Write-Fallback 'SimulateFailure'
  exit 0
}

# 声音：播 sounds/ 下的 WAV（进程直接播放，勿扰/专注助手不影响声音本身）。
# 若指定的是 WAV 文件名则从 sounds/ 播；否则视为旧式名字、回退到 SystemSounds。
try {
  $wav = Join-Path $PSScriptRoot ('sounds\' + $entry.Sound)
  if ($entry.Sound -match '\.wav$' -and (Test-Path $wav)) {
    $player = New-Object System.Media.SoundPlayer($wav)
    $player.PlaySync()
  } elseif ($entry.Sound -match '^(Asterisk|Beep|Exclamation|Hand)$') {
    [System.Media.SystemSounds]::$($entry.Sound).Play()
  }
} catch { }

try {
  [Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime] | Out-Null
  [Windows.Data.Xml.Dom.XmlDocument, Windows.Data.Xml.Dom.XmlDocument, ContentType = WindowsRuntime] | Out-Null
  $doc = New-Object Windows.Data.Xml.Dom.XmlDocument
  $doc.LoadXml($xml)
  $toast = New-Object Windows.UI.Notifications.ToastNotification($doc)
  $appId = '{1AC14E77-02E7-4E5D-B744-2EB1AE5198B7}\WindowsPowerShell\v1.0\powershell.exe'
  [Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier($appId).Show($toast)
  exit 0
} catch {
  Write-Fallback $_.Exception.Message
  exit 0
}
