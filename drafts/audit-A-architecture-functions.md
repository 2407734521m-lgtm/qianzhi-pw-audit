# 全站深度审计 A 线：架构地图与功能清单

> 审计线：A（架构地图与功能清单）｜只读审计，未改代码、未删文件、未跑迁移、未写生产库
> 审计日期：2026-12-20
> 报告文件：`~/workspace/goals/qianzhi-pw/hidden_files/audit-A-architecture-functions.md`

## 0. 基线声明（必读：本次审计审的是哪份代码）

- **审计对象是本地工作区的工作树，不是线上 live main。** 本地 `~/workspace/qznb` 当前分支 `feat/feed-video-gif-support`，HEAD `ae3b0af`（feat(feed): support animated GIFs and videos in posts），另有 **24 个文件未提交改动**（Home.tsx、Login.tsx、Admin.tsx、PostMedia.tsx 等）。
- **本地 HEAD 与 origin/main 已分叉**：`git merge-base --is-ancestor HEAD origin/main` 为否；origin/main（`7176eb20`，PR #1155 合并点）比本地 HEAD **多 133 个提交**，本地 HEAD 比 origin/main **多 29 个提交**。因此本报告反映的是该分叉工作树的状态；凡 2026-12-12 之后合入 main 的内容（液态玻璃第 1–3 批 PR #1141/#1146/#1148、演示页修复 PR #1147/#1152/#1153/#1155、工单 #55 第 1–4 批等）在本树中**不存在或不完整**，报告中凡涉及这些的均明确标注“本树无，live main 有（待以 live main 复核）”。
- **旧审计基线**：2026-11 月 PHASE 1–4（`AUDIT.md`、`AUDIT_PHASE_1~4.md`，基线 main HEAD `54d3dd4`，2026-11-18）与 2026-12-12 两条补线（`~/workspace/lineA-audit-20261212.md`：首页/动态/发现/表白墙/活动/成员/相册，基线 PR #1028；`~/workspace/lineB-audit-20261212.md`：私信/我的/设置/Dock/灵动岛，基线 PR #1025）。本报告**不重复**旧审计已逐项盘点并给出文件:行结论的内容，只在“与旧审计的关系”一节列出重叠与新增；旧结论凡被本树代码证实仍成立的标“旧结论·本树复核仍成立”，凡本树已变（文件改动/路由增删）的标“旧结论·本树已漂移”。
- **验证口径**：本线只做代码与配置层面的只读核查（rg 计数、关键文件阅读、引用关系追踪）。凡写“未验证”即表示未做线上/登录态实测，**不写“通过”**。线上行为、登录态交互、性能数据由 B/C 线负责。
- 生产 Supabase 项目以任务书为准：`class-youth-archive2`；旧项目 `class-youth-archive` 为回滚副本，本线未以其为目标。

## 1. 全站架构地图

### 1.1 四站总览

| 站 | 域名 | 仓库/目录 | 技术栈 | 部署 |
|---|---|---|---|---|
| 主站 | `https://qianzhi.pw` | `2407734521m-lgtm/qznb`（`~/workspace/qznb`），`src/` | React 18 + Vite + HashRouter + Framer Motion + Supabase JS | GitHub Pages（`.github/workflows/deploy.yml`：push main → `npm ci` → `npm run typecheck` → `npm run build` → upload-pages-artifact → deploy-pages；`concurrency: pages, cancel-in-progress: true`）；Cloudflare 代理 `qianzhi.pw` → Pages；`vite.config.ts:6` `base: './'` |
| 管理后台（新） | `https://admin.qianzhi.pw` | `2407734521m-lgtm/qznb-admin`（`~/workspace/qznb-admin`），Vue | Vue 3 + 自研 Art Design Pro 风格壳 | GitHub Pages（`qznb-admin/.github/workflows/deploy.yml`），独立部署，与主站彻底分开 |
| 管理后台（旧，仍在主站仓内） | `https://admin.qianzhi.pw`（同一域名，见 §1.3 冲突点） | 同主站仓 `src/pages/Admin.tsx` + `src/pages/admin/*` + `src/components/Admin*.tsx` | React（与主站同一 bundle） | **同一份主站 dist**：`src/main.tsx:53-54` 按 hostname 精确匹配 `admin.qianzhi.pw` 挂载 `AdminShell`，否则挂载主站 `App`。即旧后台与主站共用一次 Pages 部署 |
| 音乐站 | `https://music.qianzhi.pw` | 主站仓内 `music/`（Folia 子模块 + overlays + worker） | Folia（上游 chthollyphile/folia-major，AGPL-3.0）+ Cloudflare Worker + Static Assets | Cloudflare Workers（`music/wrangler.jsonc`：Worker 名 `qianzhi-music`，`main: ./folia/worker/index.ts`，`assets.directory: ./folia/dist`，`run_worker_first: ["/api/*"]`，custom_domain `music.qianzhi.pw`）；`.github/workflows/deploy-music.yml`（push main 默认只发预览，手动选 production 才上生产域） |
| 电台站 | `https://radio.qianzhi.pw` | 主站仓内 `radio/`（Mineradio v2.2.0 渲染层搬运，GPL-3.0） | 单页静态站（`public/index.html` 1981 行 + `public/js/modules/` 11 组）+ Cloudflare Worker 翻译层 | Cloudflare Workers（`radio/wrangler.jsonc`：Worker 名 `qianzhi-radio`，`main: ./worker/index.mjs`，`assets.directory: ./public`，`run_worker_first: ["/api/*"]`，custom_domain `radio.qianzhi.pw`）；`.github/workflows/deploy-radio.yml`（改动 `radio/**` 推 main 自动部署） |
| 静态独立页（主站 dist 内） | `https://qianzhi.pw/signature/`、`/realworld/`、`/app/*` | 主站仓 `public/signature/index.html`（动态签名，Vara.js）、`public/realworld/`（视觉识别，TFLite）、`public/app/*.apk` + `musicdl-version.json` | 纯静态 HTML/JS，不走 React 路由 | 随主站 dist 一起部署；`public/404.html` 为品牌版 404（5 秒回 `#/home`，PHASE 1 FIX-1） |
| 附属独立站（不在本次四站内，但主站生态提及） | `https://love.qianzhi.pw`（情侣问答）、`https://cards.qianzhi.pw`（圣诞贺卡） | 独立仓（`xiaochen-quiz` 等），**不在 `~/workspace/qznb` 内** | — | 未纳入本次代码清点，只在 §1.4 跨站表里记一笔 |

### 1.2 主站部署链（请求路径）

```
用户浏览器 ──▶ Cloudflare（qianzhi.pw / www.qianzhi.pw）
    ├─ 页面/静态资源 ──▶ GitHub Pages（qznb dist，HashRouter，base './'）
    │     └─ 非 hash 路径 404 ──▶ public/404.html（品牌 404，5 秒回 #/home）
    ├─ /api/* 同源反代 ──▶ Cloudflare Worker qznb-api ──▶ Supabase（api.qianzhi.pw）
    │     （src/lib/supabase.ts:3-14：qianzhi.pw / www.qianzhi.pw / admin.qianzhi.pw 时
    │      supabaseBaseUrl = 同源 /api，不走跨域预检；其他域名走 VITE_SUPABASE_URL 环境变量；
    │      Worker 注入的 window.__SUPABASE_URL 优先级最高）
    └─ Supabase Auth / Postgres / RLS / RPC / Realtime / Storage / Edge Functions
          （生产项目 class-youth-archive2；见 §5 后端清点）
```

关键点：

- **HashRouter**（`src/main.tsx:222`：`<HashRouter><AuthProvider>`）：所有路由均为 `#/...`；刷新不 404；根 `/` → `#/home`（`src/App.tsx:1496`）。
- **双树挂载**：`src/main.tsx:225` `{isAdminHost ? <AdminShell /> : <QianzhiIslandProvider><App /></QianzhiIslandProvider>}`；`isAdminHost` 为 hostname 精确等于 `admin.qianzhi.pw`（`main.tsx:54`）。主站与旧后台同一 bundle、同一部署产物，按域名二选一挂载。
- **会话隔离**：`src/lib/supabase.ts`：`admin.qianzhi.pw` 用独立 storageKey `qznb-admin-auth-v1`，主站用默认 key；两域登录态互不干扰。
- **构建门禁**：Pages 部署跑 `typecheck` + `build`；另有 `check:styles`、`check:admin-styles`、`check:admin-security`、`check:priority-fixes` 四个脚本检查（`package.json`），但部署 workflow 只跑了前两项。
- **并发取消**：`deploy.yml` 的 `cancel-in-progress: true`——推送密集时新推送会取消正在跑的部署（已知教训，见 AGENTS.md 2026-11-21 条）。

### 1.3 架构级冲突/断点（先列结论，细节见各节）

| # | 断点 | 位置 | 说明 |
|---|---|---|---|
| A-ARCH-1 | **同一域名两个后台实现并存** | `qznb/src/main.tsx:53-54,74` vs `qznb-admin/` | 旧后台（React，28 页签，`Admin.tsx`）仍随主站 dist 构建、按域名挂载；新后台（Vue，`qznb-admin`）独立部署。`admin.qianzhi.pw` 实际指向哪一份由 DNS/Pages 配置决定（记忆称 2026-12-19 20:25 已切向新后台），但旧实现未下线、未删除。两套后台共用同一 Supabase 项目与同一批 RPC/表，功能重叠且会继续漂移。 |
| A-ARCH-2 | **主站 `/admin` 路由是死路由** | `src/App.tsx:210-214` | `AdminRoute()` 无条件 `<Navigate to="/" replace />`（用户 2026-11-07 定：后台只在 admin.qianzhi.pw 打开）。但 `App.tsx:1339` 在未登录 + `/admin` 时仍渲染 `AdminLogin`（早期返回在 Routes 之前），登录成功后又被 `AdminRoute` 踢回 `/home`——登录入口可达、登录后无处可去（旧后台入口实际在 `main.tsx` 的 `AdminShell`，不在 App 路由里）。 |
| A-ARCH-3 | **音乐站与主站会话不互通** | `music/DEPLOYMENT.md` | 同一 Supabase Auth 用户池，但音乐站会话存独立本地键 `qznb-music-auth-v1`，无 SSO；每站需单独登录。主站灵动岛用 iframe + postMessage 桥（只同步播放态，不传凭证）。 |
| A-ARCH-4 | **电台站依赖音乐站 API，且主站无任何入口指向电台** | `radio/worker/index.mjs:12`；主站 `src/` 内 `radio.qianzhi.pw` 0 处 | 电台 Worker 把 `/api/*` 翻译到 `https://music.qianzhi.pw/api/netease`；音乐站挂掉则电台站核心功能全挂。主站无任何链接指向 `radio.qianzhi.pw`，电台主站也无回主站链接（仅下载页有 2 处）。 |
| A-ARCH-5 | **Folia 版本漂移** | `music/FOLIA_UPSTREAM.md:3-6` vs `music/folia/package.json:12` | 文档 pin v0.7.27（commit `4a545c96…`），检出包为 0.7.28，未见升 pin 记录。 |
| A-ARCH-6 | **本地工作树与 live main 分叉** | 见 §0 | 本报告所有结论以分叉工作树为准；live main 多 133 提交（含液态玻璃 1–3 批、工单 #55 第 1–4 批等），以 live main 复核前不得把本报告结论直接套到线上。 |

### 1.4 跨站数据流

| 流向 | 通道 | 内容 | 凭证 |
|---|---|---|---|
| 主站 → Supabase | 同源 `/api`（Cloudflare Worker `qznb-api` 反代）或直连 `VITE_SUPABASE_URL` | Auth / PostgREST / RPC / Realtime / Storage | anon key（前端）+ 用户 JWT；service_role 只在 Edge Function/迁移侧 |
| 主站 → 音乐站 | iframe（灵动岛 `MusicIsland.tsx:24-25`，`MUSIC_URL`）+ postMessage 桥 `music/overlays/QianzhiEmbedBridge.tsx:14-32` | 曲目元数据/播放态/进度/播放控制命令 | 不传任何会话凭证；仅允许父源 `https://qianzhi.pw` 与 `https://www.qianzhi.pw`（exact origin + `event.source` 校验，协议 version 1） |
| 音乐站 → 主站 | 同上 postMessage 桥回传 | 播放态回传；连不上时给“另开音乐站”回退 | 同上 |
| 音乐站 → Supabase | 直连（同一项目） | Auth（账号行登录，邮箱 + 用户名登录 Edge Function） | 独立会话键 `qznb-music-auth-v1` |
| 音乐站 → 网易云/QQ/酷狗等 | Worker 适配层（`music/worker/netease-api-adapter.mjs`，`/api/netease`，52 条 allowlisted 路由；`folia/worker/qq.ts`，`/api/qq/*`） | 搜索/播放地址/歌词/扫码登录 | 登录 Cookie 存浏览器 session，不落服务端 |
| 电台站 → 音乐站 | Worker 翻译层 `radio/worker/index.mjs:12`（`XEAPI_BASE = https://music.qianzhi.pw/api/netease`） | 全部网易云 API 调用 | 网易云 Cookie 由电台访客浏览器持有（`mr_session`，HttpOnly） |
| 电台下载页 → Supabase | Worker 同源代理 `/api/dl/site-login`、`/api/dl/site-refresh` | 本站账号校验（验 token，不直连 supabase.co） | publishable key 在 Worker 服务端验 token；网易云凭证首次扫码确认绑定后 AES-GCM 加密存 `public.netease_account_links` |
| 新后台 → Supabase | 直连（同一项目） | 与旧后台同一批表/RPC | 待 qznb-admin 子报告补 RPC 清单 |
| 主站 → 新后台 | 顶栏链接 `https://admin.qianzhi.pw/`（`src/App.tsx:1477,1480`，仅 `isAdmin` 时渲染） | 跳转 | 无 token 传递；新后台独立登录 |
| 主站 → 情侣问答/圣诞贺卡 | 未在主站 `src/` 内发现链接（`love.qianzhi.pw` / `cards.qianzhi.pw` 0 处，见 §2.5） | — | — |

## 2. 主站路由穷举（`src/App.tsx:1496-1545`，HashRouter）

共 **47 条**路由定义（含 `/` 与 `*` 兜底），其中业务路由 45 条。可达性判定：Dock 四栏 / 顶栏 / 长按快捷面板 / 发现页卡片 / 个人中心快捷入口 / 代码内 `nav()`/`to=`/`NavLink` / 深链直访。凡只在代码里存在、无任何导航入口、只能靠手输 hash 到达的，标“深链可达、无入口”。

### 2.1 路由总表

| # | 路由 | 页面组件 | 入口 | 身份 | 备注 |
|---|---|---|---|---|---|
| 1 | `/` | `<Navigate to="/home" replace />` | 根直访 | 全部 | PHASE 1 PASS |
| 2 | `/home` | `Home.tsx`（372 行） | Dock 首页；顶栏；游客壳内 NavLink | 游客（GuestHome）/成员（Home） | 首页帖子墙 + hero + 发动态 + 邀请 + 跑马灯 + 公告；2026-12-19 定只显示帖子（PR #1136 在 live main，本树无） |
| 3 | `/board` | `Board.tsx` | 长按面板“公告”；顶栏 TABS；游客 nav（开关开时） | 全部 | 公告列表；无 `/board/:id` 详情路由，正文 inline 展示（PHASE 3 唯一 NOT_IMPLEMENTED） |
| 4 | `/explore` | `Explore.tsx`（180 行） | Dock 发现；顶栏 | 成员 | 发现页：问答置顶卡 + 互动体验 3 卡 + 创作空间 2 卡 |
| 5 | `/music` | 空 `<div className="qz-music-route-anchor" aria-hidden="true" />` | 发现页“音乐”卡（`Explore.tsx:78-80`，`to: '/music'`） | 成员 | **占位路由**：只渲染空 div，真实音乐在灵动岛 iframe 里（`MusicIsland.tsx`）。PHASE 1 PARTIAL 沿用；本树复核仍成立。`isMusicPage` 判定沉浸页（无顶栏/Dock，`App.tsx:505-506`） |
| 6 | `/topics` | `Topics.tsx` | **无入口**（全仓 `nav('/topics')` / `to="/topics"` 0 处；仅路由定义与 `isTabActive` 的 `/explore` 归属列表提及） | 成员 | 深链可达、无入口。需确认是否为历史/预留页 |
| 7 | `/fate-notebook` | `FateNotebook.tsx` | **无入口**（同上 0 处；仅 `isTabActive` 的 `/explore` 归属列表提及） | 成员 | 深链可达、无入口。沉浸页 |
| 8 | `/particle-flower` | `ParticleFlower.tsx` | 发现页“指尖生花”卡（`Explore.tsx:39`） | 成员 | 沉浸页（`isBloomPage`） |
| 9 | `/air-ink` | `AirInk.tsx` | 发现页“空中书写”卡（`Explore.tsx:48`） | 成员 | 沉浸页 |
| 10 | `/love-wall` | `LoveWall.tsx`（622 行） | 长按面板“表白墙”；游客 nav（开关开时）；MeHub 搜索跳转 `?mine=1` | 游客（只读，`GuestLoveWall.tsx`）/成员 | 先发后审；抽卡模式无举报/删除入口（lineA F6，旧结论） |
| 11 | `/questions` | `QuestionBox.tsx` | 发现页置顶卡（`Explore.tsx:112`）；MeHub 搜索跳转 | 成员 | 匿名提问 |
| 12 | `/questions/:id` | `QuestionBox.tsx`（同组件） | 问题详情深链 | 成员 | 与 `/questions` 共组件 |
| 13 | `/songs` | `SongWall.tsx` | 长按面板“歌声墙” | 成员 | 歌声墙投稿/播放 |
| 14 | `/daily` | `Daily.tsx`（`PostList section='daily'`） | 长按面板“日常”；游客 nav；MeHub 搜索跳转 | 游客（只读）/成员 | 日常动态流 |
| 15 | `/members/:id` | `Member.tsx` | 成员头像/名字点击；MeHub“我的主页”快捷入口 | 成员（游客点“认识成员”被锁，引导登录） | 个人主页；`/members/:id` 无成员列表页（成员列表页 PR #462 已下线，不恢复） |
| 16 | `/feed` | `Discover.tsx`（38 行，feed/albums 双 tab） | 顶栏/Dock 间接（`isTabActive` 未把 `/feed` 算进发现栏）；游客 nav“动态”；GuestHome 快捷卡 | 游客（只读，`GuestPosts`）/成员 | 动态页 + 相册 tab。注意：`src/pages/Feed.tsx`（6 行，`PostList section='feed'` 包装）**未被 App 路由使用**，只被 `Discover.tsx:3` import——`/feed` 实际渲染的是 Discover，不是 Feed |
| 17 | `/albums` | `<Navigate to="/feed" replace state={{ openTab: "albums" }} />` | MeHub“我的相册”/“去相册看看”；`/me` 快捷入口 | 成员 | 重定向路由，无独立页面 |
| 18 | `/albums/:id` | `AlbumDetail.tsx` | 相册内点击 | 成员 | 相册详情 |
| 19 | `/friends` | `Friends.tsx`（1397 行） | Dock 私聊；顶栏 | 成员 | 私信列表（nazmul 像素版 Telegram 搬运，PR #1143 在 live main；本树为 chatscope + chatcn 混合，见 §4.5 备注） |
| 20 | `/messages` | `<Navigate to="/friends" replace />` | — | 成员 | 历史重定向路由，无独立页面 |
| 21 | `/chat/:cid` | `Chat.tsx`（3304 行，本树） | 私信列表点会话；`nav('/chat/…')` 5 处 | 成员 | 会话页（chatscope）。注意：live main 12-12 时 Chat.tsx 约 6600+ 行，本树 3304 行——本树大幅落后于 live main，私信结论以 live main 为准需复核 |
| 22 | `/timeline` | `Timeline.tsx` | 长按面板“回忆” | 成员 | 时间线 |
| 23 | `/timeline/:uid` | `Timeline.tsx`（同组件） | 他人时间线深链 | 成员 | 与 `/timeline` 共组件 |
| 24 | `/me` | `MeHub.tsx`（428 行） | Dock 我的；顶栏 | 成员 | 个人中心总枢 |
| 25 | `/me/content` | `MeContent.tsx` | MeHub 统计卡/快捷入口 | 成员 | 我的内容管理 |
| 26 | `/me/edit` | `MyProfile.tsx`（包 `.me-compact`） | MeHub 快捷入口“编辑资料”（`?sec=base`） | 成员 | 编辑资料 |
| 27 | `/me/posts` | `MePosts.tsx` | MeHub 统计卡 | 成员 | 我的动态 |
| 28 | `/me/favorites` | `MeFavorites.tsx` | MeHub（收藏入口） | 成员 | 我的收藏 |
| 29 | `/me/greetings` | `MeGreetings.tsx` | MeHub 快捷入口“我的留言” | 成员 | 我的留言（Greetings 收件箱） |
| 30 | `/me/notifications` | `MeNotifications.tsx` | 长按面板“消息”；MeHub | 成员 | 我的通知 |
| 31 | `/me/feedback` | `MeFeedback.tsx` | MeHub（反馈入口） | 成员 | 我的反馈 |
| 32 | `/me/account` | `MeAccount.tsx` | MeSettings 内跳转 | 成员 | 账号安全 |
| 33 | `/me/settings` | `MeSettings.tsx` | MeHub 设置按钮 | 成员 | 设置总页（灵动岛预览、App 下载面板、已读回执开关等；lineB F1–F3 旧结论待复核） |
| 34 | `/me/settings/passkey` | `MePasskey.tsx` | 设置页内 | 成员 | 通行密钥管理 |
| 35 | `/me/settings/privacy` | `MePrivacy.tsx` | 设置页内；`nav()` 1 处 | 成员 | 隐私设置 |
| 36 | `/me/settings/devices` | `MeDevices.tsx` | 设置页内 | 成员 | 设备管理 |
| 37 | `/me/settings/general` | `MeGeneral.tsx` | 设置页内 | 成员 | 通用设置（字体大小等；PHASE 3 FIX-3-1 修过刷新失效） |
| 38 | `/me/settings/notifications` | `MeNotifySettings.tsx` | 设置页内；`nav()` 1 处 | 成员 | 通知设置 |
| 39 | `/me/growth` | `MeGrowth.tsx` | MeHub（成长入口） | 成员 | 成长/徽章 |
| 40 | `/greetings` | `Greetings.tsx` | `nav('/greetings')` 1 处；MeHub 搜索跳转 | 成员 | 留言墙（与 `/me/greetings` 我的留言是两页） |
| 41 | `/capsule` | `Capsule.tsx` | `isTabActive` 的 `/explore` 归属列表提及；MeHub 快捷入口未见（`meQuickEntries.ts` 无 capsule） | 成员 | **疑似无入口**：全仓 `nav('/capsule')` / `to="/capsule"` 0 处。时光胶囊。需复核入口（可能在发现页/MeHub 其他按钮文案里以 state 跳转） |
| 42 | `/calendar` | `MemoryCalendar.tsx` | MeHub 快捷入口“内容日历” | 成员 | 内容日历 |
| 43 | `/wishes` | `Wishes.tsx` | **无入口**（`nav('/wishes')` / `to="/wishes"` 0 处；仅 `isTabActive` 未列入任何栏） | 成员 | 深链可达、无入口。心愿墙 |
| 44 | `/events` | `Events.tsx` | MeHub 快捷入口“活动”；`nav('/events')` 1 处 | 成员 | 活动（加载失败无重试入口，lineA F4 旧结论） |
| 45 | `/hot` | `HotSnippets.tsx` | MeHub 快捷入口“热门特效”；发现页“热门特效”卡（`Explore.tsx:57`） | 成员 | 热门特效 |
| 46 | `/admin` | `AdminRoute()` → 无条件回 `/` | — | — | **死路由**，见 §1.3 A-ARCH-2。旧后台真实入口在 `main.tsx` 的 `AdminShell`（域名挂载），不在 App 路由里 |
| 47 | `*` | `<Navigate to="/home" replace />` | 任意未知 hash | 全部 | SPA 内 404 兜底（PHASE 1 PASS） |

**路由计数**：47 条定义；其中有明确导航入口 41 条（含 2 条重定向 `/albums`、`/messages` 与 1 条死路由 `/admin`）；**无入口、仅深链可达 5 条**：`/topics`、`/fate-notebook`、`/capsule`（疑似）、`/wishes`，另 `/music` 为占位空 div（有入口、无内容）；**重复/影子实现 2 组**：`/feed`（Discover）vs `Feed.tsx`（未被路由使用，仅被 Discover import）；`/greetings` vs `/me/greetings`（两页并存，职责分工见 §4）。

### 2.2 游客壳路由（`src/pages/GuestBrowse.tsx:228-234`，独立内嵌 `<Routes>`）

游客态不走主站 App 路由，走 GuestBrowse 自己的内嵌路由（5 条 + 兜底）：

| 路由 | 组件 | 条件 |
|---|---|---|
| `/home` | `GuestHome`（hero + 快捷卡 + GuestPosts + 公告栏） | 恒可达 |
| `/feed` | `GuestPosts section='feed'` | 恒可达 |
| `/daily` | `GuestPosts section='daily'` | 恒可达 |
| `/love-wall` | `GuestLoveWall` 或 `GuestUnavailable` | 需 `site_config.guest_show_love_wall = true`，否则显示“暂未开放游客浏览” |
| `/board` | `GuestBoard` 或 `GuestUnavailable` | 需 `site_config.guest_show_announcements = true`，否则同上 |
| `*` | → `/home` | 兜底 |

游客顶栏（`GuestBrowse.tsx:198-215`）：首页/动态/日常 + 条件渲染的表白墙/公告；游客无 Dock、无顶栏搜索、无 `/me`、无私信。游客登录弹窗为 `Login` 组件的 modal 版（`GuestBrowse.tsx:242-265`）。

**注意**：记忆称 PR #1138 修过“游客进不去演示页 `/liquid-glass`”（GuestBrowse 白名单没加），但本树既无 `/liquid-glass` 路由、GuestBrowse 内也无白名单常量——该修复在 live main，本树无此页。另记忆称演示页返回 fallback 撞 MEMBERS ONLY——本树 GuestBrowse 内无 MEMBERS ONLY 文案（rg 0 处），属 live main 产物。

### 2.3 未登录态的特殊屏（非路由，由 `site_config` 开关控制，`src/App.tsx:1339-1377`）

| 屏 | 触发条件 | 组件 |
|---|---|---|
| 管理员登录页 | 未登录 + 路径 `/admin` | `AdminLogin`（早期返回，见 A-ARCH-2） |
| 重置密码页 | URL 带重置 code（`pwReset`） | `ResetPassword`（`App.tsx:221-259`，`supabase.auth.updateUser`） |
| 维护页 | `site_config.maintenance = 'true'` 且无通行码 | `MaintenanceScreen`（登录态/游客态/未登录态三路均有；`/admin` 不受影响） |
| 公开落地页 | 未登录 + `skip_login_screen = 'true'` | `PublicLanding` |
| 登录关闭页 | 未登录 + `close_login_entry = 'true'` | `LoginClosedScreen`（登录入口关闭时只留游客入口） |
| 登录页 | 未登录默认 | `Login`（全屏表单，PR #1046；`siteConfig.close_login_entry` 控制是否显示） |
| 游客入口 | `guest_browse_available = true` 且 `guest_entry_visible = true` | `GuestNicknameDialog` → `enterGuest(nickname, 分钟数, epoch)` |

### 2.4 发现页入口清单（`src/pages/Explore.tsx:28-100`）

| 分组 | 卡片 | 目标 |
|---|---|---|
| 置顶 | 匿名提问 | `/questions` |
| 互动体验 | 指尖生花 | `/particle-flower` |
| 互动体验 | 空中书写 | `/air-ink` |
| 互动体验 | 热门特效 | `/hot` |
| 创作空间 | 动态签名 | 外链 `https://qianzhi.pw/signature/`（`public/signature/index.html`） |
| 创作空间 | 音乐 | `/music`（占位空 div，见 §2.1 #5） |

发现页另有下拉刷新 `handleRefresh`（`Explore.tsx:88-90`），实为 500ms 空等——**假刷新**（无任何数据重拉）。

### 2.5 全仓外链清点（`src/` 内 `https://*.qianzhi.pw`）

| 外链 | 出现位置 | 备注 |
|---|---|---|
| `https://admin.qianzhi.pw/` | `src/App.tsx:1477,1480`（顶栏，仅 `isAdmin`） | 新/旧后台共用域名，实际指向由部署配置决定 |
| `https://qianzhi.pw/signature/` | `src/pages/Explore.tsx:78` | 动态签名静态页 |
| `https://music.qianzhi.pw` | `src/components/MusicIsland.tsx:24-25`（iframe） | 灵动岛嵌音乐站 |
| `https://qianzhi.pw/` | `radio/public/download.html:1054,1222`（电台下载页注册引导） | 电台 → 主站 |
| `radio.qianzhi.pw` | 主站 `src/` 内 **0 处**；“电台”二字 **0 处** | 主站无电台入口（A-ARCH-4） |
| `love.qianzhi.pw` / `cards.qianzhi.pw` | 主站 `src/` 内 **0 处** | 情侣问答/圣诞贺卡未在主站挂入口（或入口在发现页动态配置里，未验证） |
| `/jobs`（招聘站） | 主站 `src/` 内 **0 处**（仅一处测试文件含 "jobs" 字样，与招聘无关） | **本树无招聘站**。记忆称 2026-11-28 上线 `/jobs`、`/jobs/status` 与后台招聘管理——本树已无任何痕迹，疑似已移除或从未进本分支；需以 live main 复核 |

### 2.6 旧后台页签（`src/pages/Admin.tsx:62-89`，`TABS_ALL`，28 个）

> 旧后台只在 `admin.qianzhi.pw` 域名下经 `main.tsx` 的 `AdminShell` 挂载；主站 `/admin` 路由是死路由（§1.3）。新后台（Vue，`qznb-admin`）的页签清单见子报告（qznb-admin 清点），两套后台的页签对照待 B 线汇总。

| id | 名称 | 仅超管 |
|---|---|---|
| overview | 总览 | 否 |
| analytics | 数据分析 | 是 |
| backups | 备份与恢复 | 是 |
| release | 版本发布 | 是 |
| appCenter | 应用管理 | 否 |
| accounts | 账号管理 | 是 |
| invite | 邀请码 | 否 |
| moderate | 审核 | 否 |
| reviewCenter | 审核中心 | 否 |
| loveWall | 表白墙 | 否 |
| authorizedRequests | 开盒队列 | 否 |
| songWall | 歌声墙 | 否 |
| musicDownloads | 音乐下载记录 | 否 |
| bulkEmail | 批量邮件 | 否 |
| communication | 沟通中心 | 否 |
| notifications | 通知中心 | 否 |
| feedback | 反馈 | 否 |
| game | 段位 | 否 |
| board | 公告 | 否 |
| events | 活动 | 否 |
| logs | 日志 | 否 |
| mySecurity | 账户安全 | 否 |
| security | 安全防护 | 是 |
| approvals | 审批中心 | 是 |
| system | 安全与监控 | 是 |
| guestAccess | 游客管理 | 否 |
| settings | 设置 | 是 |
| test | 测试 | 是 |

PHASE 4（2026-11-21）已核：28 页签中 3 个曾无入口（reviewCenter、musicDownloads、communication）由 FIX-4-1 补进 `NAV_GROUPS`；“全站通知中心”死链由 FIX-4-1 补 notifications 页签。本树 `Admin.tsx:62` 的 `TABS_ALL` 与 `AdminWorkspace.tsx:20` 的 `NAV_GROUPS` 是否仍一致，**未逐项复核**（B 线安全/导航复核项）。

## 3. 功能清单（按任务书二的 15 类）

状态口径：**有链路** = 页面 + 入口 + 后端调用（表/RPC/Storage）在本树代码中均存在；**断点** = 任一环节缺失或经旧审计证实有问题；**未验证** = 代码存在但未做线上/登录态实测，不写“通过”。旧审计结论标注出处（PHASE 2/3/4、lineA、lineB）并注明是否在本树复核。

### 3.1 注册、登录、退出、身份验证

| 功能 | 页面/组件 | 后端 | 身份差异 | 状态 |
|---|---|---|---|---|
| 用户名/QQ 邮箱注册 | `src/pages/Login.tsx`（注册分支；`doReg` 死代码已由 PHASE 2 FIX-2-6 删除） | Supabase Auth（邮箱）+ `profiles` 行 | 未登录 | 有链路，未验证（提交未实测） |
| 用户名/QQ 邮箱登录 | `Login.tsx`；`src/lib/trustedLogin.ts`（信任设备）；`record_auth_login_failure` RPC（登录失败记录） | Supabase Auth；用户名→邮箱解析走 Edge Function（PHASE 2 结论：登录类解析走 Edge Function 服务器端调用，前端直调 `resolve_login_email` 已修） | 未登录 | 有链路，未验证 |
| 游客登录（仅浏览） | `GuestNicknameDialog.tsx` → `enterGuest(nickname, 分钟数, epoch)`；`App.tsx:1360-1372` | 纯前端会话（`guest_session_minutes` / `guest_session_epoch`，`site_settings`） | 未登录 | 有链路；游客会话过期时间显示存疑（PHASE 1 PARTIAL，旧结论） |
| 退出登录 | App 顶栏“退出”；Dock 长按面板“退出登录”（滑动确认 `slideConfirmDialog`）；`supabase.auth.signOut({ scope: 'local' })`（`App.tsx:1322`） | Auth signOut local | 成员 | 有链路；PHASE 2 FIX-2-2 已统一退出作用域为 local |
| 找回密码 | `Login.tsx` 内找回分支 + `ResetPassword`（`App.tsx:221-259`，邮件回跳 code → `supabase.auth.updateUser`） | Supabase Auth 邮件 | 未登录 | 有链路，未验证（PHASE 1 NOT_TESTED） |
| 邮箱验证 | Auth 邮件验证流程 | Supabase Auth | 未登录 | 有链路，未验证（PHASE 1 NOT_TESTED） |
| 通行密钥（Passkey） | `src/pages/MePasskey.tsx` | WebAuthn（`MePasskey`） | 成员 | 有链路，未验证；PHASE 2 结论：登录入口未上线、删除缺确认已由 FIX-2-8 补 |
| 二级 PIN（管理员） | `src/components/AdminSecondaryPassword.tsx`；`AdminLogin.tsx` | 管理员独立密码 + 二级 PIN + TOTP（改密码时） | 管理员 | 有链路，未验证；`my_role()` 对未完成二级 PIN 的管理员会话返回 member（已知口径，见 AGENTS.md 2026-12-06 条） |
| 信任设备/记住设备 | `trustedLogin.ts`；`MeDevices.tsx`（设备管理） | `known_devices` / `login_device_events`（工单 #55 第 2 批对方设计，live main；本树需复核是否存在） | 成员 | 本树未复核——`known_devices` 在本树迁移/代码中的存在性待查 |
| 维护模式通行码 | `MaintenanceScreen`（`App.tsx`，`maintenance_access_codes_enabled`） | `site_settings` + 维护邮箱订阅（工单 #55 第 1 批，live main） | 全部 | 有链路，未验证 |

### 3.2 用户资料、个人主页、个人中心

| 功能 | 页面/组件 | 后端 | 状态 |
|---|---|---|---|
| 个人主页 | `src/pages/Member.tsx`（`member_detail` RPC；`relationship_state`、`member_video` RPC；好友/拉黑/举报） | `profiles`、`avatars`、`reports` | 有链路；旧结论：举报去重仅成员举报有（lineA F7），“同时发送邮件提醒”复选框拉黑时仍显示（lineA F5），第 11 个兴趣标签上限已修（FIX-2-5） |
| 个人中心总枢 | `src/pages/MeHub.tsx`（428 行；统计卡 + 8 快捷入口 `src/lib/meQuickEntries.ts:16-23` + 受限横幅 `MeHub.tsx:538-620`） | `profiles` 等 11 处 `from()` | 有链路；旧结论：表白 pending 文案已修（FIX-3-2） |
| 编辑资料 | `src/pages/MyProfile.tsx`（`submit_intro_video`、`set_my_profile_title` RPC；头像裁剪 `AvatarCropper.tsx`） | `profiles`、`avatars` 桶 | 有链路，未验证 |
| 我的动态/内容/收藏/留言/通知/反馈 | `MePosts` / `MeContent` / `MeFavorites` / `MeGreetings` / `MeNotifications` / `MeFeedback` | `posts`、`favorites`、`greetings`、`notifications`、`feedbacks` | 有链路；旧结论：“我的评论”无列表、各列表 50/100 条上限无分页（PHASE 3 未修项，产品决策待定） |
| 成长/徽章 | `src/pages/MeGrowth.tsx`（`get_my_growth_summary`、`clear_game_profile` RPC） | `game_profiles` | 有链路，未验证 |
| 账号安全 | `src/pages/MeAccount.tsx` | Auth + `profiles` | 有链路；旧结论：两套改密 UI 未统一、改密码验旧密码未补（PHASE 2 未修项） |
| 设置（通用/隐私/通知/设备/通行密钥） | `MeSettings` / `MeGeneral` / `MePrivacy` / `MeNotifySettings` / `MeDevices` / `MePasskey` | `profiles`、`profile_privacy`、`profile_notification_preferences`、`userPreferences`（本地） | 有链路；**断点 2 处（lineB 旧结论，本树未复核）**：F3“发送已读回执”开关是假功能（Chat 从不读该开关）；F5 隐私开关保存失败不回滚 |
| 定位分享 | `App.tsx` GPS 分享（`resolveApproximateRegion` / `saveSharedRegion`，镇级显示）+ `get_my_shared_region` RPC | `profiles` 地区字段 | 有链路，未验证 |

### 3.3 首页、动态信息流、发布动态

| 功能 | 页面/组件 | 后端 | 状态 |
|---|---|---|---|
| 首页 | `src/pages/Home.tsx`（372 行；hero + 帖子墙 + 公告 + 邀请 + 跑马灯） | `posts`（`section='feed'`）、`board_messages`、`love_wall_posts` | 有链路；**断点 2 处（lineA 旧结论）**：F1 被隐藏动态无标识（首页与动态页口径不一致）；F2 首页 5 分钟内存缓存不随发帖失效 |
| 动态流 | `src/pages/Discover.tsx` + `src/components/PostList.tsx`（878 行）+ `Feed.tsx`（影子包装，见 §2.1） | `posts`、`post_likes`、`comments`、`media` | 有链路；旧结论：点赞失败静默已修（FIX-2-10）；好友视图失败静默（lineA F8）；举报无去重（lineA F7）；发布配图无大小预检（lineA F3） |
| 发布动态 | `PostList.publish()`（`uploadMediaWithProgress`，`src/lib/media.ts`） | `posts` insert + `media` 桶（50MB 上限） | 有链路；断点：发布路径无客户端大小预检（lineA F3） |
| 日常流 | `src/pages/Daily.tsx`（`PostList section='daily'`）+ 下拉刷新（换 key 重挂载） | `posts`（`section='daily'`） | 有链路；PHASE 2 FIX-2-11 已补下拉刷新 |
| 动态搜索 | PostList 内搜索横条 | `posts` 查询 | 有链路；FIX-2-11 已补“清除搜索”按钮 |
| 点赞/评论/收藏 | PostList 内 | `post_likes`、`comments`、`favorites` | 有链路，未验证 |
| 帖子印象投票 | `create_post_impression_poll` / `cast_post_impression_vote` RPC（Chat.tsx 内亦有调用） | 待查 | 有链路，未验证 |

### 3.4 发现页及其子功能

见 §2.4。子功能：匿名提问（`/questions`）、指尖生花（`/particle-flower`，纯前端手势互动，`ParticleFlower.tsx`）、空中书写（`/air-ink`）、热门特效（`/hot`，`bump_hot_snippet_view` RPC + `hot_snippets` 表）、动态签名（外链静态页）、音乐（占位空 div，见 §2.1 #5）。**断点**：发现页下拉刷新是 500ms 空等（`Explore.tsx:88-90`，无数据重拉）；音乐卡片指向占位路由。

### 3.5 私聊、群聊、消息搜索、消息发送

| 功能 | 页面/组件 | 后端 | 状态 |
|---|---|---|---|
| 私信列表 | `src/pages/Friends.tsx`（1397 行，本树） | `my_conversations`、`my_group_conversations`、`my_friends`、`friend_requests`、`my_blocked_members` RPC | 有链路；本树为 chatscope + chatcn 混合实现——**注意**：记忆称 2026-12-19 PR #1143 已改抄 nazmul 像素版（Roshan 整套 + MUI 全删），该改动在 live main，**本树无**。私信结论以 live main 为准需复核 |
| 会话页 | `src/pages/Chat.tsx`（3304 行，本树；live main 约 6600+ 行） | `messages`、`conversation_members`、`message_reactions`、`mark_conversation_read` 等 20+ RPC（见 §3.6） | 有链路；**断点（lineB F3/F4 旧结论，本树未复核）**：已读回执开关假功能；被禁言用户在私信页无前置提示 |
| 好友申请/管理 | Friends.tsx（`send_friend_request`、`respond_friend_request`、`withdraw_friend_request`、`remove_friend`、`block_member`、`unblock_member` RPC） | 同上 | 有链路，未验证 |
| 群聊创建/管理 | `create_group_conversation`、`add_group_members`、`remove_group_member`、`rename_group_conversation`、`transfer_group_ownership`、`leave_group_conversation`、`get_group_conversation_details` RPC | 同上 | 有链路；群语音入口已由 PHASE 2 FIX-2-1 补（群聊资料页“加入群语音”按钮），登录态未验证 |
| 消息搜索 | `search_conversation_messages` RPC（lineB 盘点通过） | 同上 | 有链路，未验证 |
| 全局搜索 | `src/components/GlobalSearch.tsx`（App 顶栏“⌕ 搜索”按钮，`App.tsx:1478`） | 多表聚合搜索 | 有链路；PHASE 1 BLOCKED（登录态未验证）；搜索盲区/部分失败静默（PHASE 1 旧结论）；测试 mock 修复 PR #1149 在 live main |
| 全部已读 | Friends.tsx `L1575-1623`（lineB 旧行号）无条件调 `mark_conversation_read` | 同上 | 有链路；受 lineB F3 牵连（是否应受“发送已读回执”开关约束需定夺） |

### 3.6 图片、语音、视频、文件等消息类型

| 类型 | 组件/实现 | 后端 | 状态 |
|---|---|---|---|
| 图片 | `ChatVideoPlayer` / `MessageContent` 分支；`Chat.tsx` 图片预览/下载 | `chat-media` 桶（50MB + 33 个 MIME，PHASE 2 FIX-2-12） | 有链路，未验证 |
| 语音 | `ChatAudioWaveform.tsx`、`ChatVoiceDraftPreview.tsx`、`src/lib/chatVoiceRecording.ts` | `chat-media` 桶 | 有链路，未验证 |
| 视频 | `ChatVideoPlayer.tsx` | `chat-media` 桶 | 有链路，未验证 |
| 文件 | `MessageContent` 文件分支 + 下载进度 | `chat-media` 桶 | 有链路，未验证 |
| 撤回/编辑/转发 | `edit_chat_message` / `delete_chat_message` / `forward_chat_message` RPC | `messages` | 有链路；旧结论：`forward_chat_message` 是 SECURITY DEFINER 未调禁言检查、被禁言用户经转发仍可能发消息（AUDIT.md 附带发现，待定夺）；撤回图片直链残留（PHASE 2 未修项） |
| 消失消息 | `set_disappearing_mode` RPC + `cleanup_expired_messages` RPC | `messages` | 有链路，未验证 |
| 隐形消息/阅后即焚 | `InvisibleInk.tsx` | 前端呈现 | 有链路；文案已校准不冒充端到端加密（记忆） |
| 消息特效/拍一拍 | `MessageEffectsPicker.tsx`、`src/lib/chatMessageEffect.ts`、`imessageTapbacks.ts` | `message_reactions` | 有链路，未验证 |
| 语音/视频通话 | `src/lib/call.tsx`、`groupCall.tsx`、`QianzhiCallIslandActivity.tsx`、`QianzhiGroupCallIslandActivity.tsx` | 待查（无 TURN 跨网通话，PHASE 2 未修项） | 有链路（入口已补）；跨网通话能力未验证 |

### 3.7 表白墙、歌声墙、相册、时间线

| 功能 | 页面/组件 | 后端 | 状态 |
|---|---|---|---|
| 表白墙 | `src/pages/LoveWall.tsx`（622 行；`love_wall_published`、`register_love_wall_media_upload`、`love_wall_media_paths_referenced` RPC） | `love_wall_posts`、`love_wall_comments`、`media` | 有链路；断点：抽卡模式无举报/删除入口（lineA F6）；举报无去重（lineA F7）；首页墙隐藏标识缺失（lineA F1） |
| 歌声墙 | `src/pages/SongWall.tsx`（`song_wall_published`、`create_song_audio_upload` RPC；`song_posts`） | `song_posts` + `song_audio` 桶 | 有链路；PHASE 3 FIX-3-5 已补 FLAC 白名单；FIX-3-9 已修失败提示与删除顺序 |
| 相册 | `src/pages/Album.tsx`（列表，`albums` + `album_photos`）+ `AlbumDetail.tsx`（详情）+ `Discover.tsx` albums tab | `albums`、`album_photos`（`deleted_at` 列，PHASE 3 FIX-3-11） | 有链路；旧结论：批量上传说明不清已修（FIX-3-7）；历史遗留非 `<uid>/` 前缀照片本人删会被前缀校验拦住（lineA F9，边缘） |
| 时间线 | `src/pages/Timeline.tsx`（`member_detail` RPC；`timelines`） | `timelines` | 有链路；PHASE 3 FIX-3-6 已补正文 2000 字校验与他人页标题兜底 |

### 3.8 心愿、时光胶囊、活动、公告

| 功能 | 页面/组件 | 后端 | 状态 |
|---|---|---|---|
| 心愿墙 | `src/pages/Wishes.tsx`（`wishes` 表；`member_directory` RPC） | `wishes` | 有链路；**无入口路由**（见 §2.1 #43）；PHASE 3 FIX-3-3 已修加载失败误导空态 + `post()` busy 锁 |
| 时光胶囊 | `src/pages/Capsule.tsx`（`time_capsules`、`capsule_reads`） | `time_capsules` | 有链路；**疑似无入口**（见 §2.1 #41）；**安全断点（PHASE 3 未修项）**：`tc_sel` 隐私缺口——简单加门控会藏掉锁信封 UI，正确修法是 RPC 只返元数据，需另立方案等用户定夺 |
| 活动 | `src/pages/Events.tsx`（`events`、`event_regs`；`member_directory` RPC） | `events`、`event_regs` | 有链路；断点：加载失败无重试入口（lineA F4）；PHASE 3 FIX-3-3 已修取消报名 error 判定 |
| 公告 | `src/pages/Board.tsx`（`board_messages`、`board_reads`；`my_role`、`member_directory` RPC） | `board_messages` | 有链路；无详情路由（PHASE 3 唯一 NOT_IMPLEMENTED，不影响阅读）；游客公告受 `guest_show_announcements` 开关控制 |
| 留言墙 | `src/pages/Greetings.tsx`（`greetings`、`profiles`、`reports`） | `greetings` | 有链路，未验证 |
| 匿名提问 | `src/pages/QuestionBox.tsx`（`member_directory` RPC；匿名提问子栏） | 待查 | 有链路；旧后台 Moderate 的匿名提问子栏曾无渲染分支，已由 PHASE 4 FIX-4-3 补 |
| 内容日历 | `src/pages/MemoryCalendar.tsx` | 待查 | 有链路（MeHub 快捷入口），未验证 |
| 话题 | `src/pages/Topics.tsx`（`profiles`、`posts` 各 1 处查询） | `posts` | 有链路；**无入口路由**（见 §2.1 #6） |

### 3.9 游戏称号

| 功能 | 页面/组件 | 后端 | 状态 |
|---|---|---|---|
| 游戏称号展示 | `Member.tsx` 身份区徽章；`GamePicker.tsx` | `game_profiles` | 有链路；live main 有液态玻璃徽章修复（PR #1155），本树无 |
| 段位审核/撤销 | 旧后台 `src/pages/admin/GameTab.tsx`（`game_profiles`） | `game_profiles` | 有链路；PHASE 4 FIX-4-4 已修“撤销已审核必失败”（改前端直改表，不动函数） |
| 成长统计 | `MeGrowth.tsx`（`get_my_growth_summary` RPC） | `game_profiles` | 有链路，未验证 |

### 3.10 音乐播放、播放列表、播放器状态

主站内音乐 = 灵动岛 iframe 嵌音乐站（`src/components/MusicIsland.tsx`，757 行；`MUSIC_URL`/`MUSIC_ORIGIN`；`src/lib/island/*` 活动调度）。主站本身无独立播放器页面（`/music` 为空 div，见 §2.1 #5）。音乐站功能 20 项见音乐站子报告（§6.1 汇总）：播放控制、歌词、搜索、本地曲库、歌单、队列、收藏、FM、多平台登录、免费曲库、AI 主题、手势、嵌入桥、千栀账号行、音频缓存、导入导出、同步客户端、命令面板等。**断点**：网易云游客播放未验证（上游匿名 400、测试曲 URL null/404）；QQ 扫码通道无 Durable Object binding 时只宣告微信；同步服务端未包含；酷我/咪咕适配器未启用。

### 3.11 电台及其相关功能

电台站功能 17 项见电台站子报告（§6.2 汇总）：3D 场景播放器、搜索、播放地址/试听判定、歌词、歌单/专辑/歌手详情、红心收藏、网易云扫码登录、封面/音频代理、播客搜索、3D 歌单架/视觉预设/DIY、本地节拍分析、听歌统计/scrobble、隐藏下载页（`radio.qianzhi.pw/download.html`，本站账号登录 + 网易云扫码 + 逐曲 `playable=true && trial=false` 校验 + 下载日志）。**断点**：主站无任何入口（A-ARCH-4）；13 项未开放/占位（QQ/酷狗/汽水/Spotify 音源、评论空列表、播客热门/详情、天气电台、Cuefield 混音、桌面专属 5 件套等）；电台 Worker 强依赖音乐站 API。

### 3.12 灵动岛、全局活动状态与相关动画

| 功能 | 组件 | 状态 |
|---|---|---|
| 灵动岛本体 | `src/components/MusicIsland.tsx`（757 行）+ `src/components/QianzhiIsland*.tsx`（音乐/通话/下载/上传/导航/提醒/任务抽屉）+ `src/lib/island/*`（调度、几何、指标）+ `QianzhiIslandProvider`（`main.tsx:225`） | 有链路；硬约束：展开卡上限 248、药丸均衡器 5 根、队尾播完宽限 5 秒收回、电量岛只上软件版（记忆）。lineB F1 旧结论：设置页预览与真岛内部布局不一致、文案失实 |
| 全局活动状态 | `src/lib/sitePresence.ts`（`member_presence` upsert 心跳，Admin.tsx 与主站共用 Presence channel）；在线人数三数（当前在线/登录实时连接/游客在线，PR #1112 live main） | 有链路，未验证 |
| 广播/推送叫醒 | `src/components/BroadcastPopup.tsx` + `AdminBroadcast.tsx`（`admin_broadcasts`、`broadcast_receipts`、`broadcast_templates`；`broadcast-wake` 频道轻信号） | 有链路；软件公告与催办未接信号，靠轮询（记忆） |
| 全站通知 | `MeNotifications.tsx` + `AdminNotificationCenter.tsx`（`notifications`） | 有链路；PHASE 4 FIX-4-1 已补旧后台通知中心页签 |
| Dock | `src/App.tsx:1552-1660`（四栏 + 长按玻璃快捷面板 + 未读红点 + 液态玻璃 Dock `src/components/liquid-glass-dock/*`、`FloatingDock.tsx`） | 有链路；**本次审计不改 Dock**（任务书明令）。旧结论：Dock 桌面底部遮挡（PHASE 1 BLOCKED，`.wrap` 留白 40px < Dock 占用约 72px） |
| 开场动画/转场 | `IntroAnimation.tsx`、`GuideCarousel.tsx`、路由转场（`AnimatePresence mode="wait"`，`App.tsx:1488`） | 有链路；性能影响由 B 线评估 |

### 3.13 管理后台全部功能与管理入口

旧后台 28 页签见 §2.6；新后台（Vue）页签与路由见 qznb-admin 子报告（待补入 §6.3）。管理入口：

| 入口 | 位置 | 状态 |
|---|---|---|
| 顶栏“管理后台”链接 | `src/App.tsx:1477,1480`（仅 `isAdmin`） | 有链路，跳 `https://admin.qianzhi.pw/` |
| 主站 `/admin` | 死路由（§1.3 A-ARCH-2） | 登录入口可达、登录后回首页 |
| `admin.qianzhi.pw` 域名挂载 | `src/main.tsx:53-54`（旧后台 `AdminShell`） | 有链路；与新后台域名冲突（A-ARCH-1） |
| 管理版 App | `public/app/qingchun-dangan-admin.apk`（旧名“青春档案”残留，见 §4） | 静态文件，未验证版本 |
| 给栀的工单 | 旧后台“消息与反馈”分组（仅超管）；hook 每分钟查单 + cron 5 分钟兜底 | 有链路（记忆）；本树未逐项复核 |

### 3.14 各站点之间的数据交互与状态同步

见 §1.4 跨站数据流表。同步缺口：

- 音乐站与主站：播放态经 postMessage 单向桥同步，**账号/收藏/歌单不同步**（各站独立会话与本地存储）。
- 电台站与主站：下载页经 `/api/dl/*` 校验本站账号，但**网易云绑定需用户首次扫码确认**，换设备需手动“从本站账号恢复登录”。
- 新旧后台：共用同一 Supabase 项目与同一批表/RPC，**无版本协调机制**；一方的迁移/字段改动直接影响另一方。
- 主站与 App（H5 壳/原生 Compose）：同 Supabase/同账号同数据；版本检查走 `public_app_downloads()`（SECURITY DEFINER）与 `native_app_releases` 表 + `public_native_app_update()` RPC（记忆；本树未复核）。

### 3.15 其他隐藏/辅助/历史功能

| 功能 | 位置 | 状态 |
|---|---|---|
| 动态签名 | `public/signature/index.html`（Vara.js 手写动画；中/韩/日/阿音译；导出真 MP4） | 有链路（发现页外链）；拼音表 303 字，表外字不支持（记忆） |
| 真实世界视觉识别 | `public/realworld/index.html`（EfficientDet Lite0 TFLite + wasm） | 静态页存在；PHASE 1 NOT_TESTED（未在线打开） |
| 命运笔记本 | `src/pages/FateNotebook.tsx`（纯前端抽签，无后端调用） | 有链路；**无入口路由**（§2.1 #7） |
| 指尖生花/空中书写 | `ParticleFlower.tsx` / `AirInk.tsx`（纯前端互动） | 有链路（发现页） |
| 邀请码 | 旧后台 `InviteTab.tsx`（`invite_codes`） | 有链路；权限口径待定（PHASE 4 未修项） |
| 开盒队列 | 旧后台 `AdminAuthorizedRequests.tsx`（`authorizedRequests`） | 有链路，未验证 |
| 维护模式邮箱订阅 | 工单 #55 第 1 批（live main；本树未见对应迁移/代码，需复核） | 本树未复核 |
| 招聘站（/jobs） | **本树无任何痕迹**（§2.5） | 疑似已移除或从未进本分支；需以 live main 复核 |
| 音乐下载 App | `public/app/qianzhi-musicdl.apk` + `musicdl-version.json`；隐藏下载页 `radio.qianzhi.pw/download.html` | 静态文件存在，未验证版本 |
| 微信/QQ 机器人、X 搬运、抖音 | 不在 `qznb` 仓内（独立脚本/cron） | 不在本次代码清点范围 |

## 4. 链路断点 Top 10（本线结论，按影响排序）

> 断点定义：前端有入口/按钮、但后端、路由或跨站环节缺失，导致功能不可用或表现与承诺不符。旧审计已报的断点标注出处，不重复展开根因（见原文）。

| # | 断点 | 位置 | 证据 | 影响 |
|---|---|---|---|---|
| 1 | **同一域名两个后台并存，新旧实现会继续漂移** | `main.tsx:53-54` vs `qznb-admin/` | 旧后台 28 页签仍随主站 dist 构建并按域名挂载；新后台独立部署；两套共用同一批表/RPC，无版本协调 | 架构级：改一处可能只生效于其中一套；用户看到的后台取决于 DNS/Pages 配置而非代码 |
| 2 | **主站 `/admin` 死路由：登录入口可达、登录后无处可去** | `App.tsx:210-214` + `App.tsx:1339` | `AdminRoute()` 无条件回 `/`；但未登录 + `/admin` 时早期返回渲染 `AdminLogin` | 未登录用户在主站打开 `#/admin` 会看到管理员登录页，登录成功后被踢回首页 |
| 3 | **时光胶囊 `tc_sel` 隐私缺口未修** | `Capsule.tsx`；`time_capsules` RLS | PHASE 3 未修项：简单加门控会藏掉锁信封 UI，正确修法是 RPC 只返元数据，需另立方案等用户定夺 | 安全：胶囊内容可见性口径与 UI 承诺不一致 |
| 4 | **“发送已读回执”开关是假功能** | `MeSettings.tsx:1180-1186` vs `Chat.tsx` `markReadSoon` | lineB F3：开关只写 `prefs.chat.sendReadReceipts`，发送侧无条件调 `mark_conversation_read`；唯一读取点是显示侧 `showReadReceipts` | 隐私：用户以为关了回执实际没关；修法需先核 RPC 是否把“清自己未读”与“写回执位”合一 |
| 5 | **`/music` 是占位空 div，发现页“音乐”卡片点进去是空白沉浸页** | `App.tsx:1499`；`Explore.tsx:78-80` | 路由只渲染 `<div aria-hidden="true" />`；真实音乐在灵动岛 iframe 里 | 发现页音乐入口名不副实；游客态回 `#/home`（PHASE 1 PARTIAL） |
| 6 | **5 条路由无任何导航入口（深链可达）** | `/topics`、`/fate-notebook`、`/wishes`、`/capsule`（疑似）、`/music`（占位） | 全仓 `nav()`/`to=` 0 处（§2.1） | 功能被遗忘：心愿墙、时光胶囊、话题、命运笔记本用户无法从界面到达 |
| 7 | **招聘站 `/jobs` 在本树完全消失** | 全仓 rg `jobs` 0 处（§2.5） | 记忆称 2026-11-28 上线 `/jobs`、`/jobs/status` 与后台招聘管理；本树无路由、无页面、无组件 | 需以 live main 复核：是已移除、移仓，还是本分支落后 |
| 8 | **电台站无主站入口，且强依赖音乐站 API** | 主站 `src/` 内 `radio.qianzhi.pw` 0 处；`radio/worker/index.mjs:12` | 电台全部网易云调用经 `music.qianzhi.pw/api/netease` 翻译；音乐站挂则电台核心功能全挂 | 可用性：单点依赖；用户只能靠直输网址到达电台 |
| 9 | **被禁言/受限用户在私信页无前置提示** | `Chat.tsx` 全文 `restriction`/`my_account_status`/`chat_mute` 0 命中 | lineB F4：发送是否拦全看后端 RLS；前端不读状态、不禁用输入框 | 体验/权限：用户打完字点发送才拿到后端报错（若后端真拦）或直接发出（若后端没拦） |
| 10 | **首页两处缓存/标识断点** | `Home.tsx:155-166`（5 分钟内存缓存）；帖子墙渲染 | lineA F1+F2：被隐藏动态无标识；发完动态/表白回首页 5 分钟内看不到新内容（`homeCache` 不随发帖失效） | 体验/审核：作者与管理员在首页无法分辨被下架内容；发帖后“消失”感 |

其他已确认断点（旧审计，本树未复核是否已修，以 live main 为准）：
- 发现页下拉刷新是 500ms 空等（`Explore.tsx:88-90`）——本次新发现，未见于旧审计。
- App 下载面板“重开面板会再拉一次”是假承诺（lineB F2：`appLoadStartedRef` 失败不复位）。
- 隐私开关保存失败不回滚（lineB F5）。
- 活动页加载失败无重试入口（lineA F4）。
- 表白墙抽卡模式无举报/删除入口（lineA F6）。
- 举报去重不一致（lineA F7：仅成员举报有 pending 去重）。
- 好友视图好友列表失败时静默只显示自己帖子（lineA F8）。
- 相册历史遗留非 `<uid>/` 前缀照片本人删会被拦（lineA F9，边缘）。
- 动态发布配图无客户端大小预检（lineA F3）。
- 灵动岛设置页预览与真岛布局不一致、文案失实（lineB F1）。
- `forward_chat_message` 未调禁言检查（AUDIT.md 附带发现）。
- 旧后台 7 项 FAIL 已由 PHASE 4 FIX-4 全修（登录态待验证）。

## 5. 与旧审计的关系：重叠与新增

### 5.1 旧审计覆盖（本线不再重复逐项盘点）

| 旧审计 | 基线 | 覆盖 | 本线复用方式 |
|---|---|---|---|
| PHASE 1（`AUDIT_PHASE_1.md`，648 行） | main `54d3dd4`（2026-11-18） | 网站基础、导航、公共页面、游客态、404、错误边界（40 项） | 路由表与游客壳结论直接沿用；凡本树已变的（如 `/liquid-glass` 不存在）已在 §2.2 注明 |
| PHASE 2（`AUDIT_PHASE_2.md`，274 行） | 同上 | 账号与社交（130 项：账号 39、内容互动 39、好友私信 52） | 功能表 §3.1/3.3/3.5/3.6 沿用其逐项结论；FIX-2 12 项已修的在本树代码中抽查仍在 |
| PHASE 3（`AUDIT_PHASE_3.md`，277 行） | 同上 | 个人中心与扩展功能（177 项） | §3.2/3.7/3.8 沿用；FIX-3 11 项已修的抽查仍在 |
| PHASE 4（`AUDIT_PHASE_4.md`，367 行） | 同上 | 管理员后台（268 项） | §2.6/§3.13 沿用；FIX-4 7 项已修的抽查仍在（`TABS_ALL` 28 项与 FIX-4-1 的 notifications 页签均在） |
| lineA 2026-12-12 | live main PR #1028 | 首页/动态/发现/表白墙/活动/成员/相册（86 项，F1–F10） | §4 Top 10 引用 F1/F2/F3/F4/F5/F6/F7/F8/F9；F10（未在本报告展开，见原文） |
| lineB 2026-12-12 | live main PR #1025 | 私信/我的/设置/字体/Dock/灵动岛（52 项，F1–F5） | §4 引用 F1/F2/F3/F4/F5 |
| audit-phase5-work/ | — | 独立服务、移动应用与部署链路（`apps-deploy-audit.md`、`music-station-audit.md`、`signature-audit.md`，PHASE 5 未开始） | 本线音乐站/电台站子报告为独立新做，未沿用其草稿结论 |

### 5.2 本线新增（旧审计未覆盖或本树新发现）

1. **本地工作树与 live main 分叉的基线声明**（§0）：133 提交落后 + 29 提交超前 + 24 文件未提交——旧审计均以单一 main 基线为准，未遇到此情况。
2. **架构地图**（§1）：四站部署链、同源 `/api` 反代、双树挂载、会话隔离、跨站数据流全表——旧审计 PHASE 5 未开始，本线首次成表。
3. **主站 47 条路由全表 + 可达性判定**（§2.1）：5 条无入口路由（`/topics`、`/fate-notebook`、`/wishes`、`/capsule` 疑似、`/music` 占位）为本次新发现；`/feed`（Discover）vs `Feed.tsx` 影子实现为本次新发现。
4. **游客壳内嵌路由全表**（§2.2）：5 条 + 兜底，含开关条件——旧审计只核了游客页面可达，未列内嵌路由表。
5. **发现页假刷新**（`Explore.tsx:88-90`，500ms 空等）——本次新发现。
6. **`/jobs` 招聘站本树完全消失**（§2.5）——本次新发现，需 live main 复核。
7. **`/admin` 死路由与 `AdminLogin` 早期返回的矛盾**（A-ARCH-2）——旧审计 PHASE 1 记为 BLOCKED（代码矛盾 A-S1），本线在本树代码上精确定位到 `App.tsx:210-214` 与 `App.tsx:1339` 两处。
8. **音乐站/电台站完整清点**（§6.1/§6.2）：20 + 17 项功能、19 项未实现/占位、8 个跨站链接点、Folia 版本漂移、电台对音乐站的单点依赖——旧审计 PHASE 5 未做，本线首次成表。
9. **旧后台 28 页签全表**（§2.6）与新后台对照待补（qznb-admin 子报告）。
10. **主站外链全表**（§2.5）：主站无电台/情侣问答/圣诞贺卡入口——本次新发现。

### 5.3 旧结论·本树已漂移（旧审计结论在本树代码上不再成立，需以 live main 复核）

| 旧结论 | 漂移说明 |
|---|---|
| PHASE 1：`/music` 游客态回 `#/home`、登录态空白 | 本树 `/music` 仍为空 div，但登录态行为（是否空白）未变；漂移在于 live main 的灵动岛 iframe 已是主要音乐入口，本树 `MusicIsland.tsx` 是否与 live main 一致未逐行比对 |
| lineB：`Chat.tsx` L6596 等行号 | 本树 `Chat.tsx` 仅 3304 行（live main 约 6600+ 行），lineB 的行号全部失效；结论本身（F3/F4）需在 live main 上重新定位 |
| 记忆：私信已改抄 nazmul 像素版（PR #1143） | 本树 `Friends.tsx` 仍为 chatscope + chatcn 实现，无 nazmul 痕迹；该改动在 live main，本树无 |
| 记忆：液态玻璃演示页 `/liquid-glass` 与 1–3 批落地 | 本树无 `/liquid-glass` 路由、无 `src/components/liquid-glass/` 目录（只有 `liquid-glass-dock/`）；全部在 live main |
| 记忆：工单 #55 第 1–4 批（维护邮箱订阅、登录异常提醒、成员分群、审批流程图） | 本树未见对应迁移/代码（`known_devices` 等表是否存在待 Supabase 子报告确认）；全部在 live main |
| 记忆：在线人数三数（PR #1112）、首页只显示帖子（PR #1136） | 本树 `Home.tsx` 仍含 hero/发动态/邀请/跑马灯/公告等多段；PR #1136 在 live main |

## 6. 分站清点汇总（子线报告摘要，全文见各子线回传）

### 6.1 新管理后台 qznb-admin（Vue 3 + 自研 Art Design Pro 壳）

- **路由 52 条**：静态 6 条（`/auth/login`、`/403`、`/:pathMatch(.*)*` 404 兜底、`/500`、`/outside`、`/outside/iframe/:path`，`src/router/routes/staticRoutes.ts`；hash 路由 `createWebHashHistory`）+ 动态 46 条（7 个父级分组 + 38 个子页 + 隐藏单页 `/system/user-center`，`src/router/modules/dashboard.ts`、`admin.ts`、`index.ts`；动态挂载经 `RouteRegistry` + `MenuProcessor`）。
- **动态路由分组**：`/dashboard`（console）；`/admin/pending`（审核中心、表白墙、歌声墙、段位、审核、反馈、审批中心、开盒队列）；`/admin/members`（成员管理、邀请码、账户安全）；`/admin/messaging`（沟通中心、广播、通知中心、批量邮件、给栀的工单、情侣问答）；`/admin/content`（公告、活动、内容管理、音乐下载记录、音乐共享账号、招聘管理、圣诞贺卡后台）；`/admin/workbench`（数据分析、运营指挥台）；`/admin/system`（应用管理、原生版发布管理、软件点击统计、版本发布、备份与恢复、日志、安全防护、安全与监控、游客管理、设置、测试）。仅超管子页 13 个。
- **菜单 45 项**（7 分组 + 38 子页，R_SUPER 视角）：菜单即路由派生，无独立 NAV_GROUPS 配置；后端菜单接口 `/api/v3/system/menus` 未启用（`VITE_ACCESS_MODE = frontend`），角色过滤只在前端做，后端权限依赖 RLS/RPC 自身。
- **有路由无菜单入口 7 条**：全部 6 条静态路由 + `/system/user-center`（`isHide: true`，仅顶栏头像菜单可达）。
- **有菜单无路由 0 条**；但**快速入口 `src/config/modules/fastEnter.ts` 11 项中有 8 项指向未注册路由**（`Analysis`、`Chat`、`Register`、`ForgetPassword`、`Fireworks`、`ChangeLog`、`Pricing`、`ArticleComment`），宽屏 ≥1200px 下点按会落到 404 兜底——新后台断点。
- **孤儿视图 47 / 134**：根因是 9 个 Art Design Pro 演示路由模块文件存在但从未被 import（`article.ts`、`examples.ts`、`exception.ts`、`help.ts`、`result.ts`、`safeguard.ts`、`system.ts`、`template.ts`、`widgets.ts`），其视图（文章/示例/模板/组件/仪表盘演示页/注册/忘记密码等）全部无入口；但构建仍经 `import.meta.glob('../../views/**/*.vue')` 打包进 dist。
- **RPC 90 个去重 / 157 调用点**；直读表 37 个（`profiles` 29、`site_settings` 16、`board_messages` 12、`admin_broadcasts` 11、`posts` 10…）。无 realtime channel 调用。Storage 仅 `avatars` 桶签名 URL。
- **部署**：`pnpm build`（`vue-tsc --noEmit && vite build`）→ GitHub Pages；`base: VITE_BASE_URL`，生产为 `./`；`public/` 无 CNAME，`admin.qianzhi.pw` 指向不在仓库内。
- **与主站关系**：同一对环境变量名（`VITE_SUPABASE_URL` / `VITE_SUPABASE_ANON_KEY`，各自 GitHub Secrets 注入）；同源 `/api` 回退逻辑与主站一致；会话隔离（独立 storageKey `qznb-admin-auth-v1`）；是否同一 Supabase 项目本地无法最终核实（变量名、注入方式、同源回退三者一致，强指向同一项目）。
- **新旧后台对照缺口**：旧后台 28 页签（§2.6）vs 新后台 38 子页——新后台多出情侣问答、招聘管理、圣诞贺卡后台、运营指挥台、原生版发布管理、软件点击统计、音乐共享账号、内容管理等 8+ 页；旧后台的 `test`、`mySecurity` 等在新后台有对应项。两套后台的页签一一对照与功能等价性**未逐项核对**，列为 B 线复核项。另注意：新后台 `recruit`（招聘管理）存在，而主站 `/jobs` 在本树已消失（§2.5）——招聘站前端入口缺失、后台管理仍在。

### 6.2 音乐站 music.qianzhi.pw（Folia + Worker）

- **部署**：Cloudflare Workers + Static Assets（`music/wrangler.jsonc`：Worker `qianzhi-music`，`main: ./folia/worker/index.ts`，`assets.directory: ./folia/dist`，`run_worker_first: ["/api/*"]`，custom_domain `music.qianzhi.pw`）；push main 默认只发预览，手动选 production 才上生产域。
- **结构**：`music/folia/`（Git 子模块，上游 chthollyphile/folia-major；文档 pin v0.7.27，检出 0.7.28，见 A-ARCH-5）；`music/overlays/QianzhiEmbedBridge.tsx`（唯一 overlay，189 行）；`music/worker/`（5 文件：网易云适配、免费曲库、同步代理）；`music/scripts/`（34 个 `.mjs` 构建期 overlay）；`music/vendor/lark/`、`vendor/listen1/`（抄来的手势组件与五平台适配器）。
- **路由**：SPA 单入口，无 URL 路由；视图靠内部状态切换（Home / PlayerPanel / UnifiedPanel tabs）。
- **功能 20 项**：播放控制、歌词（含 AI 分段）、多平台在线搜索、本地曲库、歌单、队列、收藏、首页推荐、FM、多平台账号登录（网易云/ QQ /酷狗/Spotify/Apple Music/Navidrome/波点/汽水/YouTube Music/飞牛）、免费曲库（Internet Archive CC/公有领域）、AI 主题生成、封面取色背景+可视化、移动端手势、主站嵌入桥、千栀账号行、音频缓存、歌词导入导出、同步客户端、命令面板/快捷键。
- **未实现/占位 6 项**：同步服务端未包含（需另建 Worker + D1 + `SYNC_TOKEN`）；酷我/咪咕适配器未启用；Jamendo 需另配 secret；网易云游客播放未验证（匿名 400、测试曲 URL null/404）；QQ 扫码通道无 Durable Object binding 时只宣告微信；上游 TODO/FIXME 5 处（本站自有代码 0 处）。
- **后端**：网易云 XEAPI 4.41.1（`/api/netease`，52 条 allowlisted 路由；Cookie 存浏览器 session）；QQ `/api/qq/*`（Durable Object `QqQrChannel`）；免费曲库 `/api/free-music/*`；AI 主题调 Gemini/OpenAI；Supabase Auth 同一用户池、会话独立（`qznb-music-auth-v1`，无 SSO）。

### 6.3 电台站 radio.qianzhi.pw（Mineradio v2.2.0 搬运）

- **部署**：Cloudflare Workers + Static Assets（`radio/wrangler.jsonc`：Worker `qianzhi-radio`，`main: ./worker/index.mjs`，`assets.directory: ./public`，`run_worker_first: ["/api/*"]`）；改动 `radio/**` 推 main 自动部署。
- **结构**：`public/index.html`（1981 行，唯一入口）+ `public/js/modules/`（11 组）+ `public/download.html`（隐藏下载页，`noindex`）+ `worker/index.mjs`（1892 行，静态托管 + `/api/*` 翻译层）+ `tests/`（2 个 Node 内置测试）。
- **功能 17 项**：3D 场景播放器、搜索、播放地址/试听判定、歌词、歌单/专辑/歌手详情、红心收藏、网易云扫码登录、封面/音频代理（含 Range）、播客搜索、3D 歌单架/视觉预设/DIY、本地节拍分析、听歌统计/scrobble、隐藏下载页（本站账号登录 + 网易云扫码 + 逐曲 `playable=true && trial=false` 校验 + 下载日志 + 网易云跨设备同步）。
- **未实现/占位 13 项**：QQ/酷狗/汽水/Spotify 音源、播客 DJ 服务端节拍分析、节拍图磁盘缓存、听歌 journal、评论（空列表）、新建网易云歌单、播客热门/详情/节目列表、天气电台、Cuefield 自动混音、桌面专属 5 件套（入口由 `radio-web-shim.js` 隐藏）。本站自有代码 TODO/FIXME 0 处。
- **关键依赖**：Worker 把 `/api/*` 翻译到 `https://music.qianzhi.pw/api/netease`（`radio/worker/index.mjs:12`）——电台站强依赖音乐站 API（A-ARCH-4）。

### 6.4 Supabase 后端（本地仓库 `supabase/`，只读，未连生产库）

- **迁移 127 个顶层 .sql**（`ls` 计 128 项含 `split/` 子目录；另 `split/part1–5.sql` 与 `001_init.sql` 内容重复，疑似拆分残留）；时间范围：`001_init.sql`（无时间戳，001–005 早期顺序编号）至 `20261121100000_musicdl_version_seed_correction.sql`（2026-11-21 10:00）；最近 20 个为 2026-11-14 至 2026-11-21 批次，以 `audit_phase2/3/4_*_drift_convergence` 收敛类收尾。**异常**：编号重复——`010_admin_role_null_guard.sql` 与 `010_song_wall.sql` 同号 010；`20261031115312_029_…` 与 `20261031120231_029_…` 同号 029。
- **RPC 定义 163 个 public schema 去重函数名**（另 20 个私有 schema 内部辅助函数；`create function` 原始匹配 169 个去重名，剔除 7 个 schema 名误捕）。完整清单见子线报告 §2（按字母序 163 个，含 `admin_*` 46 个、`my_*`、`member_*`、登录流、内容审核等）。
- **Edge Function 9 个**：`admin-bulk-email`、`dev-feedback`、`email-dispatch`、`friend-request-email`、`group-call-token`（LiveKit）、`location-reverse-geocode`、`maintenance-notify`、`qq-avatar-import`、`username-login`（用户名登录服务端入口）。
- **表 76 张**（`create table` 去重；含已被 `20261118120000_drop_overseas_videos.sql` 删除的 `overseas_*` 5 张——“迁移里定义过”≠“生产库现存”）。
- **Storage 桶 5 个 insert 定义**：`avatars`（2MB，仅图片）、`media`（10MB）、`chat-media`（15MB，后收敛迁移改为 50MB 并加 avif）、`song-audio`（20MB，仅音频）、`site-assets`；另 `videos` 桶仅在策略中引用 1 次、**无 insert 定义**（疑似经控制台建桶或随 overseas 视频下线残留）。
- **前端 RPC 调用去重 119 个**（全 `src` 字面量；`.rpc(` 调用点 184 处；仅 `src/lib` 范围 4 个，全部有定义）。
- **疑似断点 5 个（前端调、本地迁移里无定义）**：
  1. `bump_page_view`（`VisitCounter.tsx:23`）——`supabase/` 内零提及；
  2. `get_page_views`（`VisitCounter.tsx:22`）——同上，访问计数器整功能疑似无后端；
  3. `public_admin_app_update`（`main.tsx:114`、`App.tsx:409` 三元切 `public_admin_app_update` / `public_app_update`，仅后者有定义——管理版更新检查分支会失败）；
  4. `withdraw_friend_request`（`Friends.tsx:679`、`Member.tsx:140`）——近似名仅有 `send/respond/friend_requests`；
  5. `clear_game_profile`（`MyProfile.tsx:184`）——仅见于迁移 `016_member_data_rpc_privacy.sql:8-9` 的 grant/revoke，无 CREATE 定义（定义可能只存在于生产库、未落本地迁移，或已被删）。
- **迁移定义了但前端无调用 48 个**：多数为 Edge Function 内部调用、触发器、策略辅助函数，属正常；真正可疑的是 `join_class` / `join_with_code` / `username_available` / `submit_anonymous_question` 等用户侧入口（需核是走 Edge Function 还是已废弃）。
- **Realtime 订阅 9 处**（7 种频道名模式）：通知角标（`App.tsx:775`）、会话消息（`Chat.tsx:785`）、输入状态（`Chat.tsx:854`）、收件箱（`Friends.tsx:461`）、通话会话/收件箱/忙线/拨号（`call.tsx:259/343/349/385`）、在线 presence（`sitePresence.ts:81`）。**未见记忆中推送叫醒用的 `broadcast-wake` 频道在 `src` 出现**——推送叫醒实现位置待 B 线核实（可能在 live main 或已改名）。

## 7. 总计数（本线）

| 指标 | 数字 |
|---|---|
| 站点 | 4（主站、新/旧后台同域、电台、音乐）+ 2 静态独立页（签名、视觉识别）+ 2 附属独立站（未纳入代码清点） |
| 主站路由 | **47 条**（业务 45 + `/` + `*` 兜底）；有明确入口 41 条；无入口仅深链可达 **5 条**（`/topics`、`/fate-notebook`、`/wishes`、`/capsule` 疑似、`/music` 占位）；重定向 2 条（`/albums`、`/messages`）；死路由 1 条（`/admin`） |
| 游客壳内嵌路由 | 5 条 + 兜底 |
| 旧后台页签 | 28 个（仅超管 9 个） |
| 新后台路由 | **52 条**（静态 6 + 动态 46）；菜单 45 项；有路由无菜单 7 条；快速入口 8/11 指向未注册路由；孤儿视图 **47 / 134** |
| 主站页面文件 | 47 个 `.tsx`（`src/pages/`）；组件 103 个 `.tsx`（`src/components/` 含子目录）；`src/lib` 56 个文件；CSS 86 个；测试 45 个；e2e 2 个 |
| 音乐站功能 / 未实现 | 20 / 6 |
| 电台站功能 / 未实现 | 17 / 13 |
| 跨站链接点 | **8 个**（主站→音乐 3、音乐→主站 2、电台→主站 2、电台→音乐 1；主站→电台 0） |
| 迁移 / RPC 定义 / Edge Function / 表 / 桶 | 127 / 163 public（+20 私有）/ 9 / 76 / 5（+`videos` 无定义引用 1 次） |
| 前端 RPC 调用去重 / 调用点 | 119 / 184 |
| Realtime 订阅点 | 9 处（7 种频道名） |
| 疑似 RPC 断点 | **5 个**（`bump_page_view`、`get_page_views`、`public_admin_app_update`、`withdraw_friend_request`、`clear_game_profile`） |
| 链路断点 Top 10 | 见 §4（另旧审计断点 12 项列于 §4 末尾） |
| 本线新增发现 | 10 项（见 §5.2） |
| 旧结论·本树已漂移 | 6 项（见 §5.3） |

## 8. 待复核项（本线未完成、需 live main 或 B/C 线接手）

1. 以 live main（`7176eb20`）复核本报告全部结论：本地工作树分叉 133 提交，液态玻璃 1–3 批、工单 #55 第 1–4 批、在线人数三数、首页只显示帖子、私信 nazmul 改版等均只在 live main。
2. `/capsule` 入口复核：全仓 `nav('/capsule')` 0 处，但可能经其他按钮文案/state 跳转，需逐按钮核查。
3. `/jobs` 招聘站去向：本树无痕迹，需确认是已移除、移仓，还是本分支落后；新后台 `recruit` 页签仍在。
4. 旧后台 `TABS_ALL`（28 项）与 `NAV_GROUPS` 是否逐项一致（PHASE 4 FIX-4-1 之后是否又漂移）。
5. 新旧后台 38 子页 vs 28 页签的一一对照与功能等价性。
6. RPC 断点 5 个的生产库实况：`bump_page_view` / `get_page_views` / `public_admin_app_update` / `withdraw_friend_request` 是否在生产库有定义未落盘；`clear_game_profile` 定义去向。
7. `join_class` / `join_with_code` / `username_available` / `submit_anonymous_question` 等 48 个“有定义无前端调用”RPC 中用户侧入口的实际调用方（Edge Function？已废弃？）。
8. 推送叫醒 `broadcast-wake` 频道在本树 `src` 中 0 命中——实现位置核实。
9. `known_devices` / `login_device_events`（工单 #55 第 2 批）与维护邮箱订阅（第 1 批）相关表/RPC 在本树是否存在。
10. `videos` 桶无 insert 定义的来源（控制台建桶？overseas 下线残留？）。
11. 新后台是否同一 Supabase 项目的实锤（部署环境比对 Secrets 或已部署站抓请求）。
12. 音乐站 Folia 升 pin（0.7.27 → 0.7.28）是否有记录。
13. 情侣问答/圣诞贺卡在主站的入口（本树 `src/` 内 0 处；可能在发现页动态配置或新后台 `coupleQuiz` / `cardsAdmin` 页签内）。
14. `VisitCounter` 访问计数器整功能（`bump_page_view` / `get_page_views` 无后端）的实际表现：线上是否静默失败。

---

*报告完。本线只读审计，未改任何代码与文件（除本报告文件本身）、未跑迁移、未写生产库、未改 Dock 与产品方向。*
