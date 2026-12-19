# 全站深度审计 B 线：性能审计报告

- 审计线：B 线（性能，重点）
- 日期：2026-12-20 01:46–02:05 CST
- 范围：主站 `~/workspace/qznb`（React 19 + Vite 8 + Framer Motion + liquid-glass）、新后台 `~/workspace/qznb-admin`（Vue）、音乐站 `~/workspace/qznb/music`（Folia 子模块）、电台 `~/workspace/qznb/radio`
- 性质：只读审计。未改任何代码、未删文件、未跑迁移、未写生产库。`npm run build` 为只读构建，构建后 `git status` 与构建前一致（仅原有未提交改动，无新增）。
- 旧审计对照：已读 `AUDIT_PHASE_1~4.md`。本报告复用并标注旧结论（B-1、C-Q4、S29、S30、L-04），其余为本轮新证据。

## 0. 关键数字一览（本轮实测）

| 指标 | 实测值 | 来源 |
|---|---|---|
| 构建结果 | ✅ 成功，3.02 s | `npm run build`（2026-12-20 02:00 左右） |
| src 文件数 | 397 个；TS/TSX 294 个；总行数 91,082 | `find src` / `wc -l` |
| 最大 TSX | `Chat.tsx` 3,304 行；`lib/island/surface.tsx` 2,354 行；`lib/island/motion.ts` 2,301 行；`App.tsx` 1,824 行；`ParticleFlower.tsx` 1,671 行 | `wc -l` 排序 |
| dist 总大小 | 36 MB（其中 `dist/assets` JS+CSS 仅 3.0 MB；其余是静态子站） | `du -sh dist` |
| dist JS 分块 | 89 个 JS 分块，合计 2,284,716 字节；28 个 CSS，合计 734,504 字节 | `dist/assets` 实测 |
| 首屏 JS+CSS（modulepreload 全集） | 原始 1,267,793 字节；gzip 约 368,015 字节 | 下表逐文件实测 gzip |
| 首屏最大单块 | `react-vendor` 249,862 B；`supabase` 216,000 B；`glass` 206,312 B；`motion` 171,151 B | 构建输出 |
| CSS 源码 | 87 个 CSS 文件，合计 1,001,740 字节；`!important` 4,547 处 | `find` + `grep -c` |
| `backdrop-filter` | 511 处，分布在 41 个 CSS 文件；其中 `backdrop-filter: none !important` 136 处 | grep |
| useEffect / useState | 全仓 461 / 1,200 处；`App.tsx` 32 / 43；`Chat.tsx` 26 / 68 | grep 计数 |
| setInterval / setTimeout | 29 / 96 处，分布在 22 个文件 | grep 计数 |
| Supabase 调用点 | `.from(` 376 处；`.rpc(` 184 处；`select('*')` 25 处 | grep 计数 |
| Realtime 频道 | `.channel(` 9 处；`.subscribe(` 9 处；`removeChannel` 10 处 | grep 计数 |
| Framer Motion | 45 个文件 import；`motion.` 250 处；`AnimatePresence` 55 处 | grep 计数 |
| LiquidGlass | 10 个文件引用；`<LiquidGlass` 3 处（App 顶栏等）；`canvas` 125 处 | grep 计数 |
| 懒加载图片 | `loading="lazy"` 仅 4 处（4 个文件） | grep 计数 |
| 虚拟化 | 仅 2 处：`PostList.tsx`（`useWindowVirtualizer`）、`Chat.tsx`（`useVirtualizer`） | grep |
| 迁移 / Edge Functions | 128 个迁移；9 个 Edge Functions | `supabase/` 清单 |
| 新后台 dist | 12 MB；`index-*.js` 最大 1.6 MB（gzip 516 KB），另有 echarts 732 KB、Element-Plus 相关 796 KB | 现存 dist 产物（本轮未重建） |

### 首屏 modulepreload 全集逐文件（dist/index.html 实测）

| 文件 | 原始 | gzip |
|---|---|---|
| `index-iUEvbEBu.js`（入口） | 115,512 | 33,918 |
| `App-B4SD5jUE.js` | 149,122 | 45,020 |
| `motion-CFOV5uNx.js` | 171,151 | 57,256 |
| `glass-B2PfhEIt.js` | 206,312 | 68,629 |
| `react-vendor-C4NmZ8kO.js` | 249,862 | 78,283 |
| `supabase-D_8df79H.js` | 216,000 | 55,048 |
| `index-ek6U31JF.css` | 159,834 | 29,861 |
| **合计** | **1,267,793** | **368,015** |

另有渲染阻塞的 `public/mobile-polish.css`（3,112 字节，`<link rel="stylesheet">` 在 head）与 `src/assets/bg.jpg`（189,475 字节，`App.tsx:42` 静态 import，打进首屏资源链）。

---

## 1. Bundle 与首屏

### P1-01 首屏强制预加载 6 个大 vendor 包，gzip 约 368 KB
- 证据：`dist/index.html` 含 6 个 `modulepreload`（glass / motion / react-vendor / supabase ×2 / rolldown-runtime）+ 入口 JS + 160 KB CSS。`vite.config.ts` 的 `manualChunks` 把 framer-motion、liquid-glass、supabase、react 全部拆成独立大包，又被入口全部预加载，拆包的收益被预加载抵消。
- 发生条件：每次首屏打开（冷启动、弱网最明显）。
- 可能根因：`main.tsx` 顶层即 import 全部全局 CSS（20 个）与 `App`；`App.tsx:4-5,8` 顶层 import `framer-motion` 与 `simple-liquid-glass`（`LiquidGlass`、`LiquidGlassScene`），导致 motion/glass 进入首屏关键路径。
- 优化方向：motion 与 glass 改为路由级/组件级动态 import；`LiquidGlassScene` 只在确实需要液态玻璃的页面挂载；去掉非首屏 vendor 的 `modulepreload`（Vite 默认行为即可）。
- 验证方法：改后重建，对比 `dist/index.html` 的 preload 清单与首屏 gzip 总和；用 Chrome DevTools Network（Fast 3G 节流）量首屏 JS 完成时间。

### P1-02 `main.tsx` 全局 CSS 20 个文件串联加载，源码 1 MB、`!important` 4,547 处
- 证据：`main.tsx:21-51` 连续 import 20 个全局样式表（含 `styles.css`、`styles-ios26-liquid-glass.css`、`styles-dock-rdev.css` 等，注释写明“keep last / 必须最后加载”）；构建后首屏 CSS 160 KB（gzip 30 KB）；`!important` 4,547 处，其中 `backdrop-filter: none !important` 136 处。
- 发生条件：每次首屏；样式层叠冲突时浏览器要反复计算被覆盖的声明。
- 可能根因：历次修复靠“后加载覆盖先加载”叠加（旧审计 C-S12、C-R5 已指出深色残留靠 `transparent !important` 压住）。
- 优化方向：按路由拆分 CSS（Admin/Chat/ParticleFlower 已有独立 CSS 分块，可作样板）；清理 `!important`（先清 136 处 `backdrop-filter: none !important` 的死规则）。
- 验证方法：构建后对比首屏 CSS 体积；用 DevTools Coverage 量未使用的 CSS 占比。

### P2-03 静态子站把 dist 撑到 36 MB，但不影响首屏
- 证据：`dist/realworld` 23 MB（含 tflite/wasm 模型）、`dist/x-videos` 6.3 MB（5 个 mp4）、`dist/signature` 1.8 MB、`dist/app` 1.1 MB。`dist/assets` 仅 3.9 MB。
- 结论：部署包大≠首屏慢；这几项只在访问对应路由时才下载。记为 P2（部署/缓存层面），不列入首屏问题。
- 验证方法：确认 Pages 部署只传变更文件（hash 文件名已满足）；检查 `realworld` 是否被首页预取（grep 未见预取，待浏览器 Network 确认）。

### P2-04 无 Service Worker、无离线缓存
- 证据：全仓 grep `serviceWorker` / `workbox` 在 `src/main.tsx`、`src/App.tsx`、`index.html` 零命中；`navigator.serviceWorker` 零命中。
- 发生条件：弱网/二次访问仍要全量拉首屏 368 KB gzip；旧版 index.html 缓存（max-age=600，旧审计已知）与新分块 404 的竞态已由 `lazyWithRetry` 兜底（PR #1154），但无 SW 意味着每次都要走网络。
- 优化方向：只做静态资源缓存的 SW（Workbox，JS/CSS/图片 stale-while-revalidate），不缓存 API。
- 验证方法：二次访问 Network 面板看 SW 命中；弱网下刷新是否仍可秒开骨架。

### P1-05 新后台首屏 JS 偏大（现存 dist，未重建）
- 证据：`qznb-admin/dist/assets` 12 MB；`index-D9nC9b7w.js` 1.6 MB（gzip 516 KB）；`echarts` 732 KB；Element-Plus 相关分块 796 KB。
- 发生条件：打开 `admin.qianzhi.pw` 首屏。
- 优化方向：echarts 按需引入、路由懒加载已部分存在时核查是否真生效（`src/App.vue` 仅 41 行，需核查路由配置）。
- 验证方法：重建一次 `qznb-admin` 并记录分块；浏览器 Network 量首屏 JS。

---

## 2. 渲染与动画

### P0-06（性能类最高）Chat 消息全量加载：`select('*')` 无 range、无上限
- 证据：`src/pages/Chat.tsx:696-697`：`supabase.from('messages').select('*').eq('conversation_id', ...).order('created_at')`——无 `.range()`、无 `.limit()`。旧审计 Phase 2 S29 已定论，本轮确认**仍未修复**。长会话首屏要拉全部消息行并全量 `setMsgs`。
- 叠加：同一 `load()` 内顺序再查 reactions（Chat.tsx:716）、conversation_members（:778）、profiles avatar（:830）、conversations（:743），形成请求瀑布；每次 Realtime 事件、12 秒轮询（见 P1-09）、visibilitychange 回来都触发整套重拉。
- 发生条件：消息数上百的会话打开时；每 12 秒轮询与每条新消息到达时重复全量。
- 优化方向：按 `range()` 倒序分页（最新 50 条）+ 向上滚动加载更早；Realtime INSERT 改为增量 `setMsgs(append)` 而非全量 `load()`；reactions 只在消息 id 变化时查。
- 验证方法：建长会话（≥500 条）量首屏消息接口耗时与内存；Network 看 12 秒轮询的响应体大小。

### P1-07 `App.tsx` 32 个 useEffect、43 个 useState，全局轮询三处叠加
- 证据：`App.tsx:1147` 维护访问校验每 5 秒 + focus/visibilitychange 触发；`App.tsx:1172` `public_guest_landing` RPC 每 15 秒；`App.tsx:1270` presence heartbeat 每 60 秒；`auth.tsx:116` token 过期检查每 10 秒；`main.tsx:153` 新鲜度检查每 5 分钟。
- 发生条件：任何已打开的页面常驻后台也在跑（15 秒 RPC 在页面切后台后仍继续，因 effect 只依赖 `loc.pathname`）。
- 优化方向：15 秒 RPC 只在维护模式开启/临近维护窗口时才高频，平时降为 60 秒或只在 visibilitychange 时刷新；5 秒校验改为只在 focus/visibilitychange 时触发。
- 验证方法：Network 面板开页面静置 5 分钟，数 `public_guest_landing` 请求次数（预期 20 次/5 分钟）。

### P1-08 液态玻璃与 WebGL 常驻：glass 包 206 KB 首屏 + 多处 canvas
- 证据：`glass-B2PfhEIt.js` 206 KB（gzip 69 KB）首屏预加载；`LiquidGlass` 在 `App.tsx` 顶栏（旧审计 B-1：顶栏 DOM 全宽度 CSS 隐藏但 `LiquidGlass` WebGL 实例仍初始化）、Dock（`components/liquid-glass-dock/LiquidGlassNav.tsx` 768 行）、`MusicIsland` 等处挂载；全仓 `canvas` 125 处；`requestAnimationFrame` 36 处分布在 16 个文件（含 `lib/island/*`、`ParticleFlower.tsx`、`ScreenEffectCanvas.tsx`）。
- 发生条件：首屏即初始化 WebGL 渲染器；低端 Android 上与滚动、Framer Motion 动画争主线程。
- 优化方向：隐藏的顶栏 `LiquidGlass` 改为条件渲染（B-1 的修复本身就是性能修复）；Dock 玻璃只在可视/交互时挂载；`prefers-reduced-motion` 与低端设备降级为静态磨砂。
- 验证方法：低端机 DevTools Performance 录首屏，看 WebGL 初始化耗时与长任务；对比关玻璃前后的帧率。

### P1-09 Chat 双通道刷新：Realtime + 12 秒轮询同时全量重拉
- 证据：`Chat.tsx:785` Realtime `chat-{cid}`（messages 全事件 + conversation_members）→ 回调 `load()`；`Chat.tsx:798` `setInterval(load, 12000)`（仅 visible 时）；`Friends.tsx:476` 同款 15 秒轮询 + Realtime `inbox-{me}`。
- 发生条件：聊天页打开期间，每 12 秒一次全量消息拉取，即使无新消息。
- 优化方向：轮询只作 Realtime 断线兜底（指数退避、心跳检测到断线才启用）；有 Realtime 时轮询停掉。
- 验证方法：Network 静置 1 分钟数消息接口请求数（预期 5 次轮询 + 事件触发）。

### P2-10 长列表虚拟化只覆盖 2 处，其余靠上限截断
- 证据：虚拟化仅 `PostList.tsx:540`（`useWindowVirtualizer`，estimateSize 420，overscan 5）与 `Chat.tsx:500`（`useVirtualizer`）。其余列表靠 `.limit()` 截断：`.limit(100)` 15 处、`.limit(50)` 14 处、`.limit(1000)` 4 处、`.limit(250)` 3 处、`.limit(200)` 3 处。`Home.tsx:155` 动态拉 100 条；`Home.tsx:175` `member_directory(lim: 100)`。
- 发生条件：成员/通知/收藏等 50–100 条列表一次性渲染全部 DOM 节点。
- 优化方向：超过 50 条的列表统一接虚拟化或“加载更多”分页；`limit(1000)` 4 处逐个核查（见 P1-12）。
- 验证方法：打开 100 条列表页，DevTools Performance 量长任务与节点数。

### P2-11 图片策略：上传端已降尺寸，列表端懒加载几乎没有
- 证据：上传时 `downscaleImage`（`lib/media.ts:310`，maxDim 1280，quality 0.82）在 `PostList.tsx:309`、`LoveWall.tsx:340`、`AlbumDetail.tsx:165`、`Timeline.tsx:71` 调用；但**无 `_128`/`_480` 多尺寸派生**（grep `_128|_480` 全仓 0 命中——MEMORY 称 PR #1048 已上线小图，与当前代码不符，疑似回退或改名，需核查）；`loading="lazy"` 仅 4 处；`<img` 26 处；`PostList.tsx:751` 仅前 3 个头像 `eager`、其余 `lazy`（做得对，但覆盖面小）。
- 发生条件：动态流滚动时大量 1280px 图同时解码；低端机滚动掉帧。
- 优化方向：恢复/核查多尺寸派生（列表用小图、点开用原图）；所有列表图片统一 `loading="lazy"` + `decoding="async"`；头像加 `fetchpriority` 分层。
- 验证方法：Network 看列表滚动时的图片请求尺寸；Performance 看图片解码长任务。

### P2-12 `App.tsx` 与 `Chat.tsx` 为超大组件，状态更新易牵连整树
- 证据：`App.tsx` 1,824 行、43 个 useState、32 个 useEffect；`Chat.tsx` 3,304 行、68 个 useState、26 个 useEffect；`lib/island/surface.tsx` 2,354 行 + `motion.ts` 2,301 行（灵动岛两文件合计 4,655 行）。`useMemo` 101 处、`useCallback` 128 处——相对 1,200 个 useState 偏少，存在未 memo 的大列表项风险。
- 优化方向：Chat 按“消息列表 / 输入框 / 资料页”拆子组件并 memo；App 的 43 个 state 按域拆到 context（已有 `QianzhiIslandProvider`、`CallProvider`、`GroupCallProvider`，但 App 自身 state 未拆）。
- 验证方法：React DevTools Profiler 录一次聊天输入/滚动，看重渲染范围。

---

## 3. 网络与 Supabase

### P1-13 首页首屏并行 3 路 + 表白全量拉取（旧审计 C-Q4 未修）
- 证据：`Home.tsx:152-155` 首屏并行：公告 `.limit(3)`、**`love_wall_published()` RPC 无 limit（全量）**、动态 `.limit(100)`；随后 `Home.tsx:175` `member_directory({q:'', lim:100, skip:0})` 取名字典。旧审计 Phase 1 C-Q4 已指出，本轮确认**仍无 limit**。
- 发生条件：表白量增长后首屏越来越慢；成员超 100 人时作者名回退为“成员”（旧审计 C-Q3 同源）。
- 优化方向：`love_wall_published` 加 limit/分页参数；名字典改为按需取（只取当前页作者 id）。
- 验证方法：Network 量首屏 4 个请求的耗时与响应体；表白 500 条时复测。

### P1-14 `select('*')` 25 处，一次性拉全列
- 证据：`select('*')` 25 处，含 `Chat.tsx:696` messages 全列、`PostList.tsx:222` posts 全列（后接 profiles/likes/comments 三路 `in()` 查询——虽用 `in()` 批量而非逐条 N+1，但 posts 全列 + comments 全列仍偏重）、`PostList.tsx:250` comments `select('*')`。
- 优化方向：posts/messages/comments 只取渲染所需列；`post_likes` 全量拉取（`in('post_id', pids)` 无 limit）改为聚合计数 RPC。
- 验证方法：Network 对比改列前后的响应体大小。

### P2-15 Realtime 频道 9 处，清理基本成对但有 2 处可疑
- 证据：`.channel(` 9 处，`removeChannel` 10 处。成对：`App.tsx:775/789`、`Friends.tsx:461/485`、`Chat.tsx:785/810` 与 `:854/903`、`sitePresence.ts:81/60,173`。可疑：`lib/call.tsx:259` 的 `call-session-{callId}` 频道只在 `call.tsx:115` 的 cleanup 清 `sessionChRef`，而 `:343/:349/:385` 的 `call-inbox-*` 与临时 `busy` 频道分别在 `.then()`/return 中清理——路径分散，需逐路走查通话挂断/拒接/超时是否都走到清理。
- 发生条件：通话异常结束、快速进出聊天页。
- 优化方向：频道清理集中到单一 `useEffect` return；加 dev 断言（频道泄漏计数）。
- 验证方法：反复进出聊天/通话 20 次，看 `supabase.getChannels().length` 是否增长。

### P2-16 轮询总表（常驻定时器，29 处 setInterval）
| 位置 | 周期 | 内容 |
|---|---|---|
| `App.tsx:1147` | 5 s | 维护访问校验 |
| `App.tsx:1172` | 15 s | `public_guest_landing` RPC |
| `auth.tsx:116` | 10 s | token 过期检查 |
| `App.tsx:1270` / `Admin.tsx:138` | 60 s | presence heartbeat |
| `Chat.tsx:798` | 12 s | 消息全量重拉 |
| `Friends.tsx:476` | 15 s | 会话+通知重拉 |
| `groupCall.tsx:257/409` | 10 s / 15 s | 群通话刷新/成员校验 |
| `MusicIsland.tsx:305-306` | 2.5 s hello / 1.8 s watchdog | 跨域 iframe postMessage 握手（非网络请求，但高频） |
| `QianzhiCallIslandActivity.tsx:83` 等 | 1 s | 通话/录音计时 tick（仅 setState，低成本但每秒重渲染岛组件） |
| `userPreferences.ts:175` | 30 s | 时钟 |

### P2-17 `MusicIsland` 跨域 iframe 常驻挂载
- 证据：`App.tsx:1429` `<MusicIsland />` 在登录态常驻；`MusicIsland.tsx:305` 每 2.5 秒向 `music.qianzhi.pw` iframe 发 HELLO，1.8 秒 watchdog 检查 `lastStateMessageAtRef`。iframe 本身常驻内存，即使不听歌。
- 优化方向：不听歌时只保留轻量状态桥、不挂 iframe；或 iframe `display:none` 时暂停握手。
- 验证方法：不听歌静置，Performance 看 2.5 秒 tick 是否触发重渲染；内存快照看 iframe 占用。

---

## 4. 手机 / WebView（iQOO Z6 低端 Android 视角）

- **首屏**：gzip 368 KB JS+CSS + 189 KB `bg.jpg` + 15 秒/5 秒轮询常驻；冷启动在 Fast 3G 下首屏 JS 下载即占主导，4–5 秒开场动画（旧审计 L-04：代码 `AUTO_DONE_MS 2900ms`，线上实测 4–5 秒）进一步拖长可交互时间。
- **滚动**：动态流有虚拟化（PostList）是亮点；但图片 1280px 全尺寸 + 仅 4 处 lazy + 100 条上限一次性渲染，滚动时解码与布局压力大。
- **聊天**：最重页面——3,304 行组件 + 全量消息 + 12 秒轮询 + Realtime 双通道 + 1 秒录音 tick；长会话必卡。
- **动画并发**：Framer Motion 45 文件 + `requestAnimationFrame` 16 文件 + 液态玻璃 WebGL + 岛动画（4,655 行）+ 1 秒 tick 多处；低端机上动画与滚动争主线程。
- **内存**：Realtime 频道清理基本成对（10 处 removeChannel 对 9 处 channel），但 `addEventListener` 146 处、`setInterval` 29 处，清理依赖每个 effect 的 return——`call.tsx` 的分散清理与 `MusicIsland` iframe 常驻是主要泄漏可疑点；长时间使用后内存增长**未实测**（无真机，见 §6）。
- **弱网**：无 SW；`lazyWithRetry` 只兜底分块加载失败（PR #1154 已覆盖 CSS 预加载失败）；15 秒 RPC 与 12 秒轮询在弱网下会排队重试、放大流量。

---

## 5. 六类问题汇总

| 类别 | 问题编号 | 简述 |
|---|---|---|
| 前端渲染 | P0-06、P1-07、P2-12 | Chat 全量加载；App 32 effect；超大组件 |
| 网络请求 | P1-09、P1-13、P2-16、P2-17 | 双通道轮询；首页全量表白；常驻定时器；音乐 iframe 握手 |
| 数据库 | P1-13、P1-14、P1-06 | 全量 RPC；`select('*')` 25 处；无 limit 查询 |
| 图片和资源 | P2-11、P1-01、P1-02 | 1280px 全尺寸；lazy 仅 4 处；首屏 368 KB gzip |
| 动画和滚动 | P1-08、P2-10 | WebGL 玻璃常驻；虚拟化仅 2 处 |
| WebView 兼容 | P2-04、§4 | 无 SW；低端机动画并发；内存泄漏未实测 |

---

## 6. Top 10 性能问题

1. **P0 — Chat 消息全量加载**（`Chat.tsx:696-697`）：无 range/limit，长会话首屏拉全部消息 + 顺序 4 路附属查询；每次 Realtime/轮询全量重拉。旧审计 S29 未修。
2. **P1 — 首屏 368 KB gzip / 1.27 MB 原始**：6 个 vendor 包 modulepreload，glass 206 KB + motion 171 KB 首屏即下。
3. **P1 — 首页表白全量拉取**（`Home.tsx:153`）：`love_wall_published()` 无 limit，随表白量增长而变慢。旧审计 C-Q4 未修。
4. **P1 — 15 秒 `public_guest_landing` RPC + 5 秒维护校验常驻轮询**（`App.tsx:1147,1172`），切后台仍跑。
5. **P1 — 液态玻璃 WebGL 常驻**：glass 包首屏预加载；已隐藏的顶栏 `LiquidGlass` 仍初始化实例（旧审计 B-1 未修）。
6. **P1 — Chat 双通道刷新**：Realtime + 12 秒轮询同时全量重拉（`Chat.tsx:785,798`）。
7. **P2 — 全局 CSS 1 MB / `!important` 4,547 处**：20 个全局样式串联加载，覆盖链靠后加载压前加载。
8. **P2 — 图片无多尺寸派生、lazy 仅 4 处**：上传端已降到 1280px，但列表仍下全尺寸；`_128`/`_480` grep 0 命中，与 MEMORY 的 PR #1048 记载不符，需核查。
9. **P2 — 超大组件**：`Chat.tsx` 3,304 行 / 68 state；`App.tsx` 1,824 行 / 43 state；灵动岛 `surface.tsx`+`motion.ts` 合计 4,655 行。
10. **P2 — 无 Service Worker**：二次访问与弱网无缓存兜底；新后台首屏 JS 也偏大（`index-*.js` 1.6 MB 原始，echarts 732 KB）。

---

## 7. 与旧审计的关系（避免重复）

| 旧审计结论 | 本轮状态 |
|---|---|
| B-1 顶栏死代码 + LiquidGlass 白初始化 | **仍在**（`App.tsx:1450-1485` 区域引用仍在，`styles-ios26-liquid-glass.css:344-351` 隐藏未变） |
| C-Q4 `love_wall_published()` 全量 | **仍在**（`Home.tsx:153`） |
| C-Q3 `member_directory(lim:100)` | **仍在**（`Home.tsx:175`） |
| S29 Chat 全量无分页 | **仍在**（`Chat.tsx:696-697`） |
| S30 投票结果非实时 | 未复核（属功能口径，非性能） |
| L-04 开场 4–5 秒 vs 代码 2900ms | 未复核（需真机计时） |
| FIX-4-6 日志页 100 条上限 | 已修（不在性能范围） |
| PR #1154 CSS 预加载失败重试 | 已上线（`lazyWithRetry.ts`），属已修复项 |
| PR #1048 头像/照片小图（`_128`/`_480`） | **存疑**：本轮 grep `_128|_480` 全仓 0 命中，需核查是否回退或改名 |

## 8. 未能验证的项（明确记录，不假装通过）

- 无真机、无云浏览器：首屏实际耗时、滚动帧率、内存增长、弱网表现均未实测；以上均为代码与构建产物证据推断。
- 未登录生产账号：未量任何 Supabase 接口的真实响应时间；`love_wall_published`、Chat 全量在真实数据量下的耗时未知。
- 未重建 `qznb-admin`：后台数字取自现存 dist 产物，可能滞后于当前源码。
- 音乐站（Folia 子模块 74 MB，含上游源码）与电台（Worker + 静态站）未做构建验证；音乐站性能需另线在 music.qianzhi.pw 实测。
- `limit(1000)` 4 处未逐条定位；`call.tsx` 分散的频道清理未逐路走查。
