# BOOTSTRAP — 一键部署提示词

把下面代码块里的**整段**复制，粘给在你项目里打开的 Claude Code。它会全自动完成部署，并在最后交给你「发给 Codex 的提示词」。

## 可复制提示词

```text
我在 VS Code 里打开了当前项目，想用 vscode-claude-codex-handoff 工具包把「Claude Code 出计划 + Codex 出实现」的双 AI 协作装好。请你按下面步骤全自动完成，任何一步没把握就停下问我，不要擅自改我已有的配置：

1. 取工具包：git clone --depth 1 --branch v1.0.0 https://github.com/shenmingganlin/vscode-claude-codex-handoff.git 到临时目录（例如 %TEMP%\\vscode-claude-codex-handoff）。
2. 读懂本项目：读 CLAUDE.md、README、构建/测试入口，确认运行时、构建命令、测试命令、以及哪些操作有不可逆副作用或碰真实硬件/生产数据。
3. 生成项目专属契约：用工具包 templates/AGENTS.md 填好占位符（{{PROJECT_NAME}} {{PROJECT_ROOT}} {{RUNTIME}} {{BUILD_CMD}} {{TEST_CMD}} {{SAFETY_BOUNDARIES}} {{ALLOWED_PATHS}} {{HANDOFF_DIR}}）写成项目根的 AGENTS.md；若已有 AGENTS.md 就【不覆盖】，把建议的差异给我看再问。
4. 装通知：把 scripts/notify.ps1、VERSION 拷到本项目 .agent-handoff/；**把 scripts/sounds/ 整个目录拷到 .agent-handoff/sounds/**（四个提示音，缺了就只有弹窗没声音）；把 scripts/notify-config.sample.json 复制为 .agent-handoff/notify-config.json（改名，脚本只读这个名字，改了才会生效）。
5. 接钩子：先运行 scripts/install-hooks.ps1 -ProjectRoot 当前项目根 -DryRun 把将追加的 Stop 条目给我看；我确认后再去掉 -DryRun 正式合并（它会先备份）。我已有的其它钩子必须原样保留。
6. 建信箱：用 templates/to-codex.md、templates/from-codex.md 生成 handoff/ 两个文件（状态=空闲）。
7. 冒烟：弹一条测试通知（notify.ps1 -Agent Claude -Status done）；若有快速且安全的测试命令，跑一次确认基线是绿的，否则跳过并说明原因。
8. 交付：打印（a）部署完成检查清单，（b）【发给 Codex 的提示词】，（c）怎么验证装好了。
9. 验收（邮箱往返）：等我把 Codex 写回的「## 契约确认」读给你听，你核对内容合格后，才算部署真正完成。

约束：先备份、只增量、幂等、可重复跑；绝不覆盖我已有的 AGENTS.md / settings.json / 信箱；通知失败不能让上游失败。
```

## 它会做哪些步（部署清单）

1. **取工具包** — clone 固定 tag，可复现。
2. **读懂项目** — 识别环境、构建、测试、危险操作。
3. **生成契约** — 填 `AGENTS.md` 模板；已存在则不覆盖、给 diff。
4. **装通知** — 拷 `notify.ps1`、`sounds/`（四个提示音）、`notify-config.json` 进 `.agent-handoff/`。
5. **接钩子** — 用 `install-hooks.ps1` 合并 Claude `Stop` 钩子：备份 + diff + 幂等。
6. **建信箱** — `handoff/to-codex.md` + `handoff/from-codex.md`。
7. **冒烟** — 弹一条测试通知；条件允许跑一次基线测试。
8. **交付** — 检查清单 + 给 Codex 的提示词 + 验证方法。
9. **验收** — Codex 写回「## 契约确认」，Claude 核对通过。

## 怎么验证装好了

- [ ] `.agent-handoff/notify.ps1`、`VERSION` 存在，版本正确
- [ ] 弹出了一条测试通知
- [ ] `handoff/to-codex.md`、`handoff/from-codex.md` 存在
- [ ] `AGENTS.md` 的环境/构建/测试/安全边界与实际项目相符
- [ ] `.claude/settings.json` 有 Stop→notify 钩子，其它钩子原样（看过 diff）
- [ ] Codex 已写 `## 契约确认`，Claude 已核对通过

## 装好之后发给 Codex 的提示词（模板）

Claude 会在部署最后给你一段定制的。通用版如下：

```text
读本项目根的 AGENTS.md，再读 handoff/to-codex.md 的「当前任务」小节。
确认理解契约后，把「## 契约确认」写进 handoff/from-codex.md，
然后运行 .agent-handoff/notify.ps1 -Agent Codex -Status done。
之后等待任务，不要自作主张找活干。
```
