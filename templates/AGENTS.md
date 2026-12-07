# AGENTS.md — {{PROJECT_NAME}} 双 AI 协作契约

本文件是自动化编码代理（Codex 等）在本仓库工作的**唯一契约**。动手前必须读完。与任务描述冲突时，以本文件的安全边界为准。

> 本文件由 `vscode-claude-codex-handoff` 工具包生成。带 `TODO(请人工确认)` 的段落需人工核对后删除该标记。

## 这是什么项目

{{PROJECT_NAME}}。仓库根：`{{PROJECT_ROOT}}`。

## 运行环境

- 运行时：{{RUNTIME}}
- 构建：`{{BUILD_CMD}}`
- 测试：`{{TEST_CMD}}`

## 安全边界（硬性，违反即回退）

{{SAFETY_BOUNDARIES}}

## 允许运行的东西

```bash
{{TEST_CMD}}
```

判断标准：**这条命令会不会产生不可逆的副作用或触碰真实硬件/生产数据？** 会，就不要擅自跑，先停下问人。

## 允许修改

{{ALLOWED_PATHS}}

`{{HANDOFF_DIR}}/from-codex.md` 是**常驻允许写入项**，只用于写执行结果，不借它夹带代码改动。

## 编码约定

- 注释与文档跟随项目既有语言；标识符用英文
- 不要整文件重排，改动保持最小
- 不要新增第三方依赖

## 完成定义

一项任务算完成，必须同时满足：

1. `{{TEST_CMD}}` 全部通过
2. 没有触碰真实硬件/生产数据，没有改敏感配置
3. 改动范围与任务里「允许修改」一致，没有夹带
4. 报告里写清：改了哪些文件、加了哪些测试、跑了什么命令、输出是什么

**做不到就停下来说明卡在哪，不要用猜测填补。**

## 两道验收

1. **Codex 自测**：完成前自己跑一遍 `{{TEST_CMD}}`，把关键输出贴进 `{{HANDOFF_DIR}}/from-codex.md`。
2. **Claude Code 独立复验**：重新跑同样的命令，对照预期。**只有这一步通过，任务才算真正完成。**

## 交接文件流程

| 文件 | 谁写 | 谁读 |
| --- | --- | --- |
| `{{HANDOFF_DIR}}/to-codex.md` | Claude Code | **Codex** |
| `{{HANDOFF_DIR}}/from-codex.md` | **Codex** | Claude Code |

Codex 的执行规则：

1. 先读 `{{HANDOFF_DIR}}/to-codex.md` 的「当前任务」小节，再读它列出的必读文件
2. 只实现「允许修改」列出的文件；需要改别的先停下
3. 任务里写「待确认」的点，停下来问，不要自行决定
4. 完成后按「验收」自测，把输出贴进 `{{HANDOFF_DIR}}/from-codex.md`
5. **不要修改 `{{HANDOFF_DIR}}/to-codex.md`**，那是 Claude Code 的写入区
6. 没有当前任务时不要自作主张找活干，直接说明「无待办任务」

### 所有回复必须写入文件，不进聊天

| 场景 | 写到哪 | 聊天里说什么 |
| --- | --- | --- |
| 确认理解契约 | `from-codex.md` 的 `## 契约确认` | "已写入 from-codex.md" |
| 任务完成 | `from-codex.md` 的 `## NN-<slug>` | "任务 NN 已写入 from-codex.md" |
| 卡住 / 需要提问 | `from-codex.md` 的对应小节 | "已写入 from-codex.md，需要回答" |
| 拒绝执行 | `from-codex.md` 的对应小节 | "已写入 from-codex.md" |

**不要在聊天窗口展开内容、复述结论或贴命令输出。**

### 写完回复后必须弹通知

每次把回复写进 `{{HANDOFF_DIR}}/from-codex.md` 之后，**必须**运行一次通知脚本（这是回复动作的一部分）：

```bash
powershell -NoProfile -ExecutionPolicy Bypass -File "{{PROJECT_ROOT}}\.agent-handoff\notify.ps1" -Agent Codex -Status <done|waiting>
```

- 任务完成 / 契约确认 → `-Status done`；卡住 / 需要人回答 → `-Status waiting`。
- **路径必须用反斜杠 `\`，不要用正斜杠 `/`**：cmd.exe 执行正斜杠路径会报"语法不正确"并静默失败，通知就发不出来。
- 脚本恒退出 0，报错也不影响你的任务。

- 任务完成 / 契约确认 → `-Status done`
- 卡住 / 需要人回答 → `-Status waiting`

## 协作分工

| 角色 | 职责 |
| --- | --- |
| Claude Code | 读代码、定契约、写 `to-codex.md`、审 diff、跑验收、写实验记录 |
| Codex | 按任务实现、写测试、机械性重构、把结果写进 `from-codex.md` |
| 人类 | 决策、在两个 CLI 之间转交、现场监护 |

两个代理**不要同时改同一批文件**。改之前先 `git status` 确认工作区干净；改完由 Claude Code 提交。
