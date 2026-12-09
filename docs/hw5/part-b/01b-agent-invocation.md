# 審查怎麼跑的（附錄 B 用）

- 日期：2026-12-09
- 審查者：Claude Opus 5.5（`claude-opus-5-5`），以 Claude Code 的獨立 subagent（general-purpose）執行。它只看得到下面這段指示和 `01-prompt.md`，沒有看過組內討論或我們預期的答案，也不能改任何檔案。
- 素材：
  - SDS（Google 文件 SDS_group-waterfall_v0.4，2026-12-09 讀取）第 2 章元件表、第 3 章設計決策、4.2、4.3
  - `docs/uml/class-colonist-control.md`（main @ 5014aaa；SDS 4.1 仍在撰寫，以類別圖為準）
  - `docs/uml/class-station-crisis.md`（PR #9 @ bfd0185）
- 個資處理：組員姓名改成 member A／member B；沒有密碼、API key、token。
- 沒有程式碼：本組是 waterfall 流程，審查時只有設計文件。

## 交給 agent 的確切指示（原文）

```text
Your entire task is in the file <working-dir>/01-prompt.md (same content as docs/hw5/part-b/01-prompt.md) (about 63 KB; it contains the instructions, the module list, the design text and the class diagrams). Read the WHOLE file with the Read tool (use allow_large, or read it in parts until the end) and then answer exactly as it asks. Do not read, search or modify any other file, and do not run any commands besides reading that file. Your final message must be the complete review in Markdown and nothing else (no preamble about what you read).
```

`01-prompt.md` 是完整 prompt，`02-agent-output.md` 是 agent 的完整輸出，皆未修改。
