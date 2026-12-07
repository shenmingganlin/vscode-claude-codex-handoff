# vscode-claude-codex-handoff Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 构建一个可一键部署到任意 VS Code 项目的双 AI 协作工具包（Claude Code 出计划/验收，Codex 出实现，两个交接文件 + 两阶段验收 + Windows 通知）。

**Architecture:** 纯文件工具包（模板 + 两个 PowerShell 脚本 + 文档）。部署由用户把 `BOOTSTRAP.md` 里的提示词粘给 Claude，Claude clone 固定 tag、读项目、生成专属 `AGENTS.md` 与信箱、装 `notify.ps1`、合并 Claude `Stop` 钩子，最后靠 Codex 写回契约确认完成“部署即验收”。

**Tech Stack:** PowerShell 5.1（`powershell.exe`，WinRT toast 只在 5.1 可用）、Markdown、Git。

**Spec:** `docs/design.md`

## Global Constraints

- **只在 `d:\MyDocuments\vscode-claude-codex-handoff` 内工作。绝不修改 `d:\MyDocuments\EmbeddedLab\projects\机械臂实验`（机械臂项目）及其 git 仓库。端到端验证一律用 `%TEMP%` 下的临时目录，绝不用机械臂项目做试验。**
- 通知脚本必须用 **Windows PowerShell 5.1**（`powershell.exe`）运行；`pwsh 7` 找不到 WinRT toast 类型。
- 所有脚本**幂等**；改 `settings.json` 前必须备份；绝不覆盖已存在的 `AGENTS.md` / `settings.json` / 信箱文件，只增量或询问。
- 不装第三方模块（禁止 BurntToast），不 `pip`/`npm install`。
- `notify.ps1` 通知失败时**始终退出 0**，写一行到 fallback 日志，不得让上游失败。
- 文档用中文；Windows 优先，非 Windows 上通知降级（写日志不弹窗）且不崩溃。
- README 中引用的每个本地文件必须真实存在。
- 版本号从 `1.0.0` 起（`VERSION` 文件）。

## Review Focus

- `settings.json` 已含其它钩子（如 `PostToolUse`）→ 合并后**原样保留**，只追加 `Stop`。
- `settings.json` 缺少 `hooks` 或缺少 `Stop` → 优雅创建，不报错。
- `settings.json` 是坏 JSON → **中止且不写文件**，非零退出。
- 目标路径含空格或中文（`机械臂实验` 正是这种）→ 钩子命令里的路径必须加引号，能正确执行。
- 重复运行 bootstrap → 幂等，`Stop` 里不出现第二条 `notify.ps1`。
- Focus Assist / 通知被关 → `notify.ps1` 写 fallback 日志、退出 0、不抛异常。
- 目标项目已有 `AGENTS.md` → 不覆盖，给 diff 询问。

---

### Task 1: 仓库骨架与版本

**Files:**
- Create: `d:\MyDocuments\vscode-claude-codex-handoff\VERSION`
- Create: `d:\MyDocuments\vscode-claude-codex-handoff\.gitignore`
- Create: `d:\MyDocuments\vscode-claude-codex-handoff\tools\test-repo.ps1`

**Interfaces:**
- Produces: 仓库根目录、`VERSION=1.0.0`、`.gitignore`。

- [ ] **Step 1: 写 VERSION**

`VERSION` 内容仅一行：`1.0.0`

- [ ] **Step 2: 写 .gitignore**

```text
.agent-handoff/notify.log
*.bak.*
.pytest_cache/
```

- [ ] **Step 3: 写 `tools/test-repo.ps1`**（校验骨架）

```powershell
$ErrorActionPreference='Stop'
$root = Split-Path $PSScriptRoot -Parent
$fail = 0
if ((Get-Content (Join-Path $root 'VERSION') -Raw).Trim() -ne '1.0.0') { Write-Host 'FAIL VERSION'; $fail=1 }
if (-not (Test-Path (Join-Path $root '.gitignore'))) { Write-Host 'FAIL .gitignore'; $fail=1 }
if ($fail -eq 0) { Write-Host 'PASS test-repo' } else { exit 1 }
```

- [ ] **Step 4: 运行验证**

Run: `powershell -NoProfile -ExecutionPolicy Bypass -File tools/test-repo.ps1`
Expected: `PASS test-repo`

- [ ] **Step 5: git 初始化**

```bash
git init
git add -A
git commit -m "chore: repo skeleton, VERSION 1.0.0"
```

---

### Task 2: notify.ps1（通知脚本 + 测试）

**Files:**
- Create: `scripts/notify.ps1`
- Create: `scripts/notify-config.sample.json`
- Create: `tools/test-notify.ps1`

**Interfaces:**
- Produces: `notify.ps1 -Agent <Claude|Codex> -Status <done|waiting> [-Title] [-Body] [-FallbackLog] [-DryRun] [-SimulateFailure]`，退出码恒为 0（参数非法除外）。
- 声音映射：Claude/done=`Notification.IM`，Codex/done=`Notification.SMS`，任一/waiting=`Notification.Reminder`。
- 文案（风格一）见下表。

| Agent | Status | Title | Body |
| --- | --- | --- | --- |
| Claude | done | `Claude 写完了` | `交接已放 to-codex.md，轮到 Codex` |
| Claude | waiting | `Claude 等你拍板` | `有个决定要你选` |
| Codex | done | `Codex 写完了` | `报告在 from-codex.md，去验收` |
| Codex | waiting | `Codex 卡住了` | `已写入 from-codex.md，转给 Claude` |

- [ ] **Step 1: 写失败测试 `tools/test-notify.ps1`**

断言四组合的 `-DryRun` 标准输出分别包含对应 Title、Body、声音名；`-SimulateFailure` 后 fallback 日志新增一行且退出 0；全部退出码为 0。

```powershell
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
Check 'Claude' 'done'    'Claude 写完了'   '交接已放 to-codex.md，轮到 Codex' 'Notification.IM'
Check 'Claude' 'waiting' 'Claude 等你拍板' '有个决定要你选'                 'Notification.Reminder'
Check 'Codex'  'done'    'Codex 写完了'    '报告在 from-codex.md，去验收'    'Notification.SMS'
Check 'Codex'  'waiting' 'Codex 卡住了'    '已写入 from-codex.md，转给 Claude' 'Notification.Reminder'
$log = Join-Path $env:TEMP ("notify-fallback-" + [guid]::NewGuid().ToString('N') + ".log")
& powershell -NoProfile -ExecutionPolicy Bypass -File $n -Agent Claude -Status done -SimulateFailure -FallbackLog $log | Out-Null
if ($LASTEXITCODE -ne 0 -or -not (Test-Path $log) -or (Get-Content $log).Count -lt 1) { Write-Host 'FAIL fallback'; $fail=1 }
if ($fail -eq 0) { Write-Host 'PASS test-notify' } else { exit 1 }
```

- [ ] **Step 2: 运行确认失败**

Run: `powershell -NoProfile -ExecutionPolicy Bypass -File tools/test-notify.ps1`
Expected: FAIL（`notify.ps1` 尚不存在）。

- [ ] **Step 3: 实现 `scripts/notify.ps1`**

签名与要点：

```powershell
param(
  [Parameter(Mandatory)][ValidateSet('Claude','Codex')] [string]$Agent,
  [ValidateSet('done','waiting')] [string]$Status = 'done',
  [string]$Title, [string]$Body,
  [string]$FallbackLog = (Join-Path $PSScriptRoot 'notify.log'),
  [switch]$DryRun, [switch]$SimulateFailure
)
```

- 内置默认表（上表 4 行 + 声音映射），若 `$PSScriptRoot\notify-config.json` 存在则用其覆盖默认；显式 `-Title/-Body` 再覆盖。
- `Write-Fallback`：把 `[时间] Agent/Status 通知未弹出: Title | Body` 追加到 `$FallbackLog`（`try/catch` 包住，失败也忽略）。
- 组装 toast XML（标题/正文做 XML 转义；`waiting` 用 `scenario="reminder"`）：

```xml
<toast{scenario}><visual><binding template="ToastGeneric">
  <text>TITLE</text><text>BODY</text></binding></visual>
  <audio src="ms-winsoundevent:SOUND"/></toast>
```

- `-DryRun`：只打印 `TITLE`、`BODY`、`SOUND` 和 XML，`exit 0`。
- `-SimulateFailure`：直接走 `Write-Fallback`，`exit 0`。
- 正常路径：`try { [Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType=WindowsRuntime] | Out-Null; ... CreateToastNotifier('{1AC14E77-02E7-4E5D-B744-2EB1AE5198B7}\WindowsPowerShell\v1.0\powershell.exe').Show($toast) } catch { Write-Fallback }`；最后 `exit 0`。
- 整个脚本外层 `try/catch`，`catch` 里 `Write-Fallback` 后 `exit 0`。

- [ ] **Step 4: 写 `scripts/notify-config.sample.json`**

```json
{ "claude": { "done": {"title":"Claude 写完了","body":"交接已放 to-codex.md，轮到 Codex","sound":"Notification.IM"} },
  "codex":  { "done": {"title":"Codex 写完了","body":"报告在 from-codex.md，去验收","sound":"Notification.SMS"} } }
```

- [ ] **Step 5: 运行测试确认通过**

Run: `powershell -NoProfile -ExecutionPolicy Bypass -File tools/test-notify.ps1`
Expected: `PASS test-notify`

- [ ] **Step 6: 人工弹一条真通知**

Run: `powershell -NoProfile -ExecutionPolicy Bypass -File scripts/notify.ps1 -Agent Claude -Status done`
Expected: 屏幕右上角弹出「Claude 写完了」，并响 `Notification.IM`。若被 Focus Assist 挡住，检查 `scripts/notify.log`。

- [ ] **Step 7: Commit**

```bash
git add scripts/notify.ps1 scripts/notify-config.sample.json tools/test-notify.ps1
git commit -m "feat: notify.ps1 with style-1 copy and per-agent sounds"
```

---

### Task 3: install-hooks.ps1（合并 Claude Stop 钩子 + 测试）

**Files:**
- Create: `scripts/install-hooks.ps1`
- Create: `tools/test-install-hooks.ps1`

**Interfaces:**
- Produces: `install-hooks.ps1 -ProjectRoot <dir> [-DryRun]`，把一条 `Stop` 钩子追加进 `<dir>/.claude/settings.json`，命令为：
  `powershell -NoProfile -ExecutionPolicy Bypass -File "<dir>/.agent-handoff/notify.ps1" -Agent Claude -Status done`
- 幂等：`Stop` 中已存在 command 含 `notify.ps1` 的条目则跳过、不写、不备份。

- [ ] **Step 1: 写失败测试 `tools/test-install-hooks.ps1`**

覆盖：路径含空格、保留既有 `PostToolUse`、幂等、备份生成、坏 JSON 中止不写。

```powershell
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
& powershell -NoProfile -ExecutionPolicy Bypass -File $inst -ProjectRoot $q 2>$null | Out-Null
$code = $LASTEXITCODE
Assert ($code -ne 0) 'bad json exits nonzero'
Assert ((Get-Content (Join-Path $q '.claude/settings.json') -Raw) -eq $before) 'bad json unchanged'

Remove-Item -Recurse -Force $p,$q
if ($fail -eq 0) { Write-Host 'PASS test-install-hooks' } else { exit 1 }
```

- [ ] **Step 2: 运行确认失败**

Run: `powershell -NoProfile -ExecutionPolicy Bypass -File tools/test-install-hooks.ps1`
Expected: FAIL（脚本不存在）。

- [ ] **Step 3: 实现 `scripts/install-hooks.ps1`**

签名：`param([string]$ProjectRoot = (Get-Location).Path, [switch]$DryRun)`

合并算法（关键，按序）：

```text
settings = ProjectRoot/.claude/settings.json
raw = 读文件（不存在则 raw = '{}'）
try { obj = raw | ConvertFrom-Json } catch { 写 stderr "settings.json 解析失败，未修改"; exit 1 }
确保 obj.hooks 存在；确保 obj.hooks.Stop 是数组
already = Stop 中存在 entry 且其 hooks[].command 匹配 'notify\.ps1'
if already { 打印 'already installed'; exit 0 }
cmd = 'powershell -NoProfile -ExecutionPolicy Bypass -File "' + (Join-Path ProjectRoot '.agent-handoff/notify.ps1') + '" -Agent Claude -Status done'
newEntry = @{ hooks = @(@{ type='command'; command=cmd; timeout=15 }) }
obj.hooks.Stop = @($obj.hooks.Stop) + (New-Object psobject -Property $newEntry)
if DryRun { 打印将追加的 newEntry 的 JSON; exit 0 }
backup = settings + '.bak.' + (Get-Date -Format yyyyMMddHHmmss)
Copy settings -> backup（原文件存在时）
out = obj | ConvertTo-Json -Depth 20
写 out 到 settings
打印 diff：追加的 entry JSON + backup 路径
exit 0
```

- [ ] **Step 4: 运行测试确认通过**

Run: `powershell -NoProfile -ExecutionPolicy Bypass -File tools/test-install-hooks.ps1`
Expected: `PASS test-install-hooks`

- [ ] **Step 5: Commit**

```bash
git add scripts/install-hooks.ps1 tools/test-install-hooks.ps1
git commit -m "feat: idempotent, backed-up Stop-hook installer"
```

---

### Task 4: 模板（AGENTS.md / to-codex.md / from-codex.md）

**Files:**
- Create: `templates/AGENTS.md`
- Create: `templates/to-codex.md`
- Create: `templates/from-codex.md`
- Create: `tools/test-templates.ps1`

**Interfaces:**
- Produces: 三个模板，`AGENTS.md` 含占位符 `{{PROJECT_NAME}} {{PROJECT_ROOT}} {{RUNTIME}} {{BUILD_CMD}} {{TEST_CMD}} {{SAFETY_BOUNDARIES}} {{ALLOWED_PATHS}} {{HANDOFF_DIR}}`；含 Codex 通知条款。

- [ ] **Step 1: 写失败测试 `tools/test-templates.ps1`**

```powershell
$ErrorActionPreference='Stop'
$root = Split-Path $PSScriptRoot -Parent
$fail=0; function Assert($c,$m){ if(-not $c){Write-Host "FAIL $m";$script:fail=1} }
$a = Get-Content (Join-Path $root 'templates/AGENTS.md') -Raw
foreach($t in '{{PROJECT_NAME}}','{{PROJECT_ROOT}}','{{RUNTIME}}','{{BUILD_CMD}}','{{TEST_CMD}}','{{SAFETY_BOUNDARIES}}','{{ALLOWED_PATHS}}','{{HANDOFF_DIR}}'){ Assert ($a.Contains($t)) "AGENTS has $t" }
Assert ($a -match 'notify\.ps1 -Agent Codex') 'AGENTS notify clause'
$tc = Get-Content (Join-Path $root 'templates/to-codex.md') -Raw
Assert ($tc -match '当前任务' -and $tc -match 'from-codex\.md') 'to-codex content'
$fc = Get-Content (Join-Path $root 'templates/from-codex.md') -Raw
Assert ($fc -match '## 契约确认') 'from-codex has contract-confirm section'
foreach($f in 'templates/AGENTS.md','templates/to-codex.md','templates/from-codex.md'){ Assert (-not ((Get-Content (Join-Path $root $f) -Raw) -match '机械臂实验')) "$f is generic" }
if($fail -eq 0){Write-Host 'PASS test-templates'} else {exit 1}
```

- [ ] **Step 2: 运行确认失败** → `FAIL`（模板不存在）

- [ ] **Step 3: 写三个模板**
  - `templates/AGENTS.md`：项目描述/仓库根/运行环境/安全边界/允许运行/允许修改/编码约定/已知陷阱/完成定义/两道验收/交接文件流程/**“每次写完 from-codex.md 后必须运行 `notify.ps1 -Agent Codex -Status <done|waiting>`”**，全部用上面占位符。
  - `templates/to-codex.md`：状态表（编号=无/空闲）+「当前任务（无）」+ 用法说明 + 通信协议 + 任务编号规则。
  - `templates/from-codex.md`：填写说明 + 任务结果格式 + 非任务回复格式 + `## 契约确认` 小节。

- [ ] **Step 4: 运行测试确认通过** → `PASS test-templates`

- [ ] **Step 5: Commit**

```bash
git add templates tools/test-templates.ps1
git commit -m "feat: AGENTS/handoff templates with placeholders"
```

---

### Task 5: 文档（README / BOOTSTRAP / protocol）

**Files:**
- Create: `README.md`
- Create: `BOOTSTRAP.md`
- Create: `docs/protocol.md`
- Create: `tools/test-docs.ps1`

**Interfaces:**
- Consumes: 前面所有脚本与模板的路径。
- Produces: README 含「为什么」趣味段 + 「复制这段提示词」区块；BOOTSTRAP.md 含 9 步部署清单；protocol.md 讲信箱/两道验收/对抗性复验。

- [ ] **Step 1: 写失败测试 `tools/test-docs.ps1`**

断言：README 引用的相对本地链接都存在；README 含 `BOOTSTRAP.md` 与对 Claude/Codex 的对比；BOOTSTRAP 含 9 步关键字；protocol.md 存在且提到“两道验收”。

```powershell
$ErrorActionPreference='Stop'
$root = Split-Path $PSScriptRoot -Parent
$fail=0; function Assert($c,$m){ if(-not $c){Write-Host "FAIL $m";$script:fail=1} }
$readme = Get-Content (Join-Path $root 'README.md') -Raw
Assert ($readme -match 'BOOTSTRAP\.md') 'README references BOOTSTRAP'
Assert ($readme -match 'Claude' -and $readme -match 'Codex') 'README mentions both'
Assert ($readme -match '为什么') 'README has why section'
foreach($m in [regex]::Matches($readme,'\]\((?!https?:)([^)#]+)\)')){ $p=Join-Path $root $m.Groups[1].Value; Assert (Test-Path $p) "link exists: $($m.Groups[1].Value)" }
$boot = Get-Content (Join-Path $root 'BOOTSTRAP.md') -Raw
foreach($k in 'clone','AGENTS.md','handoff','install-hooks','notify','契约确认'){ Assert ($boot -match [regex]::Escape($k)) "BOOTSTRAP step: $k" }
$proto = Get-Content (Join-Path $root 'docs/protocol.md') -Raw
Assert ($proto -match '两道验收') 'protocol mentions two-gate'
if($fail -eq 0){Write-Host 'PASS test-docs'} else {exit 1}
```

- [ ] **Step 2: 运行确认失败** → `FAIL`

- [ ] **Step 3: 写三份文档**
  - `README.md`：一句话简介 → **为什么（趣味现实段：GPT 后端强但发散差、防御过严，动不动就拒绝/加一堆免责；Claude 前端强、思路好、会指挥、验收严，但后端硬啃略逊；所以让 Claude 当“包工头”、Codex 当“码农”，用通知把两个工位连起来）** → ⚡一键部署（指向 BOOTSTRAP.md）→ 五步邮箱往返 → 通知样式 → 安全（备份+diff+幂等）→ 手工方式 → 目录结构。
  - `BOOTSTRAP.md`：可复制提示词（取包 + 读项目 + 生成契约 + 装通知 + 接钩子 + 建信箱 + 冒烟 + 交付 + 邮箱往返验收），内含「任何一步没把握就停下问人」。
  - `docs/protocol.md`：信箱流程表、两道验收、对抗性复验（计划方独立构造测试）、失败回退。

- [ ] **Step 4: 运行测试确认通过** → `PASS test-docs`

- [ ] **Step 5: Commit**

```bash
git add README.md BOOTSTRAP.md docs/protocol.md tools/test-docs.ps1
git commit -m "docs: README with why-section, BOOTSTRAP prompt, protocol"
```

---

### Task 6: 端到端演练（临时目录，不碰机械臂项目）

**Files:**
- Create: `tools/test-e2e.ps1`

**Interfaces:**
- Consumes: Task 2/3/4/5 全部产物。

- [ ] **Step 1: 写 `tools/test-e2e.ps1`**：在 `%TEMP%` 建一个假项目（含 `CLAUDE.md`、`.claude/settings.json` 带既有钩子），拷 `.agent-handoff/notify.ps1`+`VERSION`，跑 `install-hooks`，跑 `notify -DryRun`，断言：信箱骨架可建、settings 合法且保留原钩子、notify DryRun 有风格一文案。**脚本内断言目标路径必须位于 `$env:TEMP` 下，且显式拒绝任何包含 `机械臂实验` 的路径。**

```powershell
$ErrorActionPreference='Stop'
$root = Split-Path $PSScriptRoot -Parent
$fail=0; function Assert($c,$m){ if(-not $c){Write-Host "FAIL $m";$script:fail=1} }
$p = Join-Path $env:TEMP ("e2e-proj " + [guid]::NewGuid().ToString('N').Substring(0,6))
if ($p -match '机械臂实验') { throw 'refuse arm project' }
New-Item -ItemType Directory -Force (Join-Path $p '.claude'),(Join-Path $p '.agent-handoff'),(Join-Path $p 'handoff') | Out-Null
Set-Content (Join-Path $p 'CLAUDE.md') '# fake project'
Set-Content (Join-Path $p '.claude/settings.json') '{"hooks":{"PostToolUse":[{"matcher":"Edit","hooks":[{"type":"command","command":"elab lint"}]}]}}' -NoNewline
Copy-Item (Join-Path $root 'scripts/notify.ps1') (Join-Path $p '.agent-handoff/notify.ps1')
Copy-Item (Join-Path $root 'VERSION') (Join-Path $p '.agent-handoff/VERSION')
Copy-Item (Join-Path $root 'templates/to-codex.md') (Join-Path $p 'handoff/to-codex.md')
Copy-Item (Join-Path $root 'templates/from-codex.md') (Join-Path $p 'handoff/from-codex.md')
& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $root 'scripts/install-hooks.ps1') -ProjectRoot $p | Out-Null
$j = Get-Content (Join-Path $p '.claude/settings.json') -Raw | ConvertFrom-Json
Assert ($j.hooks.PostToolUse[0].hooks[0].command -eq 'elab lint') 'kept existing hook'
Assert (@($j.hooks.Stop).Count -eq 1) 'stop added'
$out = & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $p '.agent-handoff/notify.ps1') -Agent Codex -Status done -DryRun 2>&1 | Out-String
Assert ($out -match 'Codex 写完了') 'dry-run copy'
Assert ((Test-Path (Join-Path $p 'handoff/to-codex.md')) -and (Test-Path (Join-Path $p 'handoff/from-codex.md'))) 'mailbox exists'
Remove-Item -Recurse -Force $p
if($fail -eq 0){Write-Host 'PASS test-e2e'} else {exit 1}
```

- [ ] **Step 2: 运行** Run: `powershell -NoProfile -ExecutionPolicy Bypass -File tools/test-e2e.ps1` → `PASS test-e2e`
- [ ] **Step 3: 确认没碰机械臂项目** Run: `cd d:\MyDocuments\EmbeddedLab && git -C projects/机械臂实验 status --short`（应无本项目相关改动；本项目在独立目录）
- [ ] **Step 4: Commit**

```bash
git add tools/test-e2e.ps1
git commit -m "test: end-to-end dry run in throwaway temp project"
```

---

### Task 7: 首次提交与打 tag（本地）

**Files:** 无新增（版本/整理）。

- [ ] **Step 1: 汇总跑一遍全部测试**

Run:
```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tools/test-repo.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File tools/test-notify.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File tools/test-install-hooks.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File tools/test-templates.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File tools/test-docs.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File tools/test-e2e.ps1
```
Expected: 6 条全部 `PASS`。

- [ ] **Step 2: 打 tag**

```bash
git add -A
git commit -m "chore: v1.0.0" --allow-empty
git tag v1.0.0
git log --oneline -1 && git tag
```

- [ ] **Step 3: 停在这里等人工过目**

不推送。等用户审阅本地仓库后，再决定 `git remote add origin <url>` 与 `git push -u origin main --tags`。

---

## Self-Review

- **Spec coverage**：design.md 的 6.1 notify→Task2；6.2 钩子→Task3；6.3 Codex 契约条款→Task4（AGENTS 模板含该条）；6.4 部署协议→Task5(BOOTSTRAP)+Task6(e2e)；6.5 占位符→Task4；7 幂等回滚→Task3 测试；8 安全→Task3/6；9 完成定义→Task5 清单；10 版本→Task7；仓库结构→Task1-5 落位。全覆盖。
- **类型/命名一致**：`notify.ps1 -Agent/-Status/-DryRun/-SimulateFailure/-FallbackLog` 在 Task2/6 一致；`install-hooks.ps1 -ProjectRoot` 在 Task3/6 一致；`{{...}}` 占位符名 Task4 定义、Task5 README 说明一致。
- **Review Focus 对应**：坏 JSON→Task3 Step3 `catch exit 1`+测试；缺 Stop→Task3 创建；空格路径→Task3 测试 fixture 含空格+引号断言；幂等→Task3 二次运行断言；Focus Assist→Task2 人工步骤+fallback；已有 AGENTS.md→Task5 BOOTSTRAP 写明“不覆盖、给 diff 问人”。
- **比例**：计划含关键算法（合并、toast XML）与测试断言，未逐行转录实现体。
