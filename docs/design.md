# vscode-claude-codex-handoff · 设计文档

> 状态：草稿，待用户批准。批准后才开始搭仓库。

## 1. 意图（为什么做这个）

把「Claude Code 出计划 + Codex 出实现」的双 AI 协作流程，沉淀成一套**可一键部署到任意项目**的工具包，让作者在 VS Code 里同时驱动两个 AI 插件时：

- 两个 AI **不在聊天窗口里互相喊话**，而是通过两个交接文件（`handoff/to-codex.md`、`handoff/from-codex.md`）通信。聊天窗口只留一句「已写入」，避免转述失真。
- 每个任务走**两道验收**：实现方自测并贴输出 → 计划方独立复验（含对抗性检查），只有复验通过才算完成。
- 任一方**写完回复就弹一条 Windows 通知**，人不用盯屏就知道该去转交给了。

复用的核心不是某个文件，而是：**信箱流程 + 两阶段验收 + 谁在喊我的通知**。

## 2. 目标 / 非目标 / 反目标

**目标**
- 在任意 VS Code 项目里，用户把一段提示词粘给 Claude Code，即可全自动完成部署。
- 部署本身用「邮箱往返」自证成功：Codex 写回契约确认，Claude 核对通过才算装好。
- 通知用「风格一」播报文案，声音区分是谁在喊。
- 幂等、可重复运行、不破坏目标项目已有配置。
- 版本可追踪、可升级。

**非目标**
- 不做跨平台通知（非 Windows 系统降级为「只写日志、不弹窗」，脚本不报错）。
- 不绑定某个具体项目；工具包只用占位符，真实内容由部署时生成。
- 不托管两个 AI 的模型/网关配置（不碰 `~/.codex/config.toml`、不碰模型设置）。

**反目标**
- 为了「自动」而覆盖或静默修改用户已有钩子/AGENTS.md。
- 把通知做成必须联网/必须装第三方模块（BurntToast 等）。
- 部署脚本声称「已验证 Codex 就绪」，而实际只是静态检查——只有邮箱往返能证明这一点。

## 3. 约束

- Windows / PowerShell 5.1（`powershell.exe`）：WinRT toast 只在 5.1 可用，`pwsh 7` 找不到该类型（已实测）。
- Claude 侧触发用 Claude Code 的 **Stop 钩子**（自动），不靠 Claude 自觉。
- Codex 侧触发用 **AGENTS.md 契约条款**（它写完回复自己跑通知脚本），不改 `config.toml` 的 `notify`（那条已属于 Codex 桌面端的电脑操作提示音，覆盖会弄坏它）。
- 模板获取走 **clone 固定 tag**；联网是可接受的成本。
- 仓库先本地搭好、用户过目，再推 GitHub。

## 4. 方案（考虑过、选了哪个、为什么）

| 形态 | 说明 | 取舍 |
| --- | --- | --- |
| A 纯模板仓库 | 只放可复制的模板+说明 | 最简单，但每项目手动接钩子/装通知 |
| **B 模板 + 安装脚本 + AI 一键部署** | 固定 tag 的工具包 + `init`/`install-hooks` 脚本；README 里的提示词让 AI 自动跑完整套 | **选中**：AI 能读懂项目再生专属契约，且部署即验收 |
| C 可安装 CLI / Skill | `relay` 命令或 Claude 技能 | 最通用但工作量最大，现在做偏重 |

关键判断：**把 AI 当部署器**，而不是让静态脚本当主入口。静态脚本只管「拷模板、合并钩子、装通知」这些机械步骤；「读懂项目、生成贴合的 AGENTS.md、决定测试命令」交给 AI。部署脚本保证机械步骤幂等，AI 保证语义正确。

## 5. 仓库结构（工具包本体）

```
vscode-claude-codex-handoff/
├─ README.md                    # 5 分钟上手 + 「复制这段提示词」区块 + 为什么这么设计
├─ BOOTSTRAP.md                 # 那段可复制提示词的规范版（README 引用它）
├─ templates/
│  ├─ AGENTS.md                 # 契约模板（环境/构建/测试/安全边界/允许修改 = 占位）
│  ├─ to-codex.md               # 计划信箱模板
│  └─ from-codex.md             # 回复信箱模板（含格式规范）
├─ scripts/
│  ├─ notify.ps1                # 弹通知：-Agent Claude|Codex -Status done|waiting
│  ├─ install-hooks.ps1         # 合并 Claude Stop 钩子进 .claude/settings.json（备份+diff+幂等）
│  └─ deploy.ps1                # 可选：AI 调用的底层机械步骤集合
├─ VERSION                      # 语义化版本，部署时写入目标项目
└─ docs/
   ├─ design.md                 # 本文件
   └─ protocol.md               # 信箱流程、两阶段验收、对抗性复验的完整说明
```

## 6. 核心组件

### 6.1 notify.ps1（通知）

- 签名：`notify.ps1 -Agent <Claude|Codex> -Status <done|waiting> [-Title ...] [-Body ...] [-FallbackLog <path>]`
- 用 WinRT toast（AppId 用 `powershell.exe` 的 AUMID，已验证可弹）；声音放在 toast XML 的 `<audio src="ms-winsoundevent:Notification.XXX"/>`，一条通知自带声音，不再额外播 SystemSounds（避免双响）。
- 风格一文案（默认）：

  | Agent | Status | 标题 | 正文 | 声音 |
  | --- | --- | --- | --- | --- |
  | Claude | done | `Claude 写完了` | `交接已放 to-codex.md，轮到 Codex` | `Notification.IM` |
  | Claude | waiting | `Claude 等你拍板` | `有个决定要你选` | `Notification.Reminder` |
  | Codex | done | `Codex 写完了` | `报告在 from-codex.md，去验收` | `Notification.SMS` |
  | Codex | waiting | `Codex 卡住了` | `已写入 from-codex.md，转给 Claude` | `Notification.Reminder` |

- toast 被专注助手/通知关闭挡住时：写一行到 `-FallbackLog`（默认 `.agent-handoff/notify.log`）并返回码 0（不阻断调用方）。脚本永不因通知失败让上游失败。
- 文案与文件路径可被 `notify-config.json` 覆盖（给要用别的信箱文件名的项目留口）。

### 6.2 钩子集成（Claude 侧自动触发）

- `install-hooks.ps1` 往目标项目 `.claude/settings.json` 的 `hooks.Stop` 追加一条：
  ```json
  { "type": "command",
    "command": "powershell -NoProfile -ExecutionPolicy Bypass -File \"<项目>/.agent-handoff/notify.ps1\" -Agent Claude -Status done",
    "timeout": 15 }
  ```
- 合并规则（安全第一）：读现有 JSON → 按 `hooks.Stop[].hooks[].command` 里是否已含 `notify.ps1` 判重（幂等）→ 只追加不覆盖 → 先备份 `.claude/settings.json.bak.<时间戳>` → 写前打印 diff 供人过目。
- 任何解析/写失败：不改文件、回退、报错退出。

### 6.3 Codex 侧触发（契约条款）

- 生成的 `AGENTS.md` 里固定一段：
  > 每次把回复写进 `handoff/from-codex.md` 之后，必须运行一次：
  > `powershell -NoProfile -ExecutionPolicy Bypass -File .agent-handoff/notify.ps1 -Agent Codex -Status <done|waiting>`
  > 任务完成/契约确认用 `done`；卡住/需要人回答用 `waiting`。这是回复动作的一部分。
- 不改 `~/.codex/config.toml`。

### 6.4 部署协议（AI 一键部署，README 里那段提示词）

提示词让 Claude 按序执行，每步失败即停、先问人：

1. **取工具包**：`git clone <repo> %TEMP%/agent-handoff && git -C ... checkout vX.Y.Z`（tag 固定，可复现）。
2. **读懂项目**：读 `CLAUDE.md`、`README`、构建/测试入口，识别运行时、构建命令、测试命令、危险操作。
3. **生成契约**：用 `templates/AGENTS.md` 填占位符，生成项目专属 `AGENTS.md`（若已存在则**不覆盖**，改为给 diff 问人）。
4. **装通知**：拷 `notify.ps1`、`VERSION`、`notify-config.json` 到 `.agent-handoff/`。
5. **接钩子**：跑 `install-hooks.ps1`，备份+diff+合并；其他既有钩子保持不动。
6. **建信箱**：`handoff/to-codex.md`（状态=空闲）、`handoff/from-codex.md`（含格式规范）。
7. **冒烟**：弹一条测试通知（`-Agent Claude -Status done`）；若项目有快速且安全的测试命令，跑一次确认基线绿，否则跳过并说明原因。
8. **交付**：打印（a）验收清单，（b）**给 Codex 的提示词**，（c）验证方法。
9. **验收（邮箱往返）**：用户把 (b) 贴给 Codex → Codex 读契约并写 `## 契约确认` 到 `from-codex.md` → 用户对 Claude 说「读 from-codex.md」→ Claude 核对确认内容合格 → 部署完成。

**Claude 能做到的检查边界（写进文档，避免误导）**：Claude 只能验证「文件都在、格式对、钩子进了 settings.json、通知能弹、Codex 的确认内容合理」。它无法读取 Codex 内部状态；真正的就绪证明就是这次往返。

### 6.5 模板占位符

`AGENTS.md` 模板占位：`{{PROJECT_NAME}}`、`{{PROJECT_ROOT}}`、`{{RUNTIME}}`、`{{BUILD_CMD}}`、`{{TEST_CMD}}`、`{{SAFETY_BOUNDARIES}}`、`{{ALLOWED_PATHS}}`、`{{HANDOFF_DIR}}`。部署时由 AI 依据项目实际填写，填不准就留 `TODO(请人工确认)`，不编造。

## 7. 幂等与回滚

- 所有脚本可重复运行：钩子按命令子串判重；文件已存在则跳过或询问；`VERSION` 相同则提示「已是最新」。
- 每次改 `settings.json` 前备份，失败自动还原。
- 部署前 `git status` 干净提示；目标是 git 仓库时建议 AI 先建分支（可选）。

## 8. 安全与失败处理

- 绝不覆盖已有 `AGENTS.md`、`settings.json`、信箱文件，只增量/询问。
- 通知失败不影响上游；所有脚本返回明确退出码。
- 部署不改目标项目的业务代码、不装 Python/Node 依赖。
- 契约模板里保留「不动别人的文件」原则，与源项目的 AGENTS.md 安全边界同构。

## 9. 完成定义（怎么算装好了）

部署验收清单（README 里给用户勾）：
- [ ] `.agent-handoff/notify.ps1`、`VERSION` 存在，版本正确
- [ ] 弹出了一条测试通知
- [ ] `handoff/to-codex.md`、`handoff/from-codex.md` 存在
- [ ] `AGENTS.md` 的环境/构建/测试/安全边界与实际项目相符（抽查）
- [ ] `.claude/settings.json` 有 Stop→notify 钩子，其他钩子原样（看过 diff）
- [ ] Codex 已写 `## 契约确认`，Claude 已核对通过

## 10. 版本与升级

- `VERSION` 语义化版本；README 提示词里 pin tag。
- 升级 = 重跑提示词换新 tag；脚本按需更新 `.agent-handoff/` 与钩子，信箱文件保留。

## 11. 留给实现阶段决定

- `deploy.ps1` 是否要独立成「AI 只需调一个命令」，还是让 AI 分步执行+读脚本输出。倾向：机械步骤封装成脚本，语义步骤（读项目、写 AGENTS.md）由 AI 做。
- toast AppId 是否注册一个自定义 AUMID（显示名「Agent Handoff」更专业），还是先用 `powershell.exe`。MVP 先用后者。
- `notify-config.json` 的 schema 最小字段。
