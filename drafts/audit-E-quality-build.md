# E 线审计报告：代码质量、架构与构建验证

- 审计时间：2026-12-20 01:46–02:00 CST
- 审计方式：只读。未改任何代码、未删文件、未跑迁移、未写生产库、未提交。
- 构建前已 `ps` 检查：无其他全量构建在跑（仅一个 `vite preview` 与 `probe17.mjs` 进程），遂顺序执行，未并行挤占 CPU。

## 0. 测量基线（先读这一节，否则下面数字会被误读）

| 仓库 | 测量时状态 |
|---|---|
| qznb | 分支 `feat/feed-video-gif-support`，HEAD `ae3b0af`（feat(feed): support animated GIFs and videos in posts），24 处未提交改动（含 `src/pages/Admin.tsx`、`Home.tsx`、`Login.tsx` 等 13 个修改文件） |
| qznb | **HEAD 落后 `origin/main` 135 个提交、超前 29 个提交**。`origin/main` 最新为 `f6c1a47`（PR #1156）。迁移文件：本分支 127 个，`origin/main` 211 个，**84 个迁移只在 main 上**（2026-11-21 至 2026-12-20，含 `20261220010000_native_app_rollback_step_down.sql` 等） |
| qznb-admin | 分支 `main`，HEAD `f3aaf58`（PR #318），42 处未提交改动（含删除 `src/views/dashboard/console/modules/about-project.vue`、`src/views/template/chat/index.vue`，新增整个未追踪目录 `src/views/admin/`） |
| 结论 | **以下所有实测结果只对“当前工作区状态”成立，不代表 `origin/main`**。凡标注“缺失”的新功能/RPC/表/测试，先看是不是分支落后造成的（§5 有逐项区分） |

旧审计结论已读：`AUDIT_PHASE_1~4.md`（基线 2026-11-21）。其中第 4 阶段已确认的后台入口死链、RPC 漂移等问题，本线只在代码质量层面复核，不重复展开功能结论。

---

## 1. 构建 / 类型 / 测试实测结果

### 1.1 qznb（主站）

| 检查 | 命令 | 结果 | 耗时 |
|---|---|---|---|
| 类型检查 | `npm run typecheck`（`tsc --noEmit`） | ✅ 通过，0 个 `error TS` | 9.5 s |
| 构建 | `npm run build`（`vite build`，Vite 8 / Rolldown） | ✅ 通过，`✓ built in 4.61s`，无 error/warning | 5.4 s |
| 单元测试 | `npm run test:unit`（`vitest run`） | ✅ **45 个文件、329 个测试全部通过**，0 失败 | 20.5 s（测试本身 19.31 s） |
| 样式契约 | `npm run check:styles` | ✅ 通过 | ~1 s |
| 后台样式契约 | `npm run check:admin-styles` | ✅ 通过 | ~1 s |

构建产物（`dist/`，gitignored，本次构建重写）：共 125 个 asset、36 MB。最大分块：

| 分块 | 大小 | gzip |
|---|---|---|
| `Admin-*.js`（旧后台整包） | 363.65 kB | 99.00 kB |
| `react-vendor-*.js` | 249.86 kB | 79.34 kB |
| `supabase-*.js` | 216.00 kB | 55.68 kB |
| `glass-*.js`（液态玻璃引擎） | 206.31 kB | 69.34 kB |
| `Chat-*.js` | 176.37 kB | 51.83 kB |
| `motion-*.js` | 171.15 kB | 58.01 kB |
| `App-*.js` | 149.12 kB | 45.64 kB |
| `index-*.js` | 115.51 kB | 34.31 kB |
| CSS 最大：`Admin-*.css` 208 kB、`index-*.css` 160 kB、`Chat-*.css` 108 kB |

注意：`Admin-*.js` 363 kB 是单页最大分块，但旧后台与主站同属一个 Vite 构建；新后台（qznb-admin）已独立部署，旧后台分块仍随主站构建下发（是否应拆出，见 §6）。

### 1.2 qznb-admin（新后台）

| 检查 | 命令 | 结果 | 耗时 |
|---|---|---|---|
| 构建（含类型检查） | `npm run build`（`vue-tsc --noEmit && vite build`） | ❌ **失败，exit 2**，卡在 `vue-tsc`，`vite build` 未执行 | 55.8 s |

唯一错误（完整日志 `/tmp/auditE-admin-build.log`）：

```
src/views/admin/accounts/index.vue(609,41): error TS2307: Cannot find module '@/utils/pinyinInitials' or its corresponding type declarations.
```

根因链（已逐项核实）：

- `src/views/admin/accounts/index.vue:608-609`（未追踪的新文件，wo55-386 拼音首字母搜索）：
  `// wo55-386 拼音首字母搜索：轻量首字母表（见 src/utils/pinyinInitials.ts）。`
  `import { matchesPinyinInitials } from '@/utils/pinyinInitials'`
- `src/utils/pinyinInitials.ts` 在磁盘上不存在，`git ls-files` 无此文件，`HEAD` 里也不存在。
- 该文件历史上存在过：`git log --all -- src/utils/pinyinInitials.ts` 命中 `d8e33ca`（wo55 第 3 批）与 `b4de7e3`（同步远程 main），后在某次同步中被删，而引用它的 `accounts/index.vue` 是未提交的新工作，两者没对上。
- 整个 `src/views/admin/` 目录都是未追踪（`??`）的新工作，因此**这是工作区 WIP 状态下的构建失败，不能直接断定 `origin/main` 的 HEAD 也构建失败**；干净 HEAD 是否通过未验证（按任务要求未做 checkout/stash）。

另：qznb-admin 没有单独的 `typecheck` 脚本（类型检查只在 `build` 里）；`lint`（eslint）存在，本次任务未要求，未跑。

### 1.3 测试数量差异说明（329 vs 记忆中的 1661）

本次实测 45 文件 / 329 测试，与 MEMORY 中 PR #1154 时“1661/1661 全过”不符。已核实原因：

- 磁盘上确实只有 45 个 `*.test.*` 文件；`vitest.config.ts` 的 `include` 是 `src/**/*.{test,spec}.ts(x)`，无遗漏。
- `origin/main` 上有 **138 个测试文件**（`git ls-tree -r origin/main -- src | grep -c '\.test\.'`）。
- PR #1149（`ba7d92b8`，加 `vitest.setup.ts` + 改 `GlobalSearch.test.tsx`）**不是当前 HEAD 的祖先**（`git merge-base --is-ancestor` 为否；HEAD 与该提交双向差 118/29 提交）。磁盘上 `vitest.setup.ts` 不存在、`GlobalSearch.test.tsx` 不存在、`vitest.config.ts` 无 `setupFiles`。
- 结论：1661 是 main 上的数字；本分支因落后 main，测试资产少了约 2/3。**不是测试被删，是分支陈旧。** 在 main 上重测前，329/329 通过不能外推为全站通过。

---

## 2. 代码规模

### 2.1 qznb

- `src/`：397 个文件；ts/tsx/css 合计 **91,082 行**（另有 86 个 CSS 文件共 29,370 行）。
- 最大文件 Top 20（行数）：

| # | 文件 | 行数 | 备注 |
|---|---|---|---|
| 1 | `src/pages/Chat.polish.css` | 4,360 | 单文件 CSS，`!important` 1,031 处（§3.3） |
| 2 | `src/lib/database.types.ts` | 3,542 | 生成类型，已陈旧（§5.3） |
| 3 | `src/pages/Chat.tsx` | 3,304 | 最大页面组件 |
| 4 | `src/lib/island/surface.tsx` | 2,354 | 灵动岛表面 |
| 5 | `src/lib/island/motion.ts` | 2,301 | 灵动岛动效 |
| 6 | `src/App.tsx` | 1,824 | 路由 + 全局状态 |
| 7 | `src/pages/ParticleFlower.tsx` | 1,671 | |
| 8 | `src/styles-particle-flower.css` | 1,516 | |
| 9 | `src/pages/Friends.tsx` | 1,397 | |
| 10 | `src/styles.css` | 1,355 | |
| 11 | `src/pages/Home.vibe.css` | 1,195 | |
| 12 | `src/styles-admin-reference-match.css` | 1,053 | 旧后台参考样式之一（共 18 个 `styles-admin-*.css`） |
| 13 | `src/styles-admin-reference-second.css` | 1,015 | 同上 |
| 14 | `src/components/AdminBroadcast.tsx` | 908 | |
| 15 | `src/components/PostList.tsx` | 878 | |
| 16 | `src/lib/call.tsx` | 866 | |
| 17 | `src/components/MusicIsland.css` | 814 | |
| 18 | `src/styles-ios26-liquid-glass.css` | 805 | |
| 19 | `src/components/liquid-glass-dock/LiquidGlassNav.tsx` | 768 | |

- 动态行为计数（`src/`）：`useEffect` 334 处、`setInterval`/`setTimeout` 124 处、`addEventListener` 146 处、Supabase Realtime `.channel(` 9 处、`supabase.rpc/from(` 调用点 467 处。
- 无字节级完全重复的源文件（md5 去重后无重复哈希）。

### 2.2 qznb-admin

- `src/`：417 个文件；ts/vue/css/scss 合计 **86,392 行**（含 `src/mock/json/chinaMap.json` 25,643 行 mock 数据，剔除后约 60,749 行）。
- 最大视图文件 Top：`src/views/admin/broadcast/index.vue` 2,687 行、`accounts/index.vue` 2,525 行、`opsStudio/index.vue` 2,490 行、`reviewCenter/index.vue` 2,228 行、`settings/index.vue` 1,477 行、`recruit/index.vue` 1,408 行、`notifications/index.vue` 1,381 行、`security/index.vue` 1,344 行。另有 35 个 `src/views/admin/*` 子目录。
- 路由模块除 `admin.ts` 外，还保留 Art Design Pro 模板的 `article.ts`、`examples.ts`、`template.ts`、`widgets.ts`、`help.ts`、`result.ts`、`exception.ts` 等（见 §3.7）。

### 2.3 music / radio（qznb 仓内子目录）

- `music/`：Folia 子模块 + `overlays`/`worker`/`scripts`/`vendor`；Folia 之外自有源码仅 9 个 ts/tsx/js 文件；**0 个测试文件**。
- `radio/`：116 个文件；测试 2 个（`tests/cookie-normalize.test.mjs`、`tests/worker-contract.test.mjs`，Node 原生测试）。

---

## 3. 技术债务清单

### 3.1 D-01（P1）：3 处 `void supabase.rpc(...)` 静默不执行——与 PR #885 同款 bug 仍在

背景：supabase-js 的 `rpc`/`from` 构建器是惰性 thenable，不 `await` / `.then` 就不发请求；`void` 前缀只丢弃返回值，不触发请求（AGENTS.md 已记此教训，PR #885 修过广播 view/dismiss）。本次全仓扫描确认仍有 3 处裸 `void` 调用（语句以 `});` 结束，无 `.then`/`.catch`）：

| 位置 | 调用 | 后果 |
|---|---|---|
| `src/components/BroadcastPopup.tsx:168` | `void supabase.rpc('record_broadcast_delivery_event', { p_event: 'view' })` | 广播“已看”事件永不落库 |
| `src/components/BroadcastPopup.tsx:190` | 同上，`p_event: 'dismiss'` | 广播“关闭”事件永不落库（与 PR #885 宣称修好的同一对事件） |
| `src/pages/Login.tsx:195` | `void supabase.rpc('record_auth_login_failure', { p_method, p_failure_class })` | 登录失败统计永不写入；第 4 阶段审计称“登录失败统计按分钟桶聚合”是服务端设计，前端根本没发 |

已核实**不是**同类问题的对照点（均带 `.then`，确实执行）：`src/App.tsx:398`（member_presence upsert，带 `.then(() => undefined, () => undefined)`，注释写明意图）、`src/components/PostList.tsx:429`（notifications insert，带 `.then(() => {})`）、`src/pages/Chat.tsx:568,708`（cleanup_expired_messages，带 `.then` 与错误打印）、`src/pages/Friends.tsx:614`（mark_conversation_read，在 `Promise.all` 内 await）、`src/components/PostList.tsx:315`（发帖 insert，经 `withRetry` await）。其余 `void supabase.removeChannel(...)` 共 9 处是真 Promise，无问题。

### 3.2 D-02（P1）：qznb-admin 构建红灯——引用已删除模块

见 §1.2。`src/views/admin/accounts/index.vue:609` 引用不存在的 `@/utils/pinyinInitials`，`vue-tsc` exit 2，`vite build` 未跑。修法是补文件或去引用（审计阶段不修）。另注意该文件所在的整个 `src/views/admin/` 均为未追踪 WIP，合并前需先让构建变绿。

### 3.3 D-03（P2）：`!important` 4,182 处，53 个 CSS 文件

- 总量：`grep -rn '!important' src --include='*.css'` 计 **4,182 处**，分布在 53 个文件。
- 最高文件：`src/pages/Chat.polish.css` 1,031 处、`src/styles-quiet-editorial-detail.css` 376 处、`src/styles-ios26-liquid-glass.css` 312 处、`src/styles-quiet-premium.css` 302 处、`src/styles-quiet-community-detail.css` 257 处、`src/pages/MeHub.polish.css` 185 处、`src/styles-admin-cinematic.css` 181 处、`src/styles.css` 180 处。
- 结构问题：86 个 CSS 文件、29,370 行；仅旧后台相关就有 18 个 `src/styles-admin-*.css`（`antd-pro` / `cinematic` / `contrast` / `ops` / `overview-mosaic` / `pages` / `paper` / `reference-glass` / `reference-match` / `reference-mobile` / `reference-motion` / `reference-polish` / `reference-second` / `scaffold` / `shadcn-shell` / `tokens` / `unified` / `wallpaper`），多层叠加靠 `!important` 抢优先级，属典型的“修复叠修复”债务。新样式再叠一层时极易误伤旧规则。
- qznb-admin 另有 `!important` 304 处（vue/scss/css）。

### 3.4 D-04（P2）：空 `catch` 约 55 处，静默吞错

Python 扫描（catch 块体为空或仅注释）命中约 55 处，主要分布：

- `src/App.tsx` 17 处（:286、:635、:662、:980、:1001、:1037、:1040、:1047、:1058、:1061、:1072、:1086、:1095、:1134、:1141、:1163、:1343），其中 :662 与 :1163 有中文注释说明意图（保留上次状态、防闪烁），其余 15 处无任何说明。
- `src/auth.tsx` 5 处（:29、:69、:74、:84、:97）——认证链路吞错。
- `src/pages/Login.tsx` 6 处（:99、:155、:181、:215、:217、:233）——登录链路吞错。
- `src/pages/Chat.tsx:1736`、`src/pages/ParticleFlower.tsx` 3 处、其余散见于 `main.tsx:203`、`ErrorBoundary.tsx:11`、`GlobalSearch.tsx:201`、`MeSettings.tsx:92,152`、`MyProfile.tsx:43`、`AdminWorkspace.tsx:216` 等。
- qznb-admin 空 catch 为 0（同口径扫描），相对干净。
- 影响：失败无日志、无上报、无用户反馈；与 D-01 叠加时，数据丢失类问题更难被发现。建议至少对 auth/login/chat 三条链路补 `console.error` 或埋点（部分已有注释说明保留旧状态的，可保留但应统一打点）。

### 3.5 D-05（P2）：`any` 泛滥——qznb 271 处 / 68 文件，admin 193 处

- qznb：`grep -E '\bany\b'`（ts/tsx，排除自动生成的 `database.types.ts`，该文件本身 0 处 `any`）计 **271 处**，分布在 68 个文件。例：`src/App.tsx:418` `(updateResult.data as any).app_version_code`、`src/components/PostList.tsx` 内 `(supabase as any).rpc('create_post_impression_poll', …)`。
- qznb-admin：193 处。
- 根因之一是 §5.3 的类型陈旧：新表/新 RPC 在 `database.types.ts` 里不存在时，开发者只能 `as any` 绕过。类型刷新后应能收敛一部分。

### 3.6 D-06（P2）：超大文件与超大分块

- `src/pages/Chat.tsx` 3,304 行、`src/App.tsx` 1,824 行、`src/pages/Friends.tsx` 1,397 行、`src/components/AdminBroadcast.tsx` 908 行、`src/components/PostList.tsx` 878 行、`src/lib/call.tsx` 866 行；灵动岛 `surface.tsx` 2,354 行 + `motion.ts` 2,301 行。
- qznb-admin 单视图 2,000+ 行 4 个（broadcast 2,687、accounts 2,525、opsStudio 2,490、reviewCenter 2,228）。
- 构建分块：旧后台 `Admin-*.js` 363 kB（gzip 99 kB）为全站最大单分块；`Chat.polish.css` 单文件 4,360 行。
- 风险：大文件内一次状态更新易牵连整页；Chat/App 这类文件改动回归面大。拆分应按功能切（消息列表/输入/通话/设置），不是机械按行数切。

### 3.7 D-07（P2）：5 个无人引用的死文件；admin 模板假页面仍在

qznb 死文件扫描（249 个 ts/tsx，排除测试与 `main.tsx`；按 basename 是否出现在任何 `import`/`from`/`import()` 中判定，已逐个 grep 复核，确认 0 引用）：

| 文件 | 备注 |
|---|---|
| `src/components/QianzhiIslandNavigationActivity.tsx` | 另有配套测试 `QianzhiIslandNavigationActivity.test.ts`（4 tests）仍在跑——测的是无人用的组件 |
| `src/components/fx/TiltCard.tsx` | |
| `src/components/liquid-glass-dock/index.ts` | barrel；`LiquidGlassNav.tsx` 仍被引用，唯独 barrel 无人 import |
| `src/lib/useAvatar.ts` | |
| `src/lib/island/index.ts` | barrel |

qznb-admin 的模板残留（Art Design Pro 自带演示页，未接入真实数据，含真实 TODO 注释）：

- `src/views/article/list/index.vue:135`、`src/views/article/publish/index.vue:156,234,264`、`src/views/auth/register/index.vue:205`：`// TODO: 替换为真实 API 调用`
- `src/views/dashboard/ecommerce/modules/banner.vue:63`、`transaction-list.vue:68`、`src/views/system/menu/index.vue:418`：同类 TODO
- 全仓 TODO/FIXME（qznb-admin，排除 todo-list/待办业务词）计 103 处；qznb 为 0 处（大小写不敏感扫描，命中均为 `todoCounts` 业务变量名，非标记）。
- 路由仍注册模板模块：`article.ts`、`examples.ts`、`template.ts`、`widgets.ts`、`help.ts`、`result.ts`、`exception.ts`。这些页面是否应随新后台上线、或下线，需产品定夺（审计阶段只列出，不删）。

### 3.8 D-08（P2）：`console.log` / 调试残留

- qznb：`console.(log|debug|warn)` 11 处，`debugger` 0 处。
- qznb-admin：`console.log` 76 处。建议上线前统一收敛到日志工具或删除（至少区分 `error` 与调试性 `log`）。

### 3.9 D-09（P3）：依赖版本——小版本落后为主，3 个大版本待评估

qznb（`npm outdated` 实测，15 个落后）：

| 依赖 | 当前 | 最新 | 说明 |
|---|---|---|---|
| `framer-motion` | 14.12.0 | **15.0.3** | 大版本 |
| `wavesurfer.js` | 7.12.12 | **8.1.2** | 大版本 |
| `simple-liquid-glass` | 5.7.3 | **6.0.0** | 大版本 |
| `vite` | 8.3.8 | 8.4.4 | 小版本 |
| `typescript` | 7.0.2 | 7.1.2 | 小版本；TS 7 为原生预览版（tsgo），类型检查行为与 TS 5 系有差异，升级前需回归 |
| `vitest` | 5.1.0 | 5.1.2 | 小版本 |
| `react-router-dom` | 7.18.5 | 7.18.8 | 小版本 |
| `@supabase/supabase-js` | 2.119.0 | 2.120.1 | 小版本（qznb-admin 已用 2.120.1，两仓不一致） |
| 其余 | — | — | `@tanstack/react-virtual`、`jsdom`、`playwright`、`@playwright/test`、`@vitejs/plugin-react`、`@types/react`、`@electric-sql/pglite` 均为小版本落后 |

构建隐患：`vite.config.ts` 用函数式 `manualChunks`（Vite 8 / Rolldown 要求，注释已写明）；`tsconfig.json` 为 `strict: true`，但 `skipLibCheck: true`——lib 类型错误会被跳过，升级依赖时可能漏报。

### 3.10 D-10（P2）：路由与懒加载——结构尚好，但入口在 App.tsx 单文件集中

- `src/App.tsx`：47 个 `<Route>`，无重复 `path`；全部页面经自定义 `lazyWithRetry`（`src/lib/lazyWithRetry.ts`）懒加载，共 48 处调用；失败重试 + 60 秒防抖硬刷新两层恢复已实现（另 PR #1154 补了 CSS 预加载失败识别）。
- 风险点：路由、全局状态、版本检查、公告、presence 上报全挤在 1,824 行的 `App.tsx`；路由表无集中清单文件（审计靠 grep 路由表拼出）；`GuestBrowse` 白名单与主路由双份维护（此前 PR #1138 曾因此漏加游客入口）。

---

## 4. 测试覆盖

### 4.1 qznb（本分支实测）

- 测试文件 45 个，测试 329 个，**全部通过**（19.31 s；vitest 提示 `isolate: false` 可再省约 9.59 s）。
- 覆盖重心：灵动岛（`MusicIsland` 40 tests、`island/*`、`QianzhiIsland*Activity` 系列）、聊天手势/媒体/转发/语音（`chatGestures`、`chatMedia`、`chatForwarding`、`chatVoiceRecording`、`chatTyping`、`chatPlayback`）、`lazyWithRetry`、`routePreload`、`callActionThrottle`、滑动删除/下拉刷新/滑动确认等小组件。
- 缺失的关键链路（本分支 45 文件中无对应测试）：
  - 登录/注册/退出全流程（`Login.tsx`、`auth.tsx` 无测试；登录失败统计 D-01 因此无人发现）。
  - 发帖/评论/点赞、表白墙、歌声墙、相册、时光胶囊、心愿、活动报名（`PostList`、`LoveWall` 等无测试）。
  - 私信收发、群聊、消息已读、撤回、消失消息（只有手势/媒体等周边单测）。
  - 管理后台旧版（`Admin.tsx`、`AdminWorkspace.tsx`、`src/pages/admin/*`）**零测试**。
  - RPC/RLS/Edge Function 契约测试：`supabase/tests/` 只有 5 个 SQL 测试文件（`anonymous_question_profile_rpc`、`guest_public_posts_readonly`、`username_login_*`×3），未覆盖 D-01 的三个 RPC 与大部分写操作。
  - e2e：`e2e/` 仅 2 个 Playwright 用例（`smoke.spec.ts`、`android-island.spec.ts`），本次未跑（任务只要求 `test:unit`）。
- main 上测试文件 138 个，覆盖应更广；**在 main 上重测前不要把本分支的 329/329 当成全站覆盖结论**。

### 4.2 qznb-admin

- **测试文件 0 个**。35 个后台视图 + 路由 + Supabase 调用全无自动化测试；构建失败（D-02）也是 CI 之外才被发现的。建议至少补：构建冒烟（vue-tsc）、路由可达、关键 RPC 调用契约。

### 4.3 music / radio

- music：0 测试；radio：2 个 Node 测试（worker 契约 + cookie 归一化），未跑（不在任务要求的命令内；worker 逻辑变更时应跑）。

---

## 5. 前后端接口对照（前端调用 vs 迁移定义）

方法：提取前端 `rpc('name')`（120 个）与 `.from('table')`（50 个），对照 `supabase/migrations/*.sql` 中的 `CREATE FUNCTION`（162 个）与 `CREATE TABLE`（60 个）。**本节结论分两类，务必区分。**

### 5.1 A 类：分支落后造成的“缺失”（在 `origin/main` 的新迁移里已定义，非生产漂移）

- RPC：`bump_page_view`、`get_page_views`（`origin/main:20261121103000_restrict_public_page_view_rpc.sql`）、`withdraw_friend_request`（`origin/main:20261121124000_revoke_anon_withdraw_friend_request.sql`）、`public_admin_app_update`、`public_native_app_update`、`admin_rollback_native_app_release`（2026-12-19/20 的 `native_app_publish_*` / `native_app_rollback_*` 迁移）。
- 表：`favorites`（`origin/main:20261122170000_drift_baseline.sql`）、`conversations`、`conversation_members`、`messages`、`notifications`、`feedbacks`、`friendships`、`game_profiles`、`invite_codes` 等 13 个——定义在 `split/part*.sql` 或 main 的新迁移里，本分支的迁移目录没有。
- 例外核实：`clear_game_profile` 经放宽检索确认**本分支已有**（`supabase/migrations/016_member_data_rpc_privacy.sql`），初版严格正则漏检，属方法假阳性，已排除。

### 5.2 B 类：真正待核对的漂移（与分支无关，需 C 线/生产库复核）

- 前端 `functions.invoke` 调用 7 个 Edge Function：`admin-bulk-email`、`dev-feedback`、`friend-request-email`、`group-call-token`、`maintenance-notify`、`qq-avatar-import`、`username-login`；`supabase/functions/` 目录有 10 个（含未被前端直接 invoke 的 `email-dispatch`、`location-reverse-geocode`）。第 4 阶段审计已指出 `admin-bulk-email` / `maintenance-notify` 无 CI 部署步骤，线上版本无法核对——本线复核目录层面属实。
- `email-dispatch` 与 `location-reverse-geocode` 是否被其他入口调用、是否仍部署，未在本线追踪（建议 F 线或部署清单核对）。

### 5.3 C 类：`database.types.ts` 陈旧（与分支落后同源，但影响本地开发）

- 文件 3,542 行，最后一次提交改动为 `a5bbac8`（admin dashboard rebuild）。
- 含 `admin_broadcasts`（4 处），但**不含** `zhi_work_orders`、`recruit_positions`、`member_segments`、`native_app_releases`、`login_device_events`、`known_devices`、`app_click_events`（均为 0 命中）。
- 生成脚本 `scripts/gen-types.sh` 本身有项目锁定保护（校验 Supabase CLI v2、强制 `--project-id` 为生产 `class-youth-archive2`、原子替换），流程是对的，只是**没人定期跑**。类型过期 → 开发者用 `as any` 绕过（D-05）→ 类型检查抓不住接口漂移。建议：每次合入带迁移的 PR 后重生成并提交；或在 CI 加“类型与迁移一致性”检查。

---

## 6. 架构观察

1. **两套后台并存**：qznb 内旧后台（`src/pages/Admin.tsx` + `src/pages/admin/*` 13 文件 + `AdminWorkspace.tsx` 等，构建分块 363 kB）与独立仓 qznb-admin（Vue 3 + Art Design Pro）同时存在；旧后台是否随新后台切流下线，取决于域名切换进度（MEMORY 称用户已定切域名）。下线前旧后台分块仍随主站下发。
2. **CSS 分层失控**：qznb 86 个 CSS 文件；`*.polish.css` / `*.vibe.css` / `styles-quiet-*` / `styles-admin-*` 多套命名体系并存，`!important` 4,182 处（D-03）。新样式建议走“新增文件 + 作用域选择器”，不再往全局 `styles.css` 叠。
3. **状态与副作用集中**：`App.tsx` 1,824 行集中路由 + 会话 + 版本检查 + 公告 + presence；`useEffect` 全仓 334 处。未发现“状态更新风暴”的直接证据，但 `App.tsx` 的空 catch 密度（17 处）使全局链路失败不可见。
4. **构建配置**：Vite 8 + React 19 + TS 7（native preview）+ `manualChunks` 函数式分包；`base: './'` + HashRouter 适配 GitHub Pages。构建本身 4.6 s，速度不是瓶颈；瓶颈在产物——首屏 `index` + `App` + `react-vendor` + `supabase` 合计约 930 kB（未 gzip），弱网手机首屏仍重（性能数值的核实属 C 线，本线只给产物尺寸）。
5. **音乐/电台**：music 为 Folia 子模块 + overlay（不动上游），radio 为独立 Worker；两者与主站共享 Supabase 项目但代码无交叉引用，架构隔离干净。

---

## 7. Top 10 技术债务（按修的性价比排序）

| # | 债务 | 位置/证据 | 级别 |
|---|---|---|---|
| 1 | qznb-admin 构建失败：引用已删模块 | `qznb-admin/src/views/admin/accounts/index.vue:609`，TS2307，exit 2 | P1 |
| 2 | 工作分支落后 main 135 提交、缺 84 个迁移；`database.types.ts` 陈旧致 `as any` 扩散 | §0、§5.3 | P1 |
| 3 | 3 处 `void supabase.rpc` 静默不执行（广播 view/dismiss、登录失败统计） | `BroadcastPopup.tsx:168,190`、`Login.tsx:195` | P1 |
| 4 | 空 catch 约 55 处，auth/login/chat 链路失败不可见 | `App.tsx` 17 处、`auth.tsx` 5 处、`Login.tsx` 6 处 | P1 |
| 5 | `!important` 4,182 处 + 86 个 CSS 文件 + 18 个 `styles-admin-*` | `Chat.polish.css` 1,031 处 | P2 |
| 6 | `any` 464 处（qznb 271 + admin 193） | 68 + 多文件 | P2 |
| 7 | 超大文件：Chat 3,304 行、App 1,824 行、admin 单视图 2,500+ 行 ×4 | §2 | P2 |
| 8 | qznb-admin 零测试 + 模板假页面（article/ecommerce 等 TODO）仍注册路由 | §3.7、§4.2 | P2 |
| 9 | 5 个死文件（含一个有测试却无人用的灵动岛组件） | §3.7 | P3 |
| 10 | 依赖大版本落后：framer-motion 15、wavesurfer 8、simple-liquid-glass 6；TS 7 原生预览版 | §3.9 | P3 |

---

## 8. 未验证 / 未做项（诚实记录）

- `origin/main` 干净状态下的 typecheck/build/test：未做（任务禁动工作区，不可 checkout/stash）。
- qznb-admin `vite build` 阶段：因 `vue-tsc` 失败未执行，分块尺寸未知。
- `npm run test:e2e`（Playwright，2 个用例）：任务未要求，未跑。
- qznb-admin `eslint`：任务未要求，未跑。
- 生产库核对（RPC/表/RLS 是否真实存在）：属其他审计线，本线只对照了仓库内迁移文件，未连生产库。
- 性能实测（渲染/网络/数据库耗时）：属 C 线，本线只给了构建产物尺寸与静态计数。
- music/radio 的构建验证：未跑（Folia 子模块 + Worker 部署链超出本线任务范围；只做了文件与测试清点）。

## 9. 附：实测日志位置

- `/tmp/auditE-typecheck.log`（qznb typecheck，exit 0）
- `/tmp/auditE-build.log`（qznb build，exit 0）
- `/tmp/auditE-test.log`（qznb vitest，45 文件 / 329 测试通过）
- `/tmp/auditE-admin-build.log`（qznb-admin build，exit 2，TS2307）
- `/tmp/auditE-styles.log`、`/tmp/auditE-adminstyles.log`（样式契约，均通过）
- `/tmp/mig-main.txt`、`/tmp/mig-branch.txt`（迁移文件对照清单）
