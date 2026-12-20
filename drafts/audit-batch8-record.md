# 审计修复第 8 批记录：P2 样式收敛（样式冻结 + Chat.polish 拆分 + 深海块删除 + 青绿统一）

- 执行日期：2026-12-20 09:33–10:00 CST
- 工作区：`~/workspace/qznb-audit-b8`，分支 `feat/audit-b8-style-convergence`，本地提交 `1cbefdd7`，
  基底本地 `origin/main` `f61c228`（未 fetch）。
- PR：qznb #1173，API 提交 `f7619a69`（后补一提交 `e0cfa52b` 改冻结上限），CI build success，
  合并提交 `17e27bd9`；Pages 部署 run 50567324560 completed / success（head 即合并提交）；
  音乐站部署 run 50567324652 同样 success。
- 备份分支：`backup/audit-b8-pre-style-convergence`（删深海块与 cleanup 前建，见回滚）。
- 未改生产库，无迁移，未改 Dock，未动旧后台去留。

## 动手前只读复核（每项先核实，假阳性不改）

| 项 | 基底实测 | 结论 |
|---|---|---|
| 深海块 D-UI-01 | `styles.css:386–522` 深海军蓝整段仍在；但逐条核对：`.page .hero` / `.card` / `.mcard` / `.tl-item` / `button.pri` / `button.ghost` / `input:focus` 的深色声明全被后加载层盖掉（`styles.css:548` 白底锁定、`styles-quiet-premium.css`）；唯一还生效的是 cleanup 文件里的搜索框浅色 | 仍成立，按“删块 + 浅色值并入基底 + 删 cleanup”做，不是只删块 |
| cleanup | `styles-light-cleanup.css` 66 行；探针实测其 hero 段也是死的（quiet-premium 已盖掉），只剩搜索框段还生效 | 随深海块一起删，搜索框浅色值并入 `styles.css` |
| 青绿 D-UI-02 | 审计说的 `App.tsx:1681,1727` 已移到 2113/2128（位置分享弹窗主按钮）；另有 `MeContent.tsx:368` 图标徽章、`MeGrowth.tsx:183,199,213` 数字/徽章；审计说的后台两弹窗 `#188b94/#157c86` 在基底上已不存在 | 仍成立，主站 3 处全改；后台两按钮已不存在不改 |
| Chat.polish D-UI-06 | 单文件 7529 行、2084 处 `!important`（审计称 4360 行/1009 处是旧口径）；`main.tsx` 与 `Admin.tsx` 的“最后加载”注释仍在 | 仍成立，拆成 8 个分块 |
| `!important` 总数 | src CSS 实测 6991 处（与第 0 批一致） | 冻结上限按合入后实测定（见下） |

## 改了什么（本地提交 `1cbefdd7`，+105 / -7703 已追踪行，另 8 个新文件）

### 1. 深海块删除 + cleanup 删除（`src/styles.css`、`src/styles-light-cleanup.css`、`src/main.tsx`）
- `styles.css:386–522` 深海块替换为浅色块：只保留仍生效的布局项（hero padding/margin、mcard 布局、`.err`、`:focus-visible`、520px 与 reduced-motion 媒体查询）；搜索框浅色值（白底 `#e2e8f0` 边、`rgba(255,255,255,.94)` 底、占位 `#8a94a3`）从 cleanup 并入此处，`color-scheme: light` 锁定一并移入；input 的 `border:0!important` / `background:transparent!important` 两处是承重的（要压住 `:548` 的 input 通用规则），保留并在注释里写明。
- 删掉的深色声明全部是当时已输给后加载层的（探针证实），删后无视觉变化。
- `styles-light-cleanup.css` 删除，`main.tsx` 里的 import 与注释一并删除。
- **唯一有意改动**：`.page .tl-year` 原是 `#b9ccff` 浅蓝字，在白底上几乎看不见，改为 `var(--qz-muted)`（次要文字色）。

### 2. Chat.polish 拆分（`src/pages/Chat.tsx` + 8 个新文件）
| 分块 | 原行 | 行数 |
|---|---|---|
| `Chat.polish.core.css` | 1–518 | 518 |
| `Chat.polish.bubbles.css` | 519–1174 | 656 |
| `Chat.polish.composer.css` | 1175–2422 | 1248 |
| `Chat.polish.media.css` | 2423–3350 | 928 |
| `Chat.polish.wallpaper.css` | 3351–4797 | 1447 |
| `Chat.polish.sync.css` | 4798–5492 | 695 |
| `Chat.polish.refine.css` | 5493–6372 | 880 |
| `Chat.polish.tail.css` | 6373–7529 | 1157 |
- 切分点全部落在段注释边界；8 个分块逐个与原文件逐字节核对无误（`Chat.tsx` 里按原顺序引用）。
- `Chat.tsx:697` 与 `:4070` 两处注释里的文件名同步改成新分块名。

### 3. 青绿统一（`src/App.tsx`、`src/pages/MeContent.tsx`、`src/pages/MeGrowth.tsx`）
- 位置分享弹窗整套青绿主题改冷中性：两处主按钮改暖橙渐变 `linear-gradient(135deg,#de8f3e,#bf671f)`（与站内弹窗主按钮一致）；徽章/标题/说明文字改 `#526b8c` / `#202733` / `#737d8b` / `#eef2f7` 等现行 token；共 29 + 8 处替换（含第一轮漏掉的 8 处 `1px solid #hex` 写法边框，第二轮补上）。
- `MeContent` 章节图标徽章 `#eaf4f5/#176477` → `#eef2f7/#526b8c`；`MeGrowth` 贡献数字、徽章、进度环 `#176477` → `#526b8c`，徽章底色改 `#f6f7f9`，标签色改 `var(--mut)`。
- 未改：森林主题色板（`MyProfile.tsx:34`、`styles.css:235`，用户可选主题）；旧后台超时按钮 `styles-admin-unified.css:48` 的 `#176477`（旧后台视觉，第 10 批归属，留现状）。

### 4. 样式冻结（`scripts/check-style-contracts.mjs`）
- 新增 `!important` 冻结：递归统计 src 下全部 CSS，上限 **6982** 处；另断言深海值与 cleanup 引用不得回潮、8 个聊天分块必须按顺序引用。
- 上限定法教训：第一版按基底数 6970（6991−21）写，CI 在合入树上失败——live main 在此期间另有合入加了 12 处（`liquid-glass-utils.css`），合入后实测为 6982。已改成 6982 并补提交 `e0cfa52b`，CI 重跑通过。以后冻结上限必须按合入后实测定，不能只按基底算。

## 验证

- `typecheck` 通过；`build` 通过（15.84s）；`check:styles`、`check:admin-styles` 通过；
  `test:unit` **139 文件 / 1662 测试全过**。
- **Chat 拆分零差异**：构建产物 Chat CSS 与拆分前逐字节一致（md5 `a16f0d7f9ec526b299b8fc1fcc8fbf4d`，文件名哈希也不变）。
- **深海块 + cleanup 删除探针核对**（无头 Chromium，构建产物 CSS + 代表性标记，前后计算样式对比）：
  前后一致：hero、搜索框背景/边框/阴影、卡片、成员卡、成员卡描述（`#738994` 不变）、徽章、时间线条目、主/次按钮、错误提示、聚焦态。
  仅 5 处差异，全部是预期内的：`.page .tl-year` `#b9ccff` → `#737d8b`（有意修掉）；输入框文字 `#1c2733` → `#202124`、边框 `#dfe3ea` → `#d9dee5`（同系灰，出自幸存规则）。前后截图目视一致，只剩年份标签由几乎看不见变可读。
- 推送走 Git Data API：除 `App.tsx` 外其余文件 live blob 与基底逐字节一致、无重叠；
  `App.tsx` live 已动（三批合入），`git merge-file` 三方合并 exit 0、零冲突；两个删除文件 live 仍是基底 blob，安全删除；8 个新文件在 live 上不存在；blob SHA 与本地 `git hash-object` 一致；提交父提交即合并时 live main HEAD `181747f7`。
- CI 插曲：第一轮 `check:styles` 失败（见上“上限按合入后实测定”），改上限后重跑 success 才合并。

## 未改与未完成验证

- 未改：森林主题、旧后台超时按钮青绿、旧后台去留。
- 线上逐页截图比对只做了探针页（代表性标记），未做全站逐页；聊天页拆分后真机核对、GPS 弹窗 / 我的页青绿改色后真机观感、弱网复测未做，需云浏览器/真机复核；部署成功的 run 是现有证据。`browser.open` 读 SPA 空壳无可提取文本（第 2 批已试过），未重试。
- 执行过程备注：拆分脚本第一次因行数断言（7530 含末尾空行）失败后、后半段 `git rm` 仍跑掉，一度误删原文件，已从 HEAD 恢复并逐块精确核对无误；教训：破坏性命令必须与前置检查用 `&&` 链起来，失败即停。

## 回滚

- 恢复备份分支 `backup/audit-b8-pre-style-convergence`（删块前状态），或逐项恢复：深海块与 cleanup 从该分支取回；Chat 8 分块删掉、恢复单文件并改回 `Chat.tsx` 的 import；青绿改色按本记录反向替换；冻结上限随脚本一起回滚。
