# qianzhi.pw 全站深度审计报告

- 审计日期：2026-12-20 01:46–02:05（Asia/Shanghai）
- 审计范围：主站 qianzhi.pw、管理后台 admin.qianzhi.pw（新 Vue + 旧 React）、音乐站 music.qianzhi.pw、电台站 radio.qianzhi.pw（含 wave.qianzhi.pw 顺带发现）
- 审计方式：只读。五线并行：A 架构与功能、 B 性能、 C 安全与数据、 D UI 与旧代码、 E 代码质量与构建。未改代码、未删文件、未跑迁移、未写生产库、未发帖/发消息/删数据、未执行任何漏洞利用、未伪造会话。
- 分线底稿：`workspace/goals/qianzhi-pw/hidden_files/audit-A-architecture-functions.md`、`audit-B-performance.md`、`audit-C-security-data.md`、`audit-D-ui-legacy.md`、`audit-E-quality-build.md`

## 0. 先读：本次审计的基线警告（结论口径全系于此）

**本次审计审的是本地分叉工作树，不是线上 live main。**

- 主站工作区 `~/workspace/qznb` 当前分支 `feat/feed-video-gif-support`，HEAD `ae3b0af`，另有 24 个文件未提交改动。
- 本地 HEAD 与 `origin/main` 已分叉：本地多 29 提交、落后 main 约 133–135 提交；迁移文件本分支 127 个，main 211 个（缺 84 个）；测试文件本分支 45 个，main 138 个。
- 因此：2026-12-12 之后合入 main 的内容（液态玻璃第 1–3 批、演示页修复、工单 #55 第 1–4 批、在线人数三数、私信 nazmul 改版等）在本树不存在或不完整。报告中凡标“本树无 / 待以 live main 复核”的项，**不得直接套到线上**。
- 同理，以下“缺失”类结论首先是分支落后所致，须先在 main / 生产库复核再定性：`/jobs` 在本树 0 命中、`broadcast-wake` 在本树 src 0 命中、5 个 RPC“前端调、本地迁移无定义”、13 张表“前端用、本地迁移无定义”、测试 329 与记忆中 1661 的差额。
- 新后台 `~/workspace/qznb-admin` 工作区也有 42 处未提交改动（含整个未追踪的 `src/views/admin/`），其构建失败（E 线）是 WIP 状态下的失败，**不能直接断定 main HEAD 也构建失败**，干净 HEAD 须另验。
- 安全线 C 的生产库结论不受此影响：C 线直接对生产库 `class-youth-archive2` 做了只读元数据查询（`information_schema` / `pg_policies` / `pg_proc`），P0 有生产实测证据。

## P0 立即处理项（1 项，报告正文前先说）

**C-01：任意注册成员可把自己改成 super_admin。**

- 证据（生产库只读查询，2026-12-20，未执行利用）：`authenticated` 对 `profiles` 拥有表级 UPDATE，18 列全授（含 `role`、`joined`、`id`、`created_at`、`intro_video_status`）；RLS 策略 `p_upd` 只限 `id = auth.uid()`、不限列；`profiles` 表上零触发器。仓库设计（`001_init.sql:63-67`）明明只授 8 列自助列并注释“普通用户无法自行提权”——生产已漂移。漂移线索：生产已应用迁移中有 `20261219_profiles_authenticated_update_grant`，仓库里没有任何 12 月迁移。
- 利用链（已逐环节用生产元数据证实，未执行）：直调 PostgREST 改自己 `role='super_admin'` → 调 `admin_set_secondary_password` 自设 6 位 PIN（该函数只认原始 `role`，不认 PIN 门控后的 `my_role()`）→ 调 `admin_verify_secondary_password` 验证 → `my_role()` 返回 `super_admin`，删号、改角色、发版、群发邮件、改全站设置全部畅通。
- 影响：10 个账号中任何 1 个普通成员账号被盗或恶意使用都可升级为超管；`profiles` 无 `updated_at` 列，直接改 `role` 不留审计行，**事后无法从库里判断是否已被利用过**。现状快照：`super_admin` 2 行、`member` 8 行，请核对 2 个超管是否为已知两人。
- 处理（需你点头后执行，本次未动手）：生产库收回表级授权再只授 9 列自助列（`display_name, age, personality, signature, bio, hobbies, avatar_path, theme, phone`），回读 `column_privileges` 验证，加触发器纵深防御与 CI 回归断言，补漂移迁移记录。不要改 `admin_login_is_admin()` 去调 `my_role()`（会造成 PIN 流程死锁）。详见 §E 与 §H 第 1 批。

## 执行摘要

- 规模（本树实测）：主站 src 397 文件 / 91,082 行；新后台 src 417 文件 / 约 86,392 行（含 mock 大 JSON）；音乐站 Folia 子模块 74 MB；电台 radio/wave 各约 7.5–8.1 MB。
- 构建（本树实测）：主站 `typecheck` 通过、 `build` 通过（4.61 s）、单测 45 文件 / 329 测试全过、样式契约两项通过；新后台 `build` 失败（卡在 `vue-tsc`，唯一错误 TS2307，见 §F）。
- 问题总数：P0 1 项、P1 约 25 项、P2 约 40 项、P3 约 20 项（含五线去重后的合并口径；旧审计 PHASE 1–4 与 12-12 两条补线已报的项凡本树复核仍成立的计入，不重复展开根因）。
- 卡顿根因不是单一瓶颈，是四层叠加：首屏 368 KB gzip（6 个 vendor 包全量预加载）+ Chat / 首页全量拉取 + 常驻轮询（5 秒 / 12 秒 / 15 秒三处）+ 液态玻璃 WebGL 首屏常驻 + 全局 CSS 1 MB / 约 4,500 处 `!important`。
- 结构性结论：同一域名两套后台并存、仓库与生产严重漂移（仓库最新迁移 20261121，生产 211 条含 12 月 18+ 个版本、DEFINER 函数生产 264 个 vs 仓库约 183 个）、CSS 层叠靠“后加载压前加载”维持、旧深海军蓝视觉未删只靠覆盖层盖住。
- 未验证清单（未假装通过）：无真机、无云浏览器实测首屏耗时/滚动帧率/内存增长/弱网表现；未登录生产账号实测任何接口响应时间与登录态交互；音乐站、电台站未做构建验证；qznb-admin 未在干净 HEAD 重建；41 个无前端直接调用的 RPC 未逐个读函数体。

---

## A. 全站架构地图

### A1. 站点总览

| 站 | 域名 | 仓库/目录 | 技术栈 | 部署 |
|---|---|---|---|---|
| 主站 | qianzhi.pw | qznb，`src/` | React 19 + Vite 8 + HashRouter + Framer Motion + Supabase JS | GitHub Pages（push main → typecheck → build → deploy-pages；`cancel-in-progress: true`）；Cloudflare 代理；`base: './'` |
| 管理后台（新） | admin.qianzhi.pw | qznb-admin，Vue | Vue 3 + 自研 Art Design Pro 风格壳 | GitHub Pages 独立部署，与主站彻底分开 |
| 管理后台（旧，仍在主站仓内） | admin.qianzhi.pw（同一域名） | 主站仓 `src/pages/Admin.tsx` + `src/pages/admin/*` + `src/components/Admin*.tsx` | React（与主站同一 bundle） | 同一份主站 dist：`src/main.tsx:53-54` 按 hostname 精确匹配挂载 `AdminShell`，否则挂载主站 `App` |
| 音乐站 | music.qianzhi.pw | 主站仓内 `music/`（Folia 子模块 + overlays + worker） | Folia（上游 AGPL-3.0）+ Cloudflare Worker + Static Assets | Cloudflare Workers（`qianzhi-music`，`run_worker_first: ["/api/*"]`）；push main 默认只发预览，手动选 production 才上生产域 |
| 电台站 | radio.qianzhi.pw | 主站仓内 `radio/`（Mineradio v2.2.0 搬运，GPL-3.0） | 单页静态站 + Cloudflare Worker 翻译层 | Cloudflare Workers（`qianzhi-radio`）；改动 `radio/**` 推 main 自动部署 |
| 静态独立页 | qianzhi.pw/signature/、/realworld/、/app/* | 主站仓 `public/signature/`、`public/realworld/`、`public/app/*.apk` | 纯静态 HTML/JS，不走 React 路由 | 随主站 dist 一起部署；`public/404.html` 品牌版 404，5 秒回 `#/home` |
| 附属独立站 | love.qianzhi.pw、cards.qianzhi.pw | 独立仓，不在 qznb 内 | — | 本次未纳入代码清点 |

### A2. 主站部署链

用户浏览器 → Cloudflare（qianzhi.pw）→ 页面/静态资源走 GitHub Pages（HashRouter，根 `/` → `#/home`）；`/api/*` 同源反代走 Cloudflare Worker `qznb-api` → Supabase（api.qianzhi.pw）；`src/lib/supabase.ts:3-14`：本站域名时 supabaseBaseUrl 用同源 `/api`，不走跨域预检。会话隔离：`admin.qianzhi.pw` 用独立 storageKey `qznb-admin-auth-v1`，主站用默认 key。

### A3. 跨站数据流

| 流向 | 通道 | 内容 | 凭证 |
|---|---|---|---|
| 主站 → Supabase | 同源 `/api` 或直连 | Auth / PostgREST / RPC / Realtime / Storage | anon key + 用户 JWT；service_role 只在 Edge Function/迁移侧 |
| 主站 ↔ 音乐站 | iframe + postMessage 桥（`MusicIsland.tsx`，`music/overlays/QianzhiEmbedBridge.tsx`） | 曲目元数据/播放态/进度/控制命令 | 不传会话凭证；仅允许父源 qianzhi.pw 与 www.qianzhi.pw |
| 音乐站 → Supabase | 直连（同一项目） | Auth（账号行登录） | 独立会话键 `qznb-music-auth-v1`，无 SSO，每站单独登录 |
| 音乐站 → 网易云/QQ/酷狗等 | Worker 适配层（`/api/netease` 52 条 allowlisted 路由、`/api/qq/*`） | 搜索/播放地址/歌词/扫码登录 | 登录 Cookie 存浏览器 session，不落服务端 |
| 电台站 → 音乐站 | Worker 翻译层（`radio/worker/index.mjs:12`，`XEAPI_BASE = https://music.qianzhi.pw/api/netease`） | 全部网易云 API 调用 | 网易云 Cookie 由访客浏览器持有；音乐站挂则电台核心功能全挂 |
| 电台下载页 → Supabase | Worker 同源代理 `/api/dl/site-login`、`/api/dl/site-refresh` | 本站账号校验 | publishable key 在 Worker 服务端验 token；网易云凭证 AES-GCM 加密存 `netease_account_links` |
| 新后台 → Supabase | 直连（同一项目） | 与旧后台同一批表/RPC | 无版本协调机制 |
| 主站 → 新后台 | 顶栏链接（仅 `isAdmin` 时渲染） | 跳转 | 无 token 传递；新后台独立登录 |

### A4. 架构级断点

| # | 断点 | 位置 | 说明 |
|---|---|---|---|
| A-ARCH-1 | 同一域名两个后台并存 | `main.tsx:53-54` vs `qznb-admin/` | 旧后台 28 页签仍随主站 dist 构建、按域名挂载；新后台独立部署；两套共用同一批表/RPC，无版本协调，会继续漂移 |
| A-ARCH-2 | 主站 `/admin` 是死路由 | `App.tsx:210-214` + `App.tsx:1339` | `AdminRoute()` 无条件回 `/`，但未登录 + `/admin` 时早期返回仍渲染 `AdminLogin`——登录入口可达、登录后被踢回首页 |
| A-ARCH-3 | 音乐站与主站会话不互通 | `music/DEPLOYMENT.md` | 同一 Auth 用户池，但会话键独立，无 SSO |
| A-ARCH-4 | 电台站依赖音乐站 API，且主站无任何入口指向电台 | `radio/worker/index.mjs:12`；主站 `src/` 内 `radio.qianzhi.pw` 0 处 | 单点依赖；用户只能靠直输网址到达电台 |
| A-ARCH-5 | Folia 版本漂移 | `music/FOLIA_UPSTREAM.md` vs `music/folia/package.json` | 文档 pin v0.7.27，检出包为 0.7.28，未见升 pin 记录 |
| A-ARCH-6 | 本地工作树与 live main 分叉 | 见 §0 | 本报告所有结论以分叉工作树为准；以 live main 复核前不得直接套到线上 |

### A5. 主站路由总表（47 条，`App.tsx:1496-1545`）

有明确导航入口 41 条；**无入口、仅深链可达 5 条**：`/topics`、`/fate-notebook`、`/wishes`、`/capsule`（疑似）、`/music`（占位空 div，有入口、无内容）；重定向 2 条（`/albums` → `/feed`、`messages` → `/friends`）；死路由 1 条（`/admin`）。

| 路由 | 页面 | 入口 | 身份 | 备注 |
|---|---|---|---|---|
| `/home` | Home.tsx | Dock 首页 | 游客/成员 | 帖子墙 + hero + 公告 + 邀请 + 跑马灯 |
| `/board` | Board.tsx | 长按面板/顶栏 | 全部 | 公告列表；无 `/board/:id` 详情路由 |
| `/explore` | Explore.tsx | Dock 发现 | 成员 | 问答/指尖生花/空中书写/热门特效/签名/音乐 |
| `/music` | 空 div | 发现页“音乐”卡 | 成员 | **占位路由**，只渲染空 div；真音乐在灵动岛 iframe 里 |
| `/topics` | Topics.tsx | **无入口** | 成员 | 深链可达 |
| `/fate-notebook` | FateNotebook.tsx | **无入口** | 成员 | 深链可达，沉浸页 |
| `/particle-flower` | ParticleFlower.tsx | 发现页 | 成员 | 沉浸页 |
| `/air-ink` | AirInk.tsx | 发现页 | 成员 | 沉浸页 |
| `/love-wall` | LoveWall.tsx | 长按面板 | 游客只读/成员 | 先发后审 |
| `/questions`、`/questions/:id` | QuestionBox.tsx | 发现页置顶卡 | 成员 | 匿名提问 |
| `/songs` | SongWall.tsx | 长按面板 | 成员 | 歌声墙 |
| `/daily` | Daily.tsx | 长按面板 | 游客只读/成员 | 日常动态流 |
| `/members/:id` | Member.tsx | 头像/名字点击 | 成员 | 个人主页；无成员列表页 |
| `/feed` | Discover.tsx | 顶栏/游客 nav | 游客只读/成员 | 动态页 + 相册 tab；`Feed.tsx` 仅 6 行 shim，未被路由使用 |
| `/albums`、`/albums/:id` | 重定向 / AlbumDetail.tsx | MeHub | 成员 | `/albums` 重定向到 `/feed` |
| `/friends` | Friends.tsx | Dock 私聊 | 成员 | 私信列表 |
| `/messages` | 重定向 → `/friends` | — | 成员 | 历史重定向，保留 |
| `/chat/:cid` | Chat.tsx（本树 3,304 行；live main 约 6,600+ 行） | 私信列表点会话 | 成员 | 会话页 |
| `/timeline`、`/timeline/:uid` | Timeline.tsx | 长按面板 | 成员 | 时间线 |
| `/me` | MeHub.tsx | Dock 我的 | 成员 | 个人中心总枢 |
| `/me/content`、`/me/posts`、`/me/favorites`、`/me/greetings`、`/me/notifications`、`/me/feedback`、`/me/account` | MeContent / MePosts / MeFavorites / MeGreetings / MeNotifications / MeFeedback / MeAccount | MeHub | 成员 | 我的内容/动态/收藏/留言/通知/反馈/账号安全 |
| `/me/edit` | MyProfile.tsx | MeHub | 成员 | 编辑资料 |
| `/me/settings` 及其子页 `passkey` / `privacy` / `devices` / `general` / `notifications` | MeSettings 等 | MeHub 设置按钮 | 成员 | 设置总页 |
| `/me/growth` | MeGrowth.tsx | MeHub | 成员 | 成长/徽章 |
| `/greetings` | Greetings.tsx | MeHub 搜索跳转 | 成员 | 留言墙（与 `/me/greetings` 是两页） |
| `/capsule` | Capsule.tsx | **疑似无入口** | 成员 | 时光胶囊 |
| `/calendar` | MemoryCalendar.tsx | MeHub | 成员 | 内容日历 |
| `/wishes` | Wishes.tsx | **无入口** | 成员 | 心愿墙 |
| `/events` | Events.tsx | MeHub | 成员 | 活动 |
| `/hot` | HotSnippets.tsx | MeHub/发现页 | 成员 | 热门特效 |
| `/admin` | AdminRoute → 回 `/` | — | — | **死路由** |
| `*` | 回 `/home` | 任意未知 hash | 全部 | SPA 内 404 兜底 |

游客壳（`GuestBrowse.tsx:228-234`，独立内嵌路由）：`/home`、`/feed`、`/daily` 恒可达；`/love-wall`、`/board` 需开关开否则显示“暂未开放游客浏览”；兜底回 `/home`。游客无 Dock、无顶栏搜索、无 `/me`、无私信。

旧后台 28 页签（`Admin.tsx:62-89`）：overview、analytics、backups、release、appCenter、accounts、invite、moderate、reviewCenter、loveWall、authorizedRequests、songWall、musicDownloads、bulkEmail、communication、notifications、feedback、game、board、events、logs、mySecurity、security、approvals、system、guestAccess、settings、test。新后台 52 条路由（静态 6 + 动态 46）、菜单 45 项、**孤儿视图 47/134**（9 个 Art Design Pro 演示模块从未被 import）、**快速入口 8/11 指向未注册路由**。

音乐站 20 项功能 / 6 未实现；电台站 17 项 / 13 未开放；跨站链接 8 个（主站 → 电台 0）。

后端清点（本树）：迁移 127 个、RPC 定义 163 public（+20 私有）、Edge Function 9 个、表 76、桶 5；前端 RPC 调用去重 119 / 调用点 184；Realtime 订阅 9 处。生产实测：迁移 211 条、DEFINER 函数 264 个、表 100 张（RLS 全开）。

---

## B. 功能检查表（按任务书 15 类，摘录断点；完整逐项见 A 线底稿）

状态口径：有链路 = 页面 + 入口 + 后端调用在本树代码中均存在；断点 = 任一环节缺失或经旧审计证实有问题；未验证 = 代码存在但未做线上/登录态实测，不写“通过”。

| 类 | 功能 | 状态 |
|---|---|---|
| 注册登录 | 用户名/QQ 邮箱注册登录、游客登录、退出、找回密码、邮箱验证、通行密钥、二级 PIN、信任设备 | 有链路，未验证；登录失败统计见 F 线 D-01（前端根本没发 RPC） |
| 资料/个人中心 | 个人主页、MeHub、编辑资料、我的动态/内容/收藏/留言/通知/反馈、成长/徽章、账号安全、设置、定位分享 | 有链路；“发送已读回执”开关是假功能（见下）；隐私开关保存失败不回滚（旧结论，本树未复核） |
| 首页/动态 | 首页、动态流、发布动态、日常流、搜索、点赞/评论/收藏 | 有链路；断点：被隐藏动态无标识、首页 5 分钟缓存不随发帖失效、发布配图无大小预检 |
| 发现页 | 匿名提问、指尖生花、空中书写、热门特效、签名外链、音乐 | 断点：下拉刷新是 500ms 空等（`Explore.tsx:88-90`）、音乐卡片指向占位空路由 |
| 私聊群聊 | 私信列表、会话页、好友申请/管理、群聊创建/管理、消息搜索、全局搜索、全部已读 | 有链路，未验证；本树为 chatscope + chatcn 混合，live main 的 nazmul 改版不在本树 |
| 消息类型 | 图片/语音/视频/文件、撤回/编辑/转发、消失消息、隐形消息、特效/拍一拍、语音视频通话 | 有链路，未验证；转发绕过禁言见 §E C-04 |
| 表白/歌声/相册/时间线 | 表白墙、歌声墙、相册、时间线 | 有链路；抽卡模式无举报/删除入口、举报无去重 |
| 心愿/胶囊/活动/公告 | 心愿墙、时光胶囊、活动、公告、留言墙、匿名提问、内容日历、话题 | 有链路；心愿/胶囊/话题无入口；胶囊隐私缺口见 §E C-02；活动加载失败无重试入口 |
| 游戏称号 | 展示、段位审核/撤销、成长统计 | 有链路，未验证 |
| 音乐播放 | 灵动岛 iframe 嵌音乐站 | 主站无独立播放器页面；音乐站 6 项未实现（网易云游客播放未验证、QQ 扫码无 Durable Object binding 时只宣告微信、同步服务端未包含、酷我/咪咕未启用） |
| 电台 | 3D 播放器、搜索、歌词、收藏、扫码登录、隐藏下载页等 17 项 | 13 项未开放/占位；主站无入口；强依赖音乐站 API |
| 灵动岛/全局活动 | 灵动岛本体、全站通知、广播/推送叫醒、Dock | 有链路；`broadcast-wake` 频道在本树 src 0 命中（待 live main 复核）；Dock 本次不改 |
| 管理后台 | 旧后台 28 页签、新后台 52 路由、顶栏入口、给栀的工单 | 有链路；`broadcast` 页签死入口见 §D；新后台快速入口 8/11 指向未注册路由 |
| 跨站同步 | 播放态 postMessage、下载页账号校验、新旧后台共库 | 账号/收藏/歌单不同步；换设备需手动恢复网易云登录 |
| 隐藏/历史功能 | 动态签名、视觉识别、命运笔记本、邀请码、开盒队列、招聘站 | 招聘站 `/jobs` 在本树完全消失（0 命中，待 live main 复核去向）；命运笔记本无入口 |

### 链路断点 Top 10

1. 同一域名两个后台并存，新旧实现会继续漂移。
2. 主站 `/admin` 死路由：登录入口可达、登录后无处可去。
3. 时光胶囊 `tc_sel` 隐私缺口未修（见 §E C-02）。
4. “发送已读回执”开关是假功能：开关只写 `prefs.chat.sendReadReceipts`，发送侧无条件调 `mark_conversation_read`。
5. `/music` 是占位空 div，发现页“音乐”卡片点进去是空白沉浸页。
6. 5 条路由无任何导航入口（心愿、时光胶囊、话题、命运笔记本等被遗忘）。
7. 招聘站 `/jobs` 在本树完全消失，需 live main 复核。
8. 电台站无主站入口，且 Worker 强依赖音乐站 API。
9. 被禁言用户在私信页无前置提示（前端不读禁言状态）。
10. 首页隐藏动态无标识 + 5 分钟缓存不随发帖失效。
11. 新增 5 个 RPC 断点（前端调、本地迁移无定义）：`bump_page_view`、`get_page_views`、`public_admin_app_update`、`withdraw_friend_request`、`clear_game_profile`——其中多数经 E 线核实是分支落后（定义在 main 的新迁移里），`clear_game_profile` 是严格正则的假阳性，本分支已有；真正待生产库复核的只有 Edge Function 部署情况。

---

## C. 性能问题报告（重点）

### C1. 关键数字（本轮实测）

| 指标 | 实测值 |
|---|---|
| 构建 | 主站 `npm run build` 通过，3.02–4.61 s（两次实测） |
| 规模 | src 397 文件 / 91,082 行；最大 `Chat.tsx` 3,304 行、`lib/island/surface.tsx` 2,354 行 + `motion.ts` 2,301 行、`App.tsx` 1,824 行 |
| 首屏 | modulepreload 全集原始 1,267,793 B，gzip 368,015 B（入口 115 KB + App 149 KB + motion 171 KB + glass 206 KB + react-vendor 250 KB + supabase 216 KB + CSS 160 KB）；dist 共 89 个 JS 分块（2.28 MB）、28 个 CSS（735 KB）；dist 总 36 MB（其中静态子站占大头，见 C2） |
| CSS | 87 文件合计 1.0 MB 源码，`!important` 约 4,500 处（B/D 线 4,547，E 线按 src 口径 4,182，口径不同）；`backdrop-filter` 511 处，其中 `backdrop-filter: none !important` 136 处 |
| Hooks/定时器 | useEffect 461、useState 1,200（App.tsx 32/43，Chat.tsx 26/68）；setInterval 29 处、setTimeout 96 处 |
| Supabase | `.from(` 376、`.rpc(` 184、`select('*')` 25 处；Realtime `.channel(` 9 处、`removeChannel` 10 处（基本成对） |
| 动画/玻璃 | Framer Motion 45 文件 import；LiquidGlass 10 文件引用；`canvas` 125 处；`requestAnimationFrame` 36 处 |
| 列表/图片 | 虚拟化仅 2 处（PostList、Chat）；`loading="lazy"` 仅 4 处；`.limit(100)` 15 处、`.limit(1000)` 4 处 |
| 新后台 | 现存 dist 12 MB，`index-*.js` 1.6 MB（gzip 516 KB），echarts 732 KB（本轮未重建） |

### C2. 前端渲染问题

| # | 级 | 问题 | 证据 | 优化方向 |
|---|---|---|---|---|
| P0-06 | P0（性能类最高） | Chat 消息全量加载 | `Chat.tsx:696-697`：`select('*')` 无 range/limit；同一 `load()` 内再顺序查 reactions/members/profiles/conversations；Realtime + 12 秒轮询每次全量重拉。旧审计 S29 仍未修 | 按 range 倒序分页（最新 50 条）+ 向上滚动加载更早；Realtime INSERT 改增量 append 而非全量 `load()` |
| P1-07 | P1 | App 全局轮询三处叠加 | `App.tsx:1147` 维护校验每 5 秒 + `App.tsx:1172` `public_guest_landing` 每 15 秒 + `auth.tsx:116` token 检查每 10 秒；切后台仍跑 | 15 秒 RPC 只在维护模式/临近维护窗口时高频，平时降为 60 秒或只在 visibilitychange 时刷新 |
| P1-08 | P1 | 液态玻璃 WebGL 常驻 | glass 包 206 KB 首屏预加载；已隐藏的顶栏 `LiquidGlass`（`App.tsx:1451-1483`，CSS 全宽度 `display:none !important`）仍初始化实例。旧审计 B-1 仍未修 | 隐藏的顶栏玻璃改条件渲染；Dock 玻璃只在可视/交互时挂载；低端设备降级为静态磨砂 |
| P1-09 | P1 | Chat 双通道刷新 | `Chat.tsx:785,798`：Realtime + 12 秒轮询同时全量重拉；Friends 页同款 15 秒轮询 | 轮询只作 Realtime 断线兜底（指数退避、断线才启用） |
| P2-12 | P2 | 超大组件 | Chat 3,304 行/68 state；App 1,824 行/43 state；灵动岛两文件合计 4,655 行；`useMemo` 101 处、`useCallback` 128 处，相对 1,200 个 useState 偏少 | Chat 按消息列表/输入框/资料页拆子组件并 memo；App 的 43 个 state 按域拆到 context |
| P2-10 | P2 | 长列表虚拟化只覆盖 2 处 | 其余列表靠 `.limit()` 截断；`.limit(1000)` 4 处未逐条定位 | 超过 50 条的列表统一接虚拟化或“加载更多”分页 |

### C3. 网络请求问题

| # | 级 | 问题 | 证据 |
|---|---|---|---|
| P1-01 | P1 | 首屏强制预加载 6 个大 vendor 包，gzip 约 368 KB | `dist/index.html` 含 6 个 modulepreload；`main.tsx` 顶层即 import 全部全局 CSS 与 `App`；`App.tsx` 顶层 import framer-motion 与 simple-liquid-glass |
| P1-13 | P1 | 首页首屏并行 3 路 + 表白全量拉取 | `Home.tsx:152-155`：公告 `.limit(3)`、**`love_wall_published()` 无 limit**、动态 `.limit(100)`；随后 `member_directory(lim:100)`。旧审计 C-Q4 仍未修 |
| P1-14 | P1 | `select('*')` 25 处 | 含 Chat messages 全列、PostList posts 全列、comments 全列；`post_likes` 全量拉取无 limit |
| P2-16 | P2 | 常驻定时器总表 | 5 秒维护校验、15 秒 guest landing、10 秒 token 检查、60 秒 presence、12 秒 Chat、15 秒 Friends、群通话 10/15 秒、MusicIsland 2.5 秒 hello / 1.8 秒 watchdog、通话 1 秒 tick |
| P2-17 | P2 | MusicIsland 跨域 iframe 常驻挂载 | `App.tsx:1429` 登录态常驻；不听歌时仍每 2.5 秒握手 |
| P2-04 | P2 | 无 Service Worker | 全仓 `serviceWorker` / `workbox` 零命中；弱网/二次访问仍全量拉首屏 |

### C4. 数据库问题

全量 RPC、无 limit 查询、`select('*')` 见 C2–C3。Realtime 频道 9 处清理基本成对，但 `lib/call.tsx` 的 `call-session` / `call-inbox-*` / 临时 `busy` 频道清理路径分散，需逐路走查通话挂断/拒接/超时是否都走到清理。

### C5. 图片和资源问题

- 上传端已降尺寸（`lib/media.ts:310`，maxDim 1280，quality 0.82），但**无 `_128`/`_480` 多尺寸派生**（grep 全仓 0 命中）——与记忆中 PR #1048“头像/照片小图已上线”不符，**需核查是否回退或改名**，本次不定性为回退。
- `loading="lazy"` 仅 4 处；列表滚动时大量 1280px 图同时解码。
- dist 36 MB 但不影响首屏：`dist/realworld` 23 MB、`dist/x-videos` 6.3 MB、`dist/signature` 1.8 MB、`dist/app` 1.1 MB，只在访问对应路由时才下载。

### C6. 动画和滚动问题

Framer Motion 45 文件 + `requestAnimationFrame` 16 文件 + 液态玻璃 WebGL + 岛动画（4,655 行）+ 1 秒 tick 多处；低端机上动画与滚动争主线程。开场动画代码 `AUTO_DONE_MS 2900ms`，旧审计实测线上 4–5 秒（L-04，本轮未复核）。

### C7. Android WebView 视角

首屏 gzip 368 KB + 189 KB `bg.jpg` + 常驻轮询，冷启动在 Fast 3G 下首屏 JS 下载即占主导；聊天是最重页面（3,304 行组件 + 全量消息 + 12 秒轮询 + Realtime 双通道 + 1 秒录音 tick），长会话必卡；无 SW，弱网下 15 秒 RPC 与 12 秒轮询会排队重试、放大流量。**未实测**：首屏实际耗时、滚动帧率、内存增长、弱网表现均无真机/云浏览器数据，以上均为代码与构建产物证据推断。

### C8. 性能 Top 10

1. P0 Chat 消息全量加载（`Chat.tsx:696-697`）。
2. P1 首屏 368 KB gzip / 1.27 MB 原始。
3. P1 首页表白全量拉取（`Home.tsx:153`）。
4. P1 15 秒 `public_guest_landing` + 5 秒维护校验常驻轮询。
5. P1 液态玻璃 WebGL 常驻（隐藏顶栏仍初始化）。
6. P1 Chat 双通道刷新（Realtime + 12 秒轮询）。
7. P2 全局 CSS 1 MB / 约 4,500 个 `!important`。
8. P2 图片无多尺寸派生、lazy 仅 4 处（`_128`/`_480` 0 命中待核查）。
9. P2 超大组件（Chat / App / 灵动岛）。
10. P2 无 Service Worker；新后台首屏 JS 也偏大。

---

## D. UI 与旧界面问题清单

### D1. 旧视觉仍在生效

| # | 级 | 问题 | 证据 | 处置 |
|---|---|---|---|---|
| D-UI-01 | P1 | `styles.css:386` 起整段“青春档案 · 深海军蓝电影感”仍有效：`.page .hero` 深藏青渐变、`.page .card` 深蓝渐变；现行浅色全靠后加载的 `styles-light-cleanup.css` 用 `!important` 逐条盖回，且 cleanup 没覆盖 `.page .card` 深蓝底 | `src/styles.css:386-~470`；`src/styles-light-cleanup.css:1-21` | 删除深海块（先灰度逐页截图比对，确认无页面依赖深蓝底后再删）；cleanup 随之删除，不要再加一层覆盖 |
| D-UI-02 | P2 | 青绿旧 accent 残留 4 处：位置分享弹窗主按钮 `#176477→#2c9999` 渐变（`App.tsx:1681,1727`）、`MeContent.tsx:112`、`MeGrowth.tsx:169,187`、后台两弹窗发送按钮 `#188b94/#157c86` 渐变 | grep 约 10 处 | 统一换现行 token：主按钮走暖橙渐变，次级信息色走冷蓝/中性 |
| D-UI-03 | P2 | 4 个旧后台弹窗仍是深色底（`AdminMemberMessageComposer`、`AdminMemberModeration`、`AdminNotificationCenter`、`AdminSongWall`，共 11 处硬编码深色值） | grep `#0b1423\|#101c2d\|#080d1c\|#11182b` = 11 处 | 按新后台浅色走；若旧后台即将下线，改为随下线删除，不要单独重做 |
| D-UI-04 | P3 | 品牌残留仍在代码层：`brand.ts` 退役标题回退表、`styles-motion-premium.css` 注释“堯”、生产 `site_subtitle` 仍为“连接人与内容” | 见 D 线底稿 | 注释随 D-UI-01 清理；`brand.ts` 兼容表保留；生产副标题改值需你确认 |

### D2. 样式层叠失控

| # | 级 | 问题 | 证据 |
|---|---|---|---|
| D-UI-06 | P1 | 约 4,500 处 `!important`，`Chat.polish.css` 单文件 1,009–1,031 处（4,360 行、141 KB，占全站约 22%）；`main.tsx` 与 `Admin.tsx` 注释多次写“必须最后/最最后加载”，顺序即语义 | `main.tsx:21-51`；`Admin.tsx:18-27` |
| D-UI-11 | P1 | 19 层全局样式链一次引入（styles.css → … → toast.css），4 处自称“最后加载”；旧后台另有 18 个 `styles-admin-*.css`（309 KB）全量引入 | `main.tsx:21-51` |
| D-UI-07 | P2 | 圆角 20 档（6–30px / 99 / 999px 混用）；DESIGN.md 只定义 8/12/16/20/药丸五档 | grep 统计 |
| D-UI-08 | P2 | 字号低至 7px（7px 14 处、8px 16 处、9px 57 处）；DESIGN.md 要求 caption 最小 12px | `MeHub.css` 5 处、`FateNotebook.css` 4 处 |
| D-UI-09 | P2 | 颜色硬编码：tsx 内联十六进制色 `#ffffff` 111 次等；同一墨色有 `#202632/#172033/#1c2733/#1f2a3a` 四值；DESIGN.md token 在组件层基本没被用 | grep 统计 |
| D-UI-10 | P2 | 内联 `style={{}}` 1,875 处；`SettingsShell` 与 `MeSettings` 两份整页 `<style>` 几乎逐行相同 | `SettingsShell.tsx:11-19`、`MeSettings.tsx:159-163` |

### D3. 逐页 UI 问题（抽查，未做浏览器实测，均待核对）

- 发现页：下拉刷新假刷新 + `/music` 空锚点（P1）。
- 动态页：下拉刷新靠整页重挂载（`Discover.tsx:15-16`），丢滚动位置与输入态（P2）。
- 私聊：Chat.polish.css 单文件承载全部聊天视觉；`Friends.tsx:849-939` 内联 `<style>` 与 Chat.polish.css 各管一段；固定高度散落，窄屏易裁切（P1）。
- 我的：9px 字号 5 处；`MeHub.css` + `MeHub.polish.css` 双层覆盖（P2）。
- 个人主页：徽章裁切刚在 PR #1153/#1155 修过，但演示页同款 Badge 仍坏，同一组件两处表现不一致（P2）。
- 登录页：`Login.polish.css` 35 个 `!important`；登录按钮下方灰色描边偏移未修（真机待查）；`VisitCounter` 在三处挂载（P3）。
- 弹窗/抽屉/菜单：DialogHost + 10 个 bespoke Dialog/Modal + OptionSheet 三套并存；主站暖橙、后台马卡龙粉紫、后台两发送按钮青绿，三处口径不一（P2）。
- 空状态：20+ 页面文件对“暂无/还没有”0 命中，页面级无自有空态、依赖共用组件，需逐页登录态核对，不能直接判“无空态”（P2，待核对）。
- 新后台：Art 模板演示代码仍在，深色菜单样式配置仍在（默认是否浅色未核对）；顶栏头像菜单点的 `/system/user-center` 曾 404（P2）。
- 音乐站：主站 `/music` 空锚点与音乐站是两套入口；MusicIsland + 全屏播放器 + Folia 内置播放器三套播放 UI（P2）。
- 电台站与 Wave：同源两份，已漂移；Wave 新增 Lattice/黑洞/3D 歌单架未同步回 radio（P2）。
- 游客态：专属空态是好的；9px 角标字；顶栏 9 个导航项手机挤一行待真机核对（P2）。

### D4. 旧功能与旧代码清单（每项处置建议见 D 线底稿 B 节）

| # | 项 | 现状 | 建议 | 删除风险 |
|---|---|---|---|---|
| D-L-01 | 旧后台 `broadcast` 页签 | 死入口：只在 `NAV_GROUPS` 与 `ICON_PATHS` 里，`TABS_ALL` 与渲染分支均无，点后空白 | 修复二选一：接入 TABS_ALL + 渲染分支，或从导航删除 | 低 |
| D-L-02 | 主站 `/music` 路由 | 空锚点路由，只渲染空 div | 改为外跳 music.qianzhi.pw（或站内说明页），不要留空 div | 低 |
| D-L-07 | `QianzhiIslandNavigationActivity.tsx` | 确认死，全仓零引用 | 删除（先移 trash/备份分支） | 低 |
| D-L-08 | `fx/TiltCard.tsx`（+ CSS） | 确认死，fx 内其余 11 个组件均有引用，唯独它 0 处 | 删除 | 低 |
| D-L-09 | 两套后台 | 旧 Admin 28 页签 + 新 qznb-admin 36 目录；旧包仍在主站 bundle 里 | 整合：确认新后台覆盖旧后台功能映射表后，旧后台整包下线，不是逐文件删 | 高；依赖映射表与你点头 |
| D-L-10 | 新后台模板演示代码 | examples/template/widgets 路由不可达但文件在仓内；`src/mock/temp/*` 被 4 处生产组件 import 假数据 | 先修 4 处 mock（换真数据或明确标演示），再删模板整包 | 中 |
| D-L-11 | 电台 radio 与 Wave 两站 | 同源两份，diff 前 5 文件均不同，已漂移 | 抽公共 core 一份，或明确一站为主、另一站冻结；GPL-3.0 署名两边保留 | 中 |
| D-L-12 | 液态玻璃两依赖 + 两实现 | `liquid-glass-react` 与 `simple-liquid-glass` 各 1 处引用；另上游抄件 40 文件与 Dock 实现各一套 | Dock 只留一套实现 | 中 |
| D-L-21 | `@electric-sql/pglite` | 确认未引用（0 处） | 删除依赖 | 低 |
| D-L-25~29 | 旧 RPC 清单 | 41 个无前端/Edge 直接调用，多数是 SQL 内部/触发器/schema 辅助函数，**不可直接判死**；仅 `admin_delete_member_account`、`join_class`、`username_available` 等列为高优先级核对候选 | 由数据库线逐个 `pg_get_functiondef` + 查触发器/策略引用后分类 | 中；删函数前逐个查内部调用 |
| D-L-27 | RPC 双向漂移 | 5 个函数代码在调、仓内无 CREATE；`public_app_update` 反向有定义无人调 | 补齐 5 个函数的迁移留档；确认替代后标删除候选 | 中 |
| D-L-30③ | `AdminGuestAccess.tsx:29,130` 仍写 `guest_browse_enabled` | 记忆称实际字段是 `guest_browse_available`，代码里不存在 `guest_browse_enabled` | 单独核对（可能是真 bug：写库 key 与实际字段不一致） | — |
| D-L-33 | `public/404.html` 与 `public/x-avatar.png` 全仓 0 引用 | 404.html 是品牌版 404（随 dist 部署，0 引用不等于不用）；x-avatar.png 是未提交新文件 | 核对后决定接线或删除，不要凭名字删 | 低 |
| D-L-31 | 迁移编号混乱 | `010` 有两个文件；`007/009/010` 文件头写“未执行”但生产定义与之一致；`site_settings` 与 `backup_logs` 在仓内无 CREATE TABLE | 由数据库线复核；不重排历史文件，只补说明 | 低 |

零引用 CSS 文件 0 个（41 个主站 CSS 与 18 个 admin CSS 全被 import——问题是层叠而非死文件）。

---

## E. 安全与数据风险报告

### E1. 已核实无问题（本次抽查通过）

- RLS 全覆盖：生产 public schema 100 张表 `rowsecurity` 全部为 true；`pg_policies` 公共表 187 条 + 存储 24 条。
- SECURITY DEFINER 函数：生产 264 个，**全部**带 `proconfig`（243 个 `search_path=""`、17 个 `search_path=public`、3 个含 `pg_temp`、1 个 `pg_catalog, feedback_private`）；仓库早期“未固定 search_path”的问题在生产已全部收敛。
- 无 service_role 进前端：全仓检索 `src/` 无 `service_role` 字样；新后台同样只用 anon key。9 个 Edge Function 全部验 JWT+角色。
- 二级 PIN 门控：bcrypt cost 12、5 次失败锁 15 分钟、会话绑定、8 小时过期、改 PIN 撤销其他设备会话。
- 双人审批：发起与批准分离、自己不能批自己、理由 8–300 字、全部写 `admin_audit_logs`。
- 内容审核触发器 5 套齐全；外键 115 个，14 组孤儿数据只读计数全部为 0（含 `profiles ↔ auth.users` 双向 0 残留）。

### E2. 风险清单

| # | 级 | 问题 | 位置 | 影响 | 建议 |
|---|---|---|---|---|---|
| C-01 | P0 | 任意成员可自升 super_admin | 生产 `profiles` 授权 + `p_upd` | 全站最高权限；无审计行，无法事后排查是否已被利用 | 见 §0 立即处理 |
| C-02 | P1 | 时光胶囊未到期内容可被任何成员直接读到 | 生产 `time_capsules` 策略 `tc_sel` 无 `open_at` 门控 | 未到期公开胶囊全文对全部登录成员可见 | 新增 RPC，未开启时只返元数据；RLS 加门控；前后端契约一起改，等你定夺 |
| C-03 | P1 | 成员可把自己视频状态改成已通过，绕过视频审核 | `profiles.intro_video_status` 列授权（与 C-01 同根） | 视频审核形同虚设 | 随 C-01 收回列授权即修复 |
| C-04 | P1 | 被禁言成员可用“转发消息”继续发言 | `forward_chat_message` 无 `member_moderation_allows('chat')` 校验；直发有 `md_messages_insert_guard` | 禁言对转发无效 | 函数开头加禁言校验 |
| C-05 | P1 | 维护订阅邮箱可被匿名批量登记且无需确认，恢复时必收到邮件 | `mne_ins` 为 `CHECK(true)` 匿名可插；前端 `App.tsx:268` 直插表；确认令牌 RPC 全仓无调用、是死代码；`maintenance-notify` 不过滤 `confirmed_at` | 每 IP 每 15 分钟可登记 20 个任意他人邮箱；维护结束都会收到站方邮件 | 三选一或组合：只发已确认行 + 订阅入口改回 RPC + 真发确认邮件；或收紧 `mne_ins` 改走 RPC；至少先给发信加 `confirmed_at` 过滤 |
| C-06 | P1 | 定向成员消息“仅超管”只在前端 | 前端提示 vs 服务端只验 `my_role() in ('admin','super_admin')` | 普通管理员直连 RPC 即可定向发消息 | 等你定夺是否把服务端收紧到 super_admin |
| C-07 | P1 | 通知管理员视图只能看到自己的通知 | `notifications` 策略 `nt_sel` 只限本人 | 后台“全站通知中心”功能半残 | 新增聚合 RPC 或为管理员加 SELECT 策略，等你定夺 |
| C-08 | P1 | 情侣问答会话可被知道链接的任何人匿名覆盖 | `couple_quiz_submit` 匿名可调、按客户端 UUID upsert，可覆盖进行中甚至已完成会话 | 答案与契合度结果不可信 | 给会话加归属凭证（一次性编辑 token），或至少禁止覆盖已完成会话 |
| C-09 | P1 | 定向问候全员可读，含指名发送的内容 | `greetings` 策略 `g_sel` 全员可读 | 若问候是私密语义则内容对全员可见 | 先确认产品语义：公开墙则留现状并写明“所有人可见”；私密则改策略 |
| C-10 | P2 | 仓库与生产严重漂移 | 仓库 127 迁移 vs 生产 211 条；DEFINER 函数生产 264 vs 仓库约 183 | 仓库不是生产的真实记录；C-01 正因此漏网 | 把 12 月已应用迁移按名补回仓库；生产应用迁移必须同时落仓 |
| C-11 | P2 | 删号可能被两处无级联外键阻塞 | `admin_broadcasts.created_by`、`admin_nudges.sent_by` 无 ON DELETE 动作 | 特定成员删不掉，失败发生在已写部分审计之后 | 两处外键改 `ON DELETE SET NULL` |
| C-12 | P2 | 游客可读图片门控未校验帖子是否被隐藏 | `guest_post_image_public_readable` 未校验 `moderation_status='visible'` | 被隐藏/待审帖图片经已知路径可被游客读到 | 函数内加条件 |
| C-13 | P2 | 审计日志缺口：管理员直删内容无记录，`alog()` 失败静默 | `Moderate.tsx:86,124` 直删不写审计；`shared.ts:12-26` `alog()` 失败只 `console.warn` | 删帖/删评论无审计；设置变更已生效但无审计 | 删帖/删评论改走带审计的 RPC，或加 AFTER DELETE 审计触发器；`alog()` 失败给可见提示 |
| C-14 | P2 | 健康检查探针写死 publishable key，可能恒报正常 | `Settings.tsx:191` | 探针恒为 401、恒报“正常” | 改为从已配置客户端取 key，或改探针为看最近任务状态 |
| C-15 | P2 | `x-media` 公开桶 225 个对象，无任何存储策略 | 生产 `storage.buckets` | 桶内全部对象可被互联网任意读取 | 与你确认桶用途：对外发布媒体则留现状，否则改私有桶 + 签名 URL |
| C-16 | P2 | `db-backups` 桶 19 个对象，无任何存储策略、无仓库引用 | 生产 `storage.buckets` | 备份读写路径不在仓库内，无法审计 | 确认备份写入方与读取方；补仅超管可读策略或记明 service_role 专属 |
| C-17 | P2 | 海外视频系列旧表零策略，功能已删但表未清 | 5 张旧表零策略 | 死表残留，审计噪音；表内旧数据等同不可访问的暗数据 | 确认无依赖后删表，或留现状并记入旧表清单 |
| C-18 | P2 | 自己通知内容可改写、回执可伪造（自限影响） | `nt_upd`、`br_upd` 不限列 | 仅影响自己的行与回执统计可信度 | 加列白名单触发器，或接受现状 |
| C-19 | P2 | 私聊媒体桶允许 zip/rar/7z/octet-stream | `chat-media` 桶 MIME 白名单，50MB | 站内可成为文件分发通道 | 若只需文档图片音视频则收紧白名单；若确需传压缩包则留现状并提示风险 |
| C-20 | P2 | 3 个函数 `search_path` 含 `pg_temp`（已证实无害） | `admin_resolve_authorized_request` 等 | 无害，卫生项 | 顺手改成 `SET search_path TO ''` |
| C-21 | P3 | 匿名分析类 RPC 无频率限制，可刷量 | `bump_page_view`、`get_page_views`、`log_app_click`、`username_available` | 访问量/点击统计可被刷高；用户名可被枚举 | 加分钟桶上限，或接受统计失真 |
| C-22 | P3 | `record_auth_login_failure` 可由匿名调用 | 有分钟桶上限 500、30 天滚动清理 | 只能污染登录失败统计 | 留现状 |
| C-23 | P3 | 反馈可匿名无限提交 | `feedbacks` 策略 `fb_ins` 无频率限制 | 匿名垃圾反馈可刷屏后台 | 加频率限制或验证码 |
| C-24 | P3 | 表白墙媒体游客可读分支未校验匿名 | `love_wall_media_public_readable` 第一分支未校验 `is_anonymous` | 匿名帖媒体经第一分支仍可被游客读到 | 第一分支加条件，或确认媒体公开是设计 |
| C-28 | P3 | 匿名提问通知文案含乱码 | `submit_anonymous_question` 定义内通知 body 含替换字符 | 通知文案乱码 | 改为正确文案，一行迁移 |

已证实关闭的历史疑点（不再追）：`bootstrap_super_admin` 仅 postgres 可执行；`resolve_login_email` 仅 service_role 可执行（用户名→邮箱枚举口在生产上不存在）；`videos` 桶非全员可读（旧记录过时，当前对象数 0）；17 个 `search_path=public` 函数不可利用；管理分群 ALL 策略确为管理员限定。

---

## F. 代码技术债务清单

| # | 级 | 债务 | 证据 |
|---|---|---|---|
| D-01 | P1 | 3 处 `void supabase.rpc(...)` 静默不执行——与 PR #885 同款 bug 仍在 | `BroadcastPopup.tsx:168,190`（广播 view/dismiss 事件永不落库）、`Login.tsx:195`（登录失败统计永不写入）。其余 14 处已逐个核实带 `.then` 或真 Promise，无问题 |
| D-02 | P1 | qznb-admin 构建红灯：引用已删除模块 | `qznb-admin/src/views/admin/accounts/index.vue:609` 引用不存在的 `@/utils/pinyinInitials`，TS2307，exit 2。**WIP 状态下的失败，不能直接断定 main HEAD 也失败** |
| D-03 | P2 | `!important` 约 4,200–4,500 处 + 86 个 CSS 文件 + 18 个 `styles-admin-*` | `Chat.polish.css` 1,009–1,031 处；qznb-admin 另有 304 处 |
| D-04 | P2 | 空 catch 约 55 处，静默吞错 | `App.tsx` 17 处、`auth.tsx` 5 处、`Login.tsx` 6 处；qznb-admin 空 catch 为 0 |
| D-05 | P2 | `any` 464 处（qznb 271 / 68 文件，admin 193） | 根因之一是类型陈旧：新表/新 RPC 在 `database.types.ts` 里不存在，只能 `as any` 绕过 |
| D-06 | P2 | 超大文件与超大分块 | Chat 3,304 行、App 1,824 行、admin 单视图 2,500+ 行 ×4；旧后台 `Admin-*.js` 363 kB（gzip 99 kB）为全站最大单分块 |
| D-07 | P2 | 5 个无人引用的死文件；admin 模板假页面仍在 | 含一个有测试却无人用的灵动岛组件；模板页含真实 TODO“替换为真实 API 调用”，仍注册在路由里 |
| D-08 | P2 | `console.log` / 调试残留 | qznb 11 处，qznb-admin 76 处 |
| D-09 | P3 | 依赖大版本落后 | framer-motion 15、wavesurfer 8、simple-liquid-glass 6；TS 7 为原生预览版 |
| D-10 | P2 | 路由与懒加载结构尚好，但入口集中 | 47 个 `<Route>` 无重复 path，全部经 `lazyWithRetry` 懒加载（48 处）；但路由、全局状态、版本检查、公告、presence 全挤在 1,824 行的 `App.tsx`；GuestBrowse 白名单与主路由双份维护 |

### 构建 / 类型 / 测试实测（本树）

| 检查 | 结果 |
|---|---|
| qznb `typecheck` | 通过，0 错误，9.5 s |
| qznb `build` | 通过，4.61 s，无 warning |
| qznb `test:unit` | 45 文件 / 329 测试全过，20.5 s |
| `check:styles` / `check:admin-styles` | 均通过 |
| qznb-admin `build` | **失败，exit 2**，卡在 `vue-tsc`，vite 未跑（见 D-02） |

329 与记忆中 1661 的差异已查明：不是测试被删，是分支陈旧——main 上有 138 个测试文件，本分支只有 45 个；PR #1149 不在本分支祖先里。329/329 不能外推为全站通过。

测试缺口：登录/发帖/私信/管理后台旧版等关键链路在本分支无测试；qznb-admin **零测试文件**；music 0 测试，radio 2 个 Node 测试；e2e 仅 2 个 Playwright 用例，本次未跑。

`database.types.ts` 陈旧：3,542 行，不含 `zhi_work_orders`、`recruit_positions`、`member_segments`、`native_app_releases`、`login_device_events`、`known_devices`、`app_click_events` 等 7 张新表；生成脚本本身有项目锁定保护，流程是对的，只是没人定期跑。

---

## G. 优先级排序（合并口径）

### P0：严重问题，涉及数据安全、数据损坏、核心功能不可用

| # | 问题 | 位置 |
|---|---|---|
| 1 | 任意成员可自升 super_admin | C-01，生产 `profiles` 授权漂移 |

### P1：高优先级，明显影响核心功能、性能或主要用户体验

| # | 问题 |
|---|---|
| 1 | Chat 消息全量加载，长会话必卡（`Chat.tsx:696-697`） |
| 2 | 首屏 368 KB gzip，6 个 vendor 包全量预加载 |
| 3 | 首页表白全量拉取（`Home.tsx:153`，无 limit） |
| 4 | 常驻轮询：15 秒 guest landing + 5 秒维护校验 + 12 秒 Chat + 15 秒 Friends |
| 5 | 液态玻璃 WebGL 常驻（隐藏顶栏仍初始化实例） |
| 6 | 时光胶囊未到期内容可被任何成员直接读到（C-02） |
| 7 | 成员可自审通过自我介绍视频（C-03，随 C-01 闭环） |
| 8 | 被禁言成员可经转发继续发言（C-04） |
| 9 | 维护订阅邮箱可被匿名批量登记且无需确认（C-05） |
| 10 | 定向成员消息“仅超管”只在前端（C-06） |
| 11 | 情侣问答会话可被匿名覆盖（C-08） |
| 12 | 深海军蓝块未删、靠 `!important` 反向覆盖（D-UI-01） |
| 13 | 约 4,500 处 `!important`（D-UI-06） |
| 14 | 19 层全局样式链（D-UI-11） |
| 15 | 发现页假刷新 + `/music` 空锚点（D-UI-13） |
| 16 | 聊天单文件 4,360 行 / 1,009 个 `!important`（D-UI-15） |
| 17 | 旧后台 `broadcast` 死入口（D-L-01） |
| 18 | qznb-admin 构建红灯（D-02，WIP 状态，需干净 HEAD 复核） |
| 19 | 3 处 `void supabase.rpc` 静默不执行（D-01） |
| 20 | 空 catch 约 55 处，auth/login/chat 链路失败不可见（D-04） |
| 21 | `/admin` 死路由、`/music` 占位、5 条路由无入口（A 线） |
| 22 | 定向问候全员可读（C-09，待确认产品语义） |
| 23 | 通知管理员视图只能看到自己的通知（C-07） |

### P2：中优先级，影响部分功能、页面体验或维护效率

Chat 双通道刷新；全局 CSS 1 MB；图片无多尺寸派生、lazy 仅 4 处；超大组件；无 Service Worker；新后台首屏 JS 偏大；青绿残留；后台 4 弹窗深色底；圆角 20 档；7–9px 字号；颜色硬编码；1,875 处内联 style；动态页重挂载刷新；空状态待核对；两套后台/模板/电台/液态玻璃重复体；仓库与生产漂移；删号外键阻塞；游客图片门控缺失；审计日志缺口；健康检查探针写死 key；`x-media` / `db-backups` 桶无策略；海外视频死表；回执可伪造；私聊媒体 MIME 过宽；`any` 464 处；超大文件；零测试的 admin；console 残留。

### P3：低优先级，细节优化、非关键体验和长期改进

品牌注释残留；`pglite` 未引用依赖；`tempus` 核对；迁移编号混乱；静态残留；匿名分析接口可刷量；反馈匿名无限提交；表白墙媒体匿名分支；匿名提问通知文案乱码；依赖大版本落后；死文件删除。

---

## H. 后续实施计划（分批，每批先在 live main 复核基线再动手）

**前置第 0 批（不做功能，先定基线，0.5 天）：** 以 `origin/main` 最新 HEAD 重建干净工作区，重跑 typecheck / build / test:unit，复核本报告中所有“本树无 / 待 live main 复核”项（`/jobs` 去向、`broadcast-wake`、`_128`/`_480` 小图、液态玻璃 1–3 批现状、qznb-admin 干净 HEAD 是否构建通过、5 个 RPC 的生产定义）。验收：产出一份“基线复核表”，标出哪些结论在 main 上已不存在、哪些仍成立。回滚：不涉及线上改动，无需回滚。

| 批 | 修改目标 | 涉及页面和文件 | 涉及数据库或接口 | 风险 | 依赖 | 验收标准 | 回滚方案 |
|---|---|---|---|---|---|---|---|
| 第 1 批（立即，P0） | 收回 `profiles` 多余列授权 | 生产授权 1 条、仓库补 1 个迁移、检查脚本 | `revoke update on profiles from authenticated` 再只授 9 列；`column_privileges` 回读验证 | 低；9 列自助列不变，前端资料编辑不受影响 | 需你点头；执行前请核对 2 个 super_admin 身份 | `role/joined/id/created_at/intro_video_status/username` 无 UPDATE；检查脚本进 CI；触发器纵深防御上线 | 重新授回原授权（保留执行记录）；触发器可单独禁用 |
| 第 2 批（P0 性能 + P1 安全） | Chat 分页 + 首页表白分页 + 轮询降频 | `Chat.tsx`、`Home.tsx`、`App.tsx`、`Friends.tsx` | `messages` 查询加 range/limit；`love_wall_published` 加 limit/分页参数；Realtime INSERT 改增量 append | 中；分页边界（向上加载、已读位置）需回归 | 第 0 批；长会话测试数据（≥500 条） | 长会话首屏消息接口只拉最新 50 条；12 秒轮询不再全量重拉；首页表白请求带 limit | 分页参数回退为全量（保留旧代码路径一周）；轮询周期改回 |
| 第 3 批（P1 安全） | 转发禁言门控、维护订阅确认过滤、问答覆盖限制 | `forward_chat_message`、`maintenance-notify`、订阅入口、`couple_quiz_submit` | 3 个函数、1 个 Edge Function、1 个前端订阅入口 | 中；C-05 加确认过滤会让现有未确认登记收不到通知，需公告 | 第 1 批；C-08 需 love 站前后端契约 | 禁言者调转发报 42501；发信只发已确认行；已完成问答不可再覆盖 | 函数体回滚到上一迁移版本；Edge Function 回滚到上一部署 |
| 第 4 批（P1 性能） | 首屏拆包 + 玻璃条件渲染 + iframe 懒挂载 | `main.tsx`、`App.tsx`、`vite.config.ts`、MusicIsland、Dock | 无 | 中；拆包后首屏 preload 清单变化，需弱网复测 | 第 0 批；真机/云浏览器复测 | 首屏 gzip 明显下降（目标 <250 KB，实测为准）；隐藏顶栏玻璃不再初始化；不听歌时 iframe 不握手 | 恢复旧 manualChunks 与 preload 清单 |
| 第 5 批（P1 UI/功能） | 修死入口与空路由 + 假刷新 | `AdminWorkspace.tsx`、`App.tsx:1499`、`/music`、`Explore.tsx` | 无 | 低；依赖 broadcast 定夺（接线还是删除） | 第 0 批 | broadcast 点按有内容或导航消失；`/music` 点按到达音乐站；发现下拉刷新数据变化 | 路由改回空 div / 旧导航 |
| 第 6 批（P1 代码） | 修 `void rpc` 静默 bug + 空 catch 补日志 + admin 构建变绿 | `BroadcastPopup.tsx`、`Login.tsx`、`App.tsx`、`auth.tsx`、`qznb-admin accounts/index.vue` | `record_broadcast_delivery_event`、`record_auth_login_failure` | 低；补文件或去引用二选一 | 第 0 批（admin 干净 HEAD 复核） | 广播 view/dismiss 事件落库；登录失败统计写入；admin 构建通过 | 改回 `void` 调用（保留旧行为记录） |
| 第 7 批（P2 安全/数据） | 胶囊 RPC 化、定向消息与通知视图定夺、问候语义确认、游客图片门控、外键级联、审计缺口 | 2 个 RPC、2 条策略、1 个函数、2 个外键 | `time_capsules`、`notifications`、`greetings`、`admin_broadcasts`、`admin_nudges` | 中；C-02 涉及前后端契约 | 你定夺 C-02/C-06/C-07/C-09 的产品语义 | 用户定夺后实施；上线后直连 API 复核 | 策略/函数回滚到上一迁移版本 |
| 第 8 批（P2 样式收敛） | 样式冻结 + Chat.polish 拆分 + 深海块删除 + 青绿/深色弹窗统一 | `check-style-contracts.mjs`、`Chat.polish.css`、`styles.css:386` 段、`styles-light-cleanup.css` | 无 | 中；每段上线后真机核对聊天页；依赖旧后台去留定夺 | 第 0 批；逐页截图比对 | `!important` 总数停止增长；删 cleanup 后全站逐页截图与删前一致；无青绿主按钮残留 | 恢复被删的样式文件（保留备份分支） |
| 第 9 批（P2 架构/债务） | 仓库补 12 月迁移、类型重生成、死代码删除、模板清理 | 迁移补档、`database.types.ts`、死文件 2 个、qznb-admin 模板 | 迁移补档（只补记录，不改生产） | 低 | 第 0 批；C-10 | 仓库与生产迁移名比对一致；类型与迁移一致；构建/类型检查通过 | 删除的文件从 trash/备份分支恢复 |
| 第 10 批（大项，需另立任务） | 旧后台下线、radio/wave 合并、液态玻璃二选一 | 旧 Admin 整包 + 18 个 admin CSS、radio/wave、液态玻璃依赖 | 无 | 高；依赖新后台功能映射表与你点头 | 新后台 36 页签覆盖旧 28 页签逐项打勾 | 新后台覆盖旧后台逐项打勾；旧域名切流后旧包删除；radio/wave 共用 core | 旧包从备份分支恢复；域名切流回切 |

**每批通用验收：** 改完跑 `typecheck` + `build` + 相关单测；部署后用带版本号的地址强制拿新版核对（避开 Pages index.html max-age=600 旧缓存）；登录态交互用测试账号验证，不动真用户数据；每批上线后在后台「给栀的工单」建单记录。

---

## 附：未验证项总表（诚实记录）

1. 无真机、无云浏览器：首屏实际耗时、滚动帧率、内存增长、弱网表现均未实测。
2. 未登录生产账号：未量任何 Supabase 接口真实响应时间；63 项前后端调用链仍需管理员登录后真实会话验证。
3. 未核对 Edge Function 线上已部署版本是否为仓库源码（无 CI 部署步骤）。
4. 未读 `x-media` / `db-backups` 桶内对象内容，只计了对象数。
5. 生产 `profiles` 是否曾被利用过无法从库里判断（无 `updated_at` 列、无审计行）；需网关/PostgREST 请求日志协助排查。
6. 音乐站、电台站未做构建验证；qznb-admin 未在干净 HEAD 重建。
7. 41 个无前端直接调用的 RPC 未逐个读函数体与触发器引用；`limit(1000)` 4 处未逐条定位；`call.tsx` 分散的频道清理未逐路走查。
8. 空状态、遮挡/溢出类 UI 结论来自代码推断，需真机逐页核对。

*报告结束。本报告只做审计与计划，不含任何密钥、Token、密码。修复须按 §H 分批、逐批经你点头后实施。*
