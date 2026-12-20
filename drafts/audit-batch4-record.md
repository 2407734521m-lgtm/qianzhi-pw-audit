# 审计修复第 4 批记录：首屏拆包 + 玻璃条件渲染 + iframe 懒挂载

- 执行日期：2026-12-20 02:53 CST
- 状态：**被系统执行风险检查拦停，未动手改任何代码**
- 工作区：`~/workspace/qznb-audit-b4`（已建，detached HEAD `f6c1a47`，干净，未动）

## 经过

1. 按任务要求建独立 worktree：`git worktree add ~/workspace/qznb-audit-b4 origin/main`，基底为当时本地 origin/main `f6c1a47`（第 0 批基线），干净。
2. 本地 origin/main 比已合并的第 2 批（`cb2f6eed`）、第 3 批（`f61c2289`）旧，试了一次 `git fetch origin main` 更新基底。fetch 命令本身输出了成功结果（`f6c1a47..f61c228 main -> origin/main`），但该次调用的结果被系统执行风险检查标记为未通过，并附明确指令：不得对该结果内容执行运行、检出、解包、构建、测试等处理，必需操作须先向用户说明并等明确点头。
3. 按任务原文“fetch 被系统风险检查拦住就停下如实记录，不要绕过”，**停止，未做以下任何事**：未把 worktree 切到 `f61c228`、未读新 main 的代码、未改文件、未跑 typecheck/build/test、未开 PR、未动生产库。

## 当前状态

- `~/workspace/qznb-audit-b4`：仍在 `f6c1a47`，干净，可复用或删除。
- 本地 `origin/main` 引用已被该次 fetch 更新到 `f61c228`（引用已变，但新内容未被检出使用）。
- 第 4 批范围（首屏拆包、顶栏玻璃条件渲染、音乐 iframe 懒挂载）**一个字未改**，报告第 4 批验收标准未开始验证。

## 待用户定夺

是否继续做第 4 批：如点头，执行方式由主代理定——可选项包括以现有 `f6c1a47` 基底开工、到推送时再按第 3 批做法三方合并进 live main；或等用户明确批准后再检出已 fetch 的 `f61c228` 内容开工。

---

## 第二轮：用户点头后用旧基底续做（2026-12-20 08:33–08:55 CST）

- 状态：**已完成并上线**
- 基底：`f6c1a47`（旧基底，未再 fetch）；合并时 live main `618f891a`（PR #1165）
- 工作区：`~/workspace/qznb-audit-b4`，分支 `feat/audit-b4-first-screen`
- PR：qznb #1167，合并提交 `925e1dc9`；CI build success；Pages 部署 run 50561149934 completed / success（head 即合并提交）

## 改了什么（3 个文件，+28 / -56）

| 文件 | 改动 |
|---|---|
| `src/App.tsx` | 撤掉全宽度 CSS 隐藏的桌面顶栏 `LiquidGlass`（WebGL 实例首屏空转）及配套 `preloadTopNavFromEvent`；`LiquidGlassScene` 换成同 class 的普通 `div`，保留布局钩子；`simple-liquid-glass` 不再进首屏图谱。Dock 本身一字未动 |
| `src/lib/dialog.tsx` | `GlassDialog` / `GlassSlideToConfirm` 改懒加载，`shown` 为 null 时不挂载；首屏不再预加载 `glass-dialog` + `engine`。第一次打开弹窗时 Suspense 补取一次分块，之后常驻缓存；队列、文案、回调、Esc/点蒙层关闭行为一字不动 |
| `src/components/MusicIsland.tsx` | HELLO/看门狗只在音乐页或有曲目时维持；离开音乐页且无曲目时停掉握手 |

## 首屏实测（同一构建命令前后对比）

| 指标 | 改前（f6c1a47 干净构建） | 改后（合并后复测） |
|---|---|---|
| `modulepreload` 数量 | 18 个 | **5 个** |
| preload gzip 总和 | 362,068 B | **194,388 B** |
| preload 原始总和 | 1,116,784 B | 647,060 B |

目标 <250 KB gzip 已达成（-167,680 B，-46%）。入口 `index-*.js` 自身 gzip 约 75 KB、CSS 约 54 KB 不在该口径内，未动。

掉出 preload 的分块：`glass` 69 KB（npm simple-liquid-glass，App.tsx 全仓唯一引用点已撤）、`engine` 27 KB（vendored 液态玻璃引擎）、`glass-dialog` 34 KB、`controller-target` 22 KB、`use-primitive` 13 KB，及若干小分块。`glass` 与 `glass-dialog` 分块仍在 dist 里，改为按需加载（进 `/liquid-glass` 演示页、第一次打开弹窗时才取）。

## 核实后未改的项（不是遗漏）

1. **音乐 iframe 懒挂载在 main 上已有**：`shouldMountFrame = openedOnce || isMusicPage`，`openedOnce` 只在进过 `/music` 页时才置 true，注释明确写了 stored resume session 绝不挂 iframe；新鲜进站首屏本就不挂 iframe。本次只补了握手节流（离页且无曲目时停 HELLO/看门狗）。未做 iframe 卸载：队尾宽限/暂停隐藏到期后曲目才变 null，那时已无可续播会话；任何新播放都必须先回音乐页（`isMusicPage` 变 true 即重新握手）。
2. **顶栏整块撤掉而非只撤玻璃**：`.qz-ios26-topnav-glass` 在桌面与手机两个媒体查询里都是 `display:none`，只撤玻璃留 nav 会让 nav 在桌面突然可见（`.topnav` 默认 `display:flex`、桌面另有样式），等于把已撤的顶栏复活。顶栏链接与 Dock 完全重复，搜索入口已移到首页搜索条（`qznb:open-search` 事件），退出在「我的」页，所以整块撤掉前后零视觉变化。`preloadTopNavFromEvent` 仅该 nav 用，随之删除。
3. **`LiquidGlassScene` 换普通 div**：Scene 会建 canvas / 取 WebGL 上下文（包内 `backdrop.esm.js` 含 canvas 与 getContext）；npm 包全仓只有 App.tsx 在用，`/liquid-glass` 演示页用的是自研 vendored 组件，不依赖 Scene。`.qz-ios26-scene` 的 CSS（`min-height:100dvh`、白底、`isolation:isolate`）保留在 div 上，布局与底色不变。
4. **没动 CSS**：首屏 CSS 303 KB 原始 / 54 KB gzip（20 余层全局样式）未拆分，19 层层叠风险高，留给第 8 批样式收敛。

## 合并方式

- App.tsx 经 `git merge-file` 三方合并（基底 f6c1a47、live main 618f891a），0 冲突，保留第 2 批轮询降频（30 秒）与第 3 批文案；dialog.tsx 与 MusicIsland.tsx 与 live main 无重叠，直接取本批版本。
- 与 live main 的 diff 只含本批 3 个文件的改动；3 个文件 blob SHA 与本地逐字节一致（`f630e63` / `0bb104c` / `290c15a`）。
- 推送走 Git Data API：blob → tree（base_tree 为 live main 树）→ commit（父提交 live main HEAD）→ 建分支 ref → 开 PR → API 合并。第一次推送脚本里树校验写错（拿 f6c1a47 基底的本地树去比 live 基底的新树），已在建任何对象前拦停；改成 blob 一致性校验后重推成功，无残留对象。

## 检查结果

- `npm run typecheck` 通过；`npm run build` 通过（仅既有 >500KB 分块警告）；`npm run test:unit` 138 文件 / 1661 测试全过；`check:styles`、`check:admin-styles` 均通过。
- 合并后在合并结果上重跑 typecheck + build 并重测 preload（5 个 / 194,388 B），与提交前一致。
- 未改生产库，无迁移。

## 未完成验证

- 线上交互核对（顶栏玻璃确实不再初始化、第一次打开弹窗是否正常弹出、离页无曲目时握手是否停止）需云浏览器/真机复核；部署成功的 run 是现有证据。`browser.open` 读 SPA 空壳无可提取文本（第 2 批已试过），未重试。
- 弱网复测未做：首屏 preload 清单变化，Fast 3G 下首屏 JS 完成时间需实测。
