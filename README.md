# vscode-claude-codex-handoff

> 在 VS Code 里同时驱动 **Claude Code** 和 **Codex** 两个 AI 插件：
> Claude 出计划、定契约、独立验收；Codex 埋头实现、写测试；
> 两个交接文件当信箱，Windows 通知把两个工位连起来——谁写完了，你不用盯屏也知道。

## 为什么这么搭

说白了，是按各自的脾气分工。

**Codex（GPT 后端）** 后端硬、写代码猛，一行行怼下来又快又稳，测试也肯老老实实补齐。但它发散窄、防御过严：你让它「顺手做个小功能」，它可能先给你列三条风险提示、再反问要不要继续，你不明确说它就不动。让它当**码农**正合适——你把活切碎、边界画清，它就能埋头干到天亮。

**Claude Code（Claude 前端）** 前端强、思路活、会拆任务也会指挥，还愿意替你把关——实现完了它能自己造一套对抗性测试去怀疑对方。缺点也实在：硬啃后端细节时略逊，防御没那么紧，偶尔会自作主张。

于是分工就出来了：**Claude 当包工头**——排活、写契约、审 diff、跑复验；**Codex 当码农**——按图施工、自测、把结果写回文件。两个人之间不靠聊天喊话，靠两个文件传纸条：一个写计划（`handoff/to-codex.md`），一个写回复（`handoff/from-codex.md`）。这样每个结论只有一个版本，不会因为口头转述而失真。

再配一条 **Windows 通知**：谁写完、谁卡住要你拍板，都弹一下、响一声，用不同提示音区分是谁——你就可以安心干别的。

## ⚡ 一键部署到你的项目

不用记步骤，复制下面这段提示词，粘给 **Claude Code**（在你要部署的项目里打开它）即可全自动完成：

```text
[见 BOOTSTRAP.md 里的「可复制提示词」区块，整段复制给 Claude Code]
```

完整提示词、以及它会做什么、怎么验收，见 [BOOTSTRAP.md](BOOTSTRAP.md)。

## 装好之后怎么用（五步信箱往返）

1. Claude 写完计划 → `handoff/to-codex.md`，弹「Claude 写完了」。
2. 你对 Codex 说：「读 AGENTS.md 和 handoff/to-codex.md」。
3. Codex 实现完 → 写 `handoff/from-codex.md`，弹「Codex 写完了」。
4. 你对 Claude 说：「读 handoff/from-codex.md」。
5. Claude 独立复验，通过才算完成。

聊天窗口里谁都不许贴长文，只说一句「已写入」。规则细节见 [docs/protocol.md](docs/protocol.md)。

## 通知长什么样

```text
┌────────────────────────────┐
│ Claude 写完了                │  一声「叮」（Asterisk
│ 交接已放 to-codex.md，轮到 Codex │
└────────────────────────────┘
┌────────────────────────────┐
│ Claude 等你拍板              │  醒目的警示音（Exclamation）
│ 有个决定要你选               │
└────────────────────────────┘
┌────────────────────────────┐
│ Codex 写完了                 │  另一声「嘀」（Beep），一听就知道是它
│ 报告在 from-codex.md，去验收  │
└────────────────────────────┘
┌────────────────────────────┐
│ Codex 卡住了                 │  醒目的警示音（Hand）
│ 已写入 from-codex.md，转给 Claude │
└────────────────────────────┘
```

## 它怎么保证安全

- **不覆盖**你已有的 `AGENTS.md` / `.claude/settings.json` / 信箱文件，只增量，遇到已存在就给你看 diff 再问。
- 改 `.claude/settings.json` 前**先备份**（`settings.json.bak.<时间戳>`），失败自动不写。
- 所有脚本**幂等**，重复跑不会装两遍钩子。
- 通知发不出去（专注助手/通知关闭）时只写日志，绝不让你的工作流失败。
- **提示音不受勿扰/专注助手影响**：声音由脚本进程直接播放（`System.Media.SystemSounds`），不走通知管道，即便横幅被勿扰吞掉，你也能听见。

## 手工方式（不靠 AI 也行）

```powershell
# 1. 拷脚本到目标项目的 .agent-handoff/
# 2. 把提示词里的占位符换成你项目的实际值，写成 AGENTS.md
# 3. 装 Stop 钩子：
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/install-hooks.ps1 -ProjectRoot "D:\你的项目"
# 4. 建 handoff/ 两个文件（拷 templates/）
# 5. 弹一条测试通知：
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/notify.ps1 -Agent Claude -Status done
```

## 目录结构

```text
├─ README.md               # 本文件
├─ BOOTSTRAP.md            # 可复制的一键部署提示词
├─ VERSION                 # 语义化版本
├─ templates/              # 部署到目标项目的模板
│  ├─ AGENTS.md            # 契约（含占位符）
│  ├─ to-codex.md          # 计划信箱
│  └─ from-codex.md        # 回复信箱
├─ scripts/
│  ├─ notify.ps1           # 弹通知（-Agent Claude|Codex -Status done|waiting）
│  ├─ notify-config.sample.json   # 文案配置样本，部署时改名为 .agent-handoff/notify-config.json 才生效
│  └─ install-hooks.ps1    # 合并 Claude Stop 钩子（备份+幂等，-DryRun 预览）
├─ docs/
│  ├─ design.md            # 设计文档
│  └─ protocol.md          # 信箱流程 / 两道验收 / 对抗性复验
└─ tools/                  # 自测脚本（本仓库自己用）
```

## 平台

Windows 优先（通知靠 WinRT toast，只在 Windows PowerShell 5.1 可用）。非 Windows 上脚本降级：不弹窗、写日志，不报错。
