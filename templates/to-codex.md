# 任务交接（Claude Code → Codex）

> **Codex 读这个文件。** 只执行「当前任务」小节；不要改这个文件。
>
> **你的所有回复都写进 `handoff/from-codex.md`，聊天窗口里只说一句「已写入 from-codex.md」。**
> 确认理解、提问、卡住、任务结果，一律如此。不要在聊天里展开内容。

## 状态

| 字段 | 值 |
| --- | --- |
| 当前任务编号 | 无 |
| 状态 | 空闲 |
| 更新日期 | TODO(请人工确认) |

---

## 当前任务

（无）

## 通信协议（双方共同遵守）

**所有内容都写进文件，聊天窗口只做转交。**

| 方向 | 写入文件 | 聊天窗口 |
| --- | --- | --- |
| Claude Code → Codex | `handoff/to-codex.md` | 人类对 Codex 说「读文件」 |
| Codex → Claude Code | `handoff/from-codex.md` | 人类对 Claude Code 说「读文件」 |

聊天窗口里**不复制文件内容、不复述结论、不贴命令输出**。

## 任务编号规则

`NN-<slug>`，NN 从 01 递增，slug 用英文短横线连接，例如 `01-startup-hold-fix`。
