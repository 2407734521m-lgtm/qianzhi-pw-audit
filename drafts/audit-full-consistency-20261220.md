# 全量一致性审计报告 — qznb 仓库

**审计时间**：2026-12-20 10:24–10:42 CST
**归属（2026-12-20 11:24 用户定）**：第一阶段（生产与仓库一致性、P0 迁移补档）由另一条线（“2”侧聊的整改分支 `feat/consistency-remediation-20261220`）继续做，本报告仅作审计底稿，本侧聊不另开整改线；该分支推完 PR 后再按新 main 复核本报告 Top 10。
**报告文件**：`~/workspace/goals/qianzhi-pw/hidden_files/audit-full-consistency-20261220.md`
**审计方式**：只读。5 路并行实查源码，未改仓库代码、未执行迁移、未动生产库、未跑构建/测试、未做登录态/真机验证。

---

## 0. 基底版本、时效边界与覆盖范围

### 0.1 基底版本（先写明，再谈结论）

| 快照 | HEAD | 日期 | 迁移数 | src/pages | src/components |
|---|---|---|---|---|---|
| 本地基底 `~/workspace/qznb` | `ae3b0af`（feat(feed): support animated GIFs and videos in posts） | 2026-11-21 | 128 | 66 | 131 |
| 只读对照快照 `/tmp/qznb-main-20261220` | `75f55df`（Merge PR #1175，删除主站旧管理员后台） | 2026-12-20 | 216 | 78 | 134 |

- 本地基底已比线上 main **滞后约一个月**（2026-11-21 → 2026-12-20），期间线上合并约 400 个 PR、新增 88 个迁移文件，并新增 `AUDIT_PHASE_5.md`。
- 对照快照是本次审计中以只读方式取得的：先用已注册的 `custom.github` 凭证核实线上 main 为 `75f55df`，再 `git clone --depth 1 --branch main` 到 `/tmp/qznb-main-20261220`（未动原仓库、未推未改）。`/tmp` 是临时目录，VM 重建会丢；如需长期对照，应把快照移到持久目录或直接更新本地仓库。
- 本地工作区另有**未提交修改**（`git status`）：`docs/admin-console-hardening-setup.md`、`scripts/check-admin-security.mjs`、`scripts/check-style-contracts.mjs`、`src/components/PostMedia.tsx`、`src/pages/Admin.tsx`、`AdminLogin.tsx`、`Home.tsx`、`Home.vibe.css`、`Login.polish.css`、`Login.tsx`、`src/styles-dock-rdev.css`、`src/styles-ios26-liquid-glass.css`、`src/styles-liquid-backdrop.css` 被改；另有未跟踪目录 `audit-phase1~5-work/`、`wave/`、`public/x-avatar.png`、`public/x-videos/`、`supabase/migrations/20261121100000_musicdl_version_seed_correction.sql` 等。本报告按磁盘现状审计，个别证据可能含未提交改动。

### 0.2 结论状态标记（全文通用）

- — 在 `ae3b0af` 基底中实查到的问题。
- — 在 `75f55df` 快照中已不存在/已修复，本地基底无法证实（11-21 之后才上线）。
- — 两树对照后仍未修，是当前线上仍存在的问题。
- — PR #1175 删除旧后台整包（`src/pages/Admin.tsx`、`src/pages/admin/`、`AdminLogin.tsx` 等）后文件级消失，**不是被重构收敛**，不可记为“已修”；相应问题需到 `qznb-admin` 仓复核。
- — 修复/功能上线时间晚于本地基底，只能以快照为准，未验证生产库与线上行为。

### 0.3 覆盖与未覆盖

- 已覆盖：6 项全部实查——①表/RLS/Edge Functions/前端类型；②状态管理/props；③私信/好友/匿名/动态状态机；④DESIGN.md（318 行）遵守情况；⑤重复工具函数/权限判断；⑥AUDIT_PHASE_1~5、AUDIT.md 与 `goals/qianzhi-pw/hidden_files/` 下各批审计报告的逐项复核。
- 未覆盖：`qznb-admin` 新后台仓（本次无快照，相关结论全部标“无法核对”）、生产库实况（授权、策略、Storage 桶策略、配置键值）、登录态/真机验证（旧报告中 BLOCKED 合计约 473 项）、构建产物数字（首屏字节、测试数均未重跑，仅转述报告）。
- 方法局限：静态审计为主；凡报告中引用“生产库回读”“部署 run 成功”“测试 N/N 通过”的数字均未重跑。

### 0.4 总览

| 类别 | 本地证实 | 新 main 已修 | 新 main 仍存在 | 随旧后台删除而消失 |
|---|---|---|---|---|
| 架构冲突 | 11 | 1（部分） | 8 | 2 |
| 数据冲突 | 12 | 5 | 5 | 1 |
| UI 冲突 | 10 | 3 | 6 | 1 |
| 权限冲突 | 8 | 3 | 4 | 1 |
| 遗留问题（旧报告） | FIX-1~4 共 31 项本地已修复；第 2~8 批全部晚于基底 | 第 2~8 批代码侧已确认上线 | 见 §5 遗留清单 | FIX-4 旧后台类 4 项 |

**一句话结论**：本地基底（11-21）的漂移与重复问题在新 main（12-20）已被大规模收敛（drift baseline、Batch 2~8、旧后台拆仓），但仍有 5 项数据层硬伤、好友/会话无共享 store、DESIGN token 体系缺失、权限判断 9 处各拉这四类问题在**新 main 仍存在**；另有 P0 自升超管的仓库补档缺失与问答归属检查缺失是当前线上最严重的两项遗留。

---

## 1. 架构冲突

### 1.1 全站没有好友/会话/帖子/资料的共享状态层

- 证据：全局 Context 只有 `src/auth.tsx:42`（Auth）、`src/lib/call.tsx:27`（Call）、`src/lib/groupCall.tsx:77`（GroupCall）、`src/lib/island/context.ts`。`my_friends`/`my_conversations` 被 4 处各自调用：`src/pages/Friends.tsx:306-312`、`src/pages/Chat.tsx:2059-2062`、`src/App.tsx:187-196`、`src/components/PostList.tsx:277`。
- 影响：同一份会话列表三处刷新节奏不同——Friends 是 realtime（180ms debounce）+ 15 秒轮询（`Friends.tsx:459-476`），App 只在 session/路由变化时查（`App.tsx:619,723`），Chat 转发时现查；Dock 红点与列表未读数可短暂不一致；竞态防护 `loadSequenceRef`（`Friends.tsx:300,425`）只在 Friends 页内有效，跨页无防护。
- 新 main 对照：未修。`Friends.tsx:425-432` 仍是六路 `Promise.all` + `requestId` 门；`App.tsx` 的函数改名 `fetchMessageUnreadCount`（`:193`）但仍是独立查询；新增 `src/lib/routeDataCache.ts`，但未见好友/会话共享 store。
- 建议修法：抽 `useInboxStore`（或沿用 island 的 `useSyncExternalStore` 模式），`my_friends`/`my_conversations`/`my_blocked_members` 只拉一次，各页订阅；realtime/轮询只写 store。

### 1.2 `Friends.load()` 局部失败导致整批旧数据滞留

- 证据：`src/pages/Friends.tsx:306-345`：`Promise.all` 六路后 `if (friendResult.error || requestResult.error || conversationResult.error)` 就跳过整个 `else` 分支，`setFriends/setReqs/setConversations/setBlockedMembers/setSentRequestIds` 全部不执行；且 `groupResult.error` 全程无人检查。
- 影响：一次网络抖动后好友/申请/会话/黑名单/已发申请全部停在旧值，用户会以为撤回/拉黑没生效而重复操作；黑名单尤其危险——拉黑失败与拉黑成功在界面上可能看起来一样。
- 新 main 对照：未修（`Friends.tsx:425-435` 同款结构）。
- 建议修法：按路分别 `setX`，失败的路只标错、不阻塞其他路；`groupResult.error` 同样处理。

### 1.3 未读数有三套真相，口径各不相同

- 证据：① `src/App.tsx:187-196` `fetchMessageUnread` 调 `my_conversations` 只返回布尔；② `src/pages/Friends.tsx:50,326` 逐会话 `unread_count: number`；③ `src/App.tsx:626-661` `notifUnread` 查 `notifications` 表 count，`src/pages/Friends.tsx:821-823` `loadNotifications()` 又独立查 `notifications … limit(50)` 再本地算未读数（还叠加 `notificationPrefs` 过滤，App 的 `notifUnread` 不经过该过滤）。Dock 红点是三布尔拼装：`src/App.tsx:1385-1395`。
- 影响：Dock 只能显示“有/无”，列表显示数字；`notificationPrefs` 关掉某类提醒后 Friends 数字变了、Dock 红点不变。
- 新 main 对照：部分改——`App.tsx:193` 改为 `fetchMessageUnreadCount` 返回数字且排除免打扰会话（`muted === true? 0: …`），但仍是独立查询，未与 Friends 合并。
- 建议修法：未读收敛到一个 `useUnread()`（会话未读数 + 通知未读数同源），Dock 与列表共用。

### 1.4 在线人数三处写、两处读，`member_presence` 被多端互相覆盖

- 证据：写——`src/App.tsx:398` 与 `:1248` 两处 `member_presence.upsert({onConflict:'profile_id'})`；`src/pages/Admin.tsx:125` 后台心跳 upsert。读——`src/pages/admin/Overview.tsx:241,259`（`admin_presence_summary` RPC 与 realtime `live.online` 二选一）；`src/components/AdminBroadcast.tsx:182` 直接读 `member_presence.updated_at, client_platform`。
- 影响：`onConflict: profile_id` 意味着同一账号网页/软件/后台三端的心跳互相覆盖 `client/device`，在线数与“最后在线/在哪端”口径打架。
- 新 main 对照：旧 `Admin.tsx` 心跳随 PR #1175 删除；App 两处 upsert 仍在（`:581,1599`），并新增 `src/lib/lastSeen.ts:5`；`startSitePresence` 仍只被 `App.tsx:1557` 一处使用。
- 建议修法：presence 按 `(profile_id, client)` 分行写、读时按人聚合；或只留 App 一处心跳，Admin 复用；并在总览处注释两种口径差异（实时连接 vs 活跃成员）。

### 1.5 个人资料被至少 9 处各自拉取，无共享缓存

- 证据：`profiles` 直查遍布 `Friends.tsx:231`、`MyProfile.tsx:144`（`select('*')`）、`MeHub.tsx:104,118`、`LoveWall.tsx:179`、`Topics.tsx:77`、`Greetings.tsx:30,35`、`MeFavorites.tsx:44`、`Chat.tsx:830`、`AdminMemberModal.tsx:45`；grep `profileCache|useProfiles|getProfile(` 零命中。唯一缓存是 Home 的模块级 `homeCache`（5 分钟，`Home.tsx:76-83`），只管首页。
- 影响：改头像/昵称后各页刷新节奏不一，旧名残留；每次进页重复拉取。
- 建议修法：`useProfiles(ids)` 带内存缓存 + realtime 失效，各页共用。

### 1.6 帖子列表三处各拉同表，首页与动态时序不一

- 证据：`src/components/PostList.tsx:222`、`src/pages/Home.tsx:154` 再查一次 `section='feed'`、`src/pages/MeHub.tsx:142,167`、`MePosts.tsx:32`、`Topics.tsx:58`、`MemoryCalendar.tsx:53`、`MeContent.tsx:42` 各自查。`src/pages/Discover.tsx:15-16` 注释自认：“PostList 内部没有共享的……这里用 key 换掉当前子页强制重挂载重拉”。
- 影响：发帖后首页（5 分钟内存缓存）/动态（每次挂载重拉）/我的三处新旧不一。
- 新 main 对照：未修（`Home.tsx:228` 仍独立查 `posts`，仅多选了 `moderation_status, hidden_reason`）。
- 建议修法：帖子列表收敛到 PostList + 一个轻量 feed cache；首页复用同一查询。

### 1.7 Props/类型约定不一致（5 组，本地证实；新 main 多数未变）

| # | 位置 | 冲突 |
|---|---|---|
| B1 | `src/components/PostList.tsx:138` 定义 `{ section, searchQuery = '', embedded = false, focusPostId = null}`；`Feed.tsx:5`、`Daily.tsx:13` 调用点传参不同 | `embedded` 语义（是否内嵌、发帖框是否显示）只在 Daily 启用，隐式约定 |
| B2 | `src/components/OptionSheet.tsx:25-33`（`value: string`）；`Chat.tsx:263,2642,3135,3180` | 消失时间把 mode+seconds 编进一个字符串（`'timed:60'`/`'after_read'`）再由 `saveDisappearingOption`（`:1199-1210`）解析；`''`/`'all'` 哨兵值各调用点含义不同，无类型保护 |
| B3 | `src/components/AdminReviewCenter.tsx:34,143` 用裸 `string`；`src/components/AdminApprovalCenter.tsx:15` 用严格联合 `'pending' \| 'approved' \| 'rejected' \| 'expired'` | 同一“审核状态”两套类型约束，`'approved'` 误传进 love/song 流转在编译期拦不住 |
| B4 | `ConversationPreview`/`Friend`（Friends 内联）、`ChatMessage`（`src/types/message.ts:8`）、`RelationshipState`（Member 内联） | 消息/会话/好友类型重复定义，字段增删需多处同步 |
| B5 | `src/components/FloatingDock.tsx:10`（无 count 字段）；`App.tsx:104-106` `unread?: boolean` | Dock 只认布尔红点，永远显示不了数字；与 Friends 列表内数字未读无统一口径 |

- 新 main 对照：B2 未修（`Chat.tsx:2034` 同款编解码）；内容侧已部分收敛——新增 `src/types/content.ts:8-23` 统一 posts/comments 的 pick；其余未变。
- 建议修法：`embedded` 改为显式联合 `variant: 'page' | 'embedded'`；消失时间改传结构化 prop 或抽 `DisappearingOption` 联合类型；每类状态机抽 string union；抽 `src/types/social.ts`；`FloatingDockItem` 加 `unreadCount?: number`。

### 1.8 超大文件与死代码（架构债务）

- `Chat.tsx` 本地 3304 行，新 main 约 4609 行（更大，未拆分）；`Chat.polish.*.css` 本地单文件 4360 行，新 main 已拆 8 文件（Batch 8 已修）。
- CSS `!important`：本地 CSS 内实测 4414 处，新 main 5325 处（口径受旧后台删除与新增代码双重影响，不宜直接解读为回归；Batch 8 冻结上限 6982 为另一口径）。
- 死组件：`QianzhiIslandNavigationActivity` 两树均存在，除自身测试外 0 引用，仍未删除；`TiltCard` 报告称 0 引用，未删除；`src/lib/useAvatar.ts` 全仓零引用（见 §5.5）。
- 依赖债务：`pglite` 两树 `package.json` 均有但未引用（本地 `:35`、新 main `:53`）。

---

## 2. 数据冲突

### 2.1 `site_settings` 任何登录成员可直读全部配置键

- 证据：`supabase/migrations/20261121094500_audit_phase4_drift_convergence.sql:43-45`：`create policy ss_sel on public.site_settings for select to authenticated using (true);`。前端直接读：`src/pages/admin/Settings.tsx:74` `.from('site_settings').select('key, value')`。本地全部 128 个迁移里没有任何 `GRANT... ON public.site_settings`，策略与授权在仓库里是不完整的（生产库的授权是库外补的，仓库重放无法复现）。
- 影响：任意 `authenticated` 成员可读全部键（含 `app_*` 等管理类配置），与“仅超管可读管理配置”的假设相悖。
- 新 main 对照：已修。`20261122153000_sync_permissions.sql:5` 注释明写原问题，`:41-49` 拆为 `ss_sel_public`（仅 `site_title` / `site_subtitle`，anon + authenticated）与 `ss_sel_admin`（`my_role()` 为 admin/super_admin）。
- 建议修法（针对本地基底）：照抄新 main 的拆分，并把表级 `GRANT SELECT` 写进迁移。

### 2.2 10 张前端在用的表在本地迁移里完全没有 `CREATE TABLE`

- 证据：前端 `from()` 引用但本地迁移无建表：`messages`、`conversations`、`conversation_members`、`friendships`、`notifications`、`feedbacks`、`game_profiles`、`favorites`、`broadcast_receipts`、`admin_broadcasts`。本地迁移只有对它们的 `ALTER TABLE` / `CREATE POLICY` / `CREATE INDEX`（如 `017_foreign_key_indexes.sql:19-20` 给 `messages` 建索引），属于“先有表、后补约束”的倒挂写法。另 `types.ts` 有但本地迁移无建表的还有 `invite_codes`、`page_views`、`musicdl_app_releases`。
- 影响：全新环境按本地迁移顺序重放会在 017/029 等处失败；仓库不是生产库的真实来源。
- 新 main 对照：已修。`20261122170000_drift_baseline.sql`（372 行、12 个 `create table`）一次性补齐；新 main 建表总数 118 张，是本地 77 张的超集（本地有、新 main 无：0 张）。

### 2.3 5 个前端调用的 RPC 在本地迁移里无定义

| RPC | 前端调用 |
|---|---|
| `withdraw_friend_request({target})` | `src/pages/Friends.tsx`、`src/pages/Member.tsx` |
| `public_admin_app_update()` | `src/App.tsx`、`src/components/AdminAppCenter.tsx`、`src/lib/installedApp.ts` |
| `get_page_views({p_key})` / `bump_page_view({p_key})` | `src/components/VisitCounter.tsx` |
| `clear_game_profile()` | `src/pages/MyProfile.tsx` |

- 其余 114 个前端 RPC 在本地迁移里均有定义，参数名逐一比对无误。
- 影响：好友撤回、访问量统计、管理版更新检查、清除游戏资料在本地基底对应的库上调不到函数。
- 新 main 对照：已修（`20261121103000_restrict_public_page_view_rpc.sql`、`20261121124000_revoke_anon_withdraw_friend_request.sql`、`20261121095000_audit_phase5_drift_convergence.sql`、`20261122170000_drift_baseline.sql`）。

### 2.4 `posts` / `comments` 的 `deleted_at` 列在本地与新 main 的迁移里都不存在，却被多处引用

- 证据：本地迁移中 `add column... deleted_at` 只有两处——`20261101040000_chat_experience_phase5.sql:28`（`messages`）和 `20261121093000_audit_phase3_drift_convergence.sql:21`（`albums`），**没有** `posts`/`comments`。但以下位置引用了它：前端 `src/components/PostList.tsx:222,250`、`src/components/GlobalSearch.tsx:68,71,74,77`、`src/pages/MeHub.tsx:142-143,187`（`.is('deleted_at', null)`）；迁移 `20261101013000_admin_analytics_overview.sql:112-114`、`20261108090000_guest_public_posts_readonly.sql:45,51,109,129`；009 的 `admin_set_post_hidden` / `admin_set_comment_hidden` 直接 `UPDATE... SET deleted_at`。
- 影响：全新环境重放会在 `admin_analytics_overview` 等处报 42703；`posts`/`comments` 的软删过滤依赖库外建列。
- 新 main 对照：仍存在。新增的 `20261205090000_admin_content_moderation.sql` 只给 `album_photos`/`timelines`/`wishes` 加 `deleted_at`，`posts`/`comments` 仍无 DDL；phase3 文件注释亦承认“全新环境按顺序重放仍会在那些迁移处失败”。
- 建议修法：补一则幂等迁移给 `posts`、`comments` 加 `deleted_at timestamptz`（与 `albums`/`messages` 的做法一致）。

### 2.5 `profiles.intro_video_path` / `intro_video_status` 列无 DDL，却被 3 个迁移的 RPC 读写

- 证据：`supabase/migrations/010_admin_role_null_guard.sql:92`、`015_secure_admin_rpc_permissions.sql:179,228-232`、`016_member_data_rpc_privacy.sql:74-79` 均读写这两列；本地与新 main 的迁移中均搜不到对应的 `add column`。但 `database.types.ts` 的 `profiles` Row 里有这两列（说明生产库有）。
- 影响：全新环境重放时，`submit_intro_video` 等函数的创建/首次执行会因列不存在而失败。
- 建议修法：补幂等 `add column if not exists intro_video_path text, intro_video_status text`（`profile_title` 列有正规迁移 `20261114042411_profile_title_display_visibility.sql:5`，可作参照）。

### 2.6 `admin_set_post_hidden` / `admin_set_comment_hidden` 仅存在于标注“未执行”的 009 文件中

- 证据：全仓唯一定义在 `supabase/migrations/009_admin_moderation_hidden.sql:1`，文件头自述“`009_admin_moderation_hidden.sql（未执行，仅供审阅；…）` / `严禁触发 migrate.yml`”。前端 4 处调用：`src/pages/admin/Moderate.tsx:79,92,176,208`，如 `:79` `supabase.rpc('admin_set_post_hidden', { p_id: p.id, p_hidden: hide})`。且该函数体依赖的 `posts.deleted_at` / `comments.deleted_at` 列在仓库里也不存在（见 §2.4）。
- 影响：管理员隐藏/恢复动态、评论功能调不到函数；若生产库是靠库外手动执行补上的，仓库重放的新环境必然缺失。
- 新 main 对照：仍存在（新 main 迁移中也只在同一份 009 文件里出现，无其他定义）。
- 建议修法：把 009 的两函数转为正式可执行迁移（或并入 drift 收敛迁移），并补 `deleted_at` 列定义。

### 2.7 `MeHub.tsx:149` 对无 `id` 列的 `post_likes` 查 `select('id')`

- 证据：`src/pages/MeHub.tsx:149`：`supabase.from('post_likes').select('id', { count: 'exact', head: true}).in('post_id', ownPostIds)`。`post_likes` 定义 `supabase/migrations/004_v2.sql:140-145` 为复合主键 `(post_id, profile_id)`，无 `id` 列；`types.ts` Row 亦只有 `created_at, post_id, profile_id`。PostgREST 会报列不存在，错误被忽略（`likeCount?? 0`），获赞数恒为 0。同文件 `:143` 对 `comments` 的 `select('id', …)` 是合法的，只有 `post_likes` 这一处错。
- 新 main 对照：仍存在（`MeHub.tsx:149` 一字未改）。
- 建议修法：改为 `.select('post_id', { count: 'exact', head: true})`。

### 2.8 先发后审：本地 `posts` 表无统一审核状态字段，下架语义四套并存

- 证据：src 内 grep `moderation_status|hidden_reason` **零命中**。动态下架只靠 `deleted_at`（`PostList.tsx:222`；`admin/Moderate.tsx:36` 查 `deleted_at` 非空当“已删”）；表白/歌声/段位却用 `status` 字符串 `'pending' | 'published' | 'rejected' | 'hidden'`（`LoveWall.tsx:437-448`、`SongWall.tsx:19`、`AdminReviewCenter.tsx:77-80`）；举报用 `'pending' | 'done' | 'rejected'`（`Moderate.tsx:134`、`AdminReviewCenter.tsx:180`）。
- 影响：巡查下架动态（删）与下架表白（hidden）不可互相复核；`MeContent` 计数只数 posts、不数 hidden；用户在“我发布的”里看不到被巡查藏掉的动态原因。
- 新 main 对照：已部分修。新增 `src/types/content.ts:8-23`（posts/comments 统一 pick `moderation_status, hidden_reason`），`PostList.tsx:947,1046` 渲染 `moderation_status==='hidden'`（作者可见），`MeContent.tsx:187-191` 用 `.or('moderation_status.eq.hidden,deleted_at.not.is.null')`；但 `Home.tsx:228` 只 select、不在前端过滤，仍靠服务端/RPC。另有迁移 `20261205120000_admin_auto_moderation.sql`。
- 建议修法：全站统一 `moderation_status`（`pending/visible/hidden/rejected`）+ `hidden_reason`，`deleted_at` 只留给用户主动删除；巡查下架只写 `moderation_status`。

### 2.9 状态词混用：“通过”有三个词

- 证据：好友用 `'pending'/'accepted'`（`Friends.tsx:309`、`Member.tsx:319`）；表白/歌声/段位用 `'pending'/'published'/'rejected'`；审批用 `'approved'`（`AdminApprovalCenter.tsx:15`、`admin/GameTab.tsx:14`）；举报处理用 `'done'`（`Moderate.tsx:134`）；广播回执 `location` 类用 `'denied'`、其他用 `'declined'`（`AdminBroadcast.tsx:451`、`BroadcastPopup.tsx:109`）。
- 影响：跨表复制粘贴即错；新接手者无法从字符串反推属于哪台状态机。
- 新 main 对照：内容侧已随 §2.8 收敛到 `moderation_status`；审批/举报/广播三处未核对。
- 建议修法：每类状态机抽 string union + 集中映射文案，禁止跨模块复用裸字符串。

### 2.10 仓库与生产漂移（C-01/C-10）：P0 自升超管的生产修复没有仓库补档

- 证据：两树均无 `20261220_profiles_self_promotion_fix` 迁移文件；新 main 仅 `20261220040000_record_versions.sql:42` 注释提及 `guard_profile_role_change` 触发器，无定义。生产修复本身据 P0 复核记录（2026-12-20 08:37）已在生产库实测通过（9 列授权 + 触发器 + 超管 2 人），但**仓库补档仍缺失**。
- 影响：仓库仍不是生产的真实记录，漂移会再次漏网；本地基底 128 迁移 vs 生产 211 条记录；新 main 216 个迁移文件，但 P0 补档、`couple_quiz_no_downgrade` 等生产专属迁移仍可能缺档。
- 建议修法：把生产库的修复（9 列授权 + `guard_profile_role_change` 触发器）落成一则补档迁移并入仓；此后凡生产库直改必须同日补仓（见 MEMORY 审计 C-10）。
- 另已证伪、无需修：本地基底的 `profiles` UPDATE 授权是干净的 9 列（`001_init.sql:67` 授 8 列 + `20261121090000_audit_phase2_drift_convergence.sql:61` 补 `phone`，无 `role`）；18 列漂移是 11-21 之后的生产库事件，本地基底无此问题。`SECURITY DEFINER` 函数的 `search_path` 亦已全部固定（逐函数头核对 234 个定义，0 个缺失；MEMORY 旧注“`admin_update_profile` 等未固定 search_path”在本地基底不成立，`010_admin_role_null_guard.sql:62` 已统一 `search_path=''`）。

### 2.11 后台健康检查请求不存在的 Edge Function `notify`

- 证据：`src/pages/admin/Settings.tsx:190`：`fetch(\`${supabaseBaseUrl}/functions/v1/notify\`, …)`，`r.notify = resp.status === 401? '正常': \`异常（${resp.status}）\``。`supabase/functions/` 下只有 9 个函数，无 `notify`（只有 `maintenance-notify`）。不存在的函数返回 404，健康检查恒显示 `异常（404）`。另：publishable key 以明文写进源码（本身是可公开 key，风险低，仅作卫生提示）。
- 新 main 对照：无法对照（`src/pages/admin/Settings.tsx` 已随管理后台拆仓消失）。
- 建议修法：改为调 `maintenance-notify`（POST 空体、带登录态，401/403 即视为通）或删掉该项探测。

### 2.12 `database.types.ts` 比本地迁移新，类型与迁移双向漂移

- 证据：`types.ts` 中有、本地迁移中无：Tables 13 张（§2.2 的 10 张 + `invite_codes`、`page_views`、`musicdl_app_releases`）、Functions 9 个（§2.3 的 5 个 + `admin_list_musicdl_app_releases`、`admin_publish_musicdl_app_release`、`public_musicdl_app_update`、`invite_nickname`）。反向：本地迁移有、`types.ts` 无的 12 个函数多为触发器/内部辅助，前端不调用，影响小。
- 结论：`types.ts` 是从较新的生产库生成的，滞后的是迁移，不是类型。修法是补迁移（§2.2/§2.3），而非重生成类型。新 main 迁移已完全覆盖 `types.ts` 的全部表与函数（`types` 有、新 main 迁移无：0 项）。
- 另：`types.ts` 未含 `overseas_*` 5 张表是**正确的**——它们 2026-11-17 建、2026-11-18 由 `20261118120000_drop_overseas_videos.sql` 全删。

### 2.13 核对通过的项（简列，均有证据）

- 游客门控与 profiles 可见性：`profiles` 的 `p_sel`/`p_upd` 只授 `authenticated`（`001_init.sql:3,6`），无 anon 授权/策略，anon 查 profiles 返回空，与前端假设一致；游客动态走 `guest_public_posts`（`20261108090000_guest_public_posts_readonly.sql:68-93`，授 anon + authenticated），与 `src/pages/GuestPosts.tsx:37-69,83,190` 的字段读取逐一对得上；`love_wall_guest_published` 同样授 anon。
- RPC 返回值：`my_conversations` 返回含 `unread_count bigint`（`20261101020500_friend_controls.sql:458-472`），与 `src/App.tsx:189-192,739-743` 的读取一致；`member_directory(q, lim, skip)` 参数与 `Friends.tsx:542`、`GlobalSearch.tsx:66`、`QuestionBox.tsx:98` 的调用一致；其余 114 个 RPC 参数名逐一比对无误。
- Edge Functions 契约：9 个函数与前端调用全部对得上——`admin-bulk-email`、`dev-feedback`、`friend-request-email`（含 `recipient_email_unavailable` / `rate_limited`）、`maintenance-notify`、`qq-avatar-import`、`group-call-token`、`location-reverse-geocode`（调已存在的 `claim_location_geocode_slot` 与 `location_geocode_cache` 表）、`username-login`（actions `login` / `email_recovery` / `revoke_device` / `revoke_all_devices`，与 `Login.tsx:127,136,162` 的读取一致）、`email-dispatch`（仅被其余 4 个函数服务端调用，无前端直调，正确）。
- `my_role` 调用时机：`AdminLogin.tsx:56` 的 `rpc('my_role')` 在登录成功后调用，`authenticated` 授权足够；`record_auth_login_failure` 授 anon + authenticated，未登录态调用合法。

---

## 3. UI 冲突

### 3.1 DESIGN.md §3.1：15 个 `--qz-*` token 只定义了 3 个，12 个从未定义

- 证据：DESIGN.md 定义 15 个 `--qz-*` token，本地只定义了其中 3 个（`--qz-surface`、`--qz-ink`、`--qz-danger`，均在 `src/styles-ios26-tokens.css:43-46`）。**12 个从未定义**：`--qz-canvas`、`--qz-surface-subtle`、`--qz-surface-hover`、`--qz-ink-secondary`、`--qz-ink-muted`、`--qz-border`、`--qz-border-strong`、`--qz-action`、`--qz-action-hover`、`--qz-focus`、`--qz-success`、`--qz-warning`。
- 实际在用的是一套**改名+改值**的 token：`--qz-bg`、`--qz-line`（≈ `--qz-border`，值 `#e7eaee` 与 DESIGN 一致）、`--qz-line-strong`、`--qz-accent: #526b8c`、`--qz-muted: #737d8b`、`--qz-surface-soft: #f6f7f9`、`--qz-faint`，另有 `--qz26-*`、`--visual-*`、`--premium-*` 三套并行体系。
- 值漂移：`--qz-ink: #202733`（DESIGN 要求 `#20242A`）；`--qz-danger: #bd5d68`（DESIGN 要求 `#C44747`）；圆角 token `--qz-radius-sm/md/lg: 9/14/18px`（DESIGN 要求 8/12/16px）。
- 新 main 对照：未修。`src/styles-ios26-tokens.css:45` 仍是 9/14/18px，`--qz-canvas`/`--qz-action`/`--qz-success` 等仍无定义。
- 建议修法：先裁决 token 终值（这是 MEMORY 待定事项里 DESIGN.md 6 项决策之一），再把 `styles-ios26-tokens.css` 的 `:root` 块按 DESIGN.md 补齐/改值，旧别名留作过渡。

### 3.2 DESIGN.md §3.1：禁硬编码颜色——TSX 内联硬编码色值量大

- 证据：`#22314a` 43 次、`#ffffff` 37 次、`#f8fafc` 34 次、`#e2e8f0` 28 次、`#202632` 26 次（`src/pages` + `src/components` 统计）。
- 反例：`src/pages/Friends.tsx:851-875`：整套 `.im-*` 样式直接写在 TSX 字符串里，全部硬编码（`background:#ffffff; border:1px solid rgba(34,49,74,.12); color:#22314a` 等，另有 `#b0404f`、`#d94f5c`、`#f1e8d5` 等与 token 无关的暖色）；`src/pages/Home.tsx:50-53`：分类色硬编码（`'暗恋心事': { bg: '#fdeef3', fg: '#c2437b'}` 等 4 组）；`src/pages/Home.tsx:364`：`style={{ color: '#97a3af', …}}`。
- 新 main 对照：未修（硬编码仍大量存在，`#3291FF` 33 次、`#ffffff` 28 次等）。
- 建议修法：按页面分批把内联色值迁入 `--qz-*`/组件 token；`Friends.tsx` 内嵌 CSS 优先抽成独立样式文件并走 token。

### 3.3 DESIGN.md §5：弹窗主按钮——本地违反；新 main 已修，但两套暖橙并存

- 本地证实：`src/lib/dialog.tsx:134-138` 的 `okBtn` 用 `background: var(--qz-accent, #526b8c)` 纯色；全仓无一处 `#de8f3e`/`#bf671f`。既不符合用户口径“主站弹窗主按钮走浅暖橙渐变 `linear-gradient(135deg,#de8f3e,#bf671f)`”，也不符合 DESIGN.md §3.1 的 `--qz-action: #252A31`（近黑）。**注意：DESIGN.md 与用户口径本身冲突**，需先裁决以哪个为准（用户口径更新、且为用户亲定，应以用户口径为准并修订 DESIGN.md）。
- 新 main 对照：已修。`src/lib/dialog.tsx` 重构，主按钮走 `fx3-dialog-btn-primary` class；`src/components/fx3/fx3-dialog.css:169-174` 为暖橙渐变，但色值是 `linear-gradient(135deg, #f9c784, #f09a52)`（更浅的暖橙），与用户口径 `#de8f3e/#bf671f` 不一致；另 `src/components/glass/glass.css:25` 与 `src/pages/MeHub.css:514` 仍用 `#de8f3e/#bf671f`。即同一产品出现两种暖橙主按钮，待对齐（P2）。
- 另：本地 `okBtn` 无 hover/pressed/disabled/focus 显式状态（仅 `cursor: pointer`），§5 要求五态齐全，判 P2。
- 根本问题：**DESIGN.md 已滞后于用户决策**：规范自 2026-11-15 未更新（两边 `diff` 无差异），而 11-21 之后用户已定多条与之冲突的口径——弹窗主按钮暖橙渐变（vs DESIGN 的近黑 `--qz-action`）、私信 Telegram 浅色版、新后台 Art Design Pro、Dock 浅色等。MEMORY 待定事项里的 DESIGN.md 6 项决策（印泥红去留、token 终值等）仍未决。建议先裁决 token 终值与“DESIGN.md vs 用户口径以哪个为准”，再修订 DESIGN.md，否则后续审计会反复判同一批“违反”。

### 3.4 DESIGN.md §4.3：私信配色——本地深海军蓝沉浸主题

- 本地证实：`src/pages/Chat.tsx:2358` 的 `.im-page` 是深海军蓝沉浸主题（`radial-gradient(…rgba(76,158,255,.72)…)` + `linear-gradient(180deg,#09254d 0%,#06152f 42%,#030a19 100%)`）；`:2366` 已方气泡 `background:rgba(28,54,91,.62)`、对方气泡同为深蓝系。与 DESIGN §4.3“subtle cool neutral 底 + 对方灰底、已方克制蓝 tint”不符。
- 新 main 对照：已修。`src/styles-chat-telegram.css:19` 定义 `--tg-blue: #3390ec`；`:71-81` 的 `.tg-dm` 下已方气泡纯蓝、对方气泡白底 `#fff` + 细边，与 DESIGN §4.3 及用户 2026-12-19 点选的 nazmul 像素版 Telegram 一致。

### 3.5 DESIGN.md §4.4：后台设计体系——旧后台不判违规；新后台属“体系外”

- 本地 `src/pages/Admin.tsx`（323 行）只是历史壳（import 一堆 `styles-admin-*` + `AdminWorkspace`），**不要当现行后台判违规**。新 main 已将其删除（PR #1175），与“旧后台已删、只留 admin.qianzhi.pw”一致。
- 新后台（qznb-admin）：本地检出是上游模板基底（`f3aaf58`，2026-06-01，Vue，包名 `art-design-pro`），工作区另有未提交改动（`.env.development`、`.env.production` 被改、`.husky/commit-msg` 被删——只记录，未动）。用户分支粗查显示主题走 Element Plus / Art 模板体系（`src/assets/styles/core/el-light.scss` 用 `--el-color-primary`；`tailwind.css:11` 的 `--art-primary: oklch(0.7 0.23 260)` 蓝色主色），与 DESIGN.md 的 `--qz-*` 体系**无对应关系**。即新后台实际执行的是 Art Design Pro 设计系统，DESIGN.md §4.4 未覆盖它。
- 建议修法：在 DESIGN.md 补一条，明确新后台执行 Art Design Pro、`--qz-*` 不适用（或明确以哪个为准），否则 §4.4 是一纸空文。

### 3.6 DESIGN.md §3.1：禁全站装饰渐变——违反

- CSS 中装饰性 `linear-gradient` 遍布（如 `linear-gradient(135deg,#7c6cf0,#a855f7)` 紫渐变、`linear-gradient(90deg,#e9a4bf,#fff0df)` 等各出现多次），与“不引入全站装饰渐变”冲突；`src/styles-air-ink.css:2` 的 AirInk 页是全屏深紫 radial 渐变（`#211423 → #09070d`），与主站白底方向偏离（属特定功能页，§1 允许多面，但未在 DESIGN.md 登记为例外）。
- 建议修法：盘点各渐变用途，装饰性渐变收敛到 token 或删除；AirInk 这类例外页在 DESIGN.md §4 登记。

### 3.7 其他 DESIGN.md 逐项结论

| 规范 | 结论 |
|---|---|
| §3.2 字体 | 基本遵守。字体栈与 DESIGN 一致：`src/styles-quiet-premium.css:17`；但 `src/styles.css`（主入口样式）中未找到全局 `font-family` 声明，字体依赖各样式层各自声明，未核实所有页面是否都落到该栈上（P2 未覆盖） |
| §3.3 间距/圆角 | 部分违反。4px 节奏大体遵守；圆角 token 9/14/18px 与 DESIGN 的 8/12/16px 不符（见 §3.1），新 main 未修 |
| §5 禁原生弹窗/select/日期选择器 | **遵守（本地与新 main 均遵守）**。本地 `src/` 无 `window.alert/confirm/prompt` 实调用（仅 `confirm()` 局部函数名与灵动岛内部 `alert()` 调度函数，均为站内实现）；无 `<select>` 实使用；无 `type="date"` 实使用。替代件明确：`src/components/OptionSheet.tsx:9`、`src/components/DateTimeField.tsx:3`、`src/lib/dialog.tsx`（站内 `alertDialog/promptDialog`） |
| §4.1 主站白底 | 基本遵守。`--visual-bg: #ffffff`；`scripts/check-style-contracts.mjs` 有断言“site canvas default must stay white”与单一 `:root` token 块；`package.json` 有 `check:styles` / `check:admin-styles`。但 `src/main.tsx` 导入约 20 层样式表，覆盖链复杂（P2） |
| §4.2 会员资料与社交 | 未覆盖。粗查未见违规证据；匿名区分、隐私标签等需结合页面实测 |
| §4.5 音乐空间 | 基本遵守（粗查）。Folia（`music/folia` 子模块）上游为深色主题，DESIGN §4.5 明确允许音乐用深色沉浸系统；本站 overlay 只有 `music/overlays/QianzhiEmbedBridge.tsx`（JS 桥，无样式），未发现全局样式冲突。Folia 子模块内部未逐项核对 |
| §4.6 灵动岛 | 基本遵守。`src/components/MusicIsland.css:70/97`：深色半透明胶囊 `rgba(7,8,12,.82/.92)`，圆角 999px；展开过渡 220ms 在 DESIGN 的 220–360ms 区间内；`src/lib/island/choreography.ts:56` 有 reduced-motion 分支。未覆盖：各状态是否 visibly distinct、是否遮挡页面控件，需真机核对 |
| §4.7 Dock | 基本遵守。`src/components/FloatingDock.tsx:81-83`：白色半透明 `rgba(255,255,255,.82)` + `blur(24px)`，浅色玻璃；`:72` 用 `bottom: calc(16px + env(safe-area-inset-bottom))`。未覆盖：窄屏是否遮挡内容、图标/激活态一致性，需真机核对 |
| §6 动效 | 部分遵守。时长分布以.15–.25s 为主，符合 120–360ms 区间；`prefers-reduced-motion` 在 ≥10 个文件中有处理，但未全仓覆盖；多层动效样式叠加，冲突风险未系统排查（P2） |
| §7 响应式 | 部分遵守。safe-area 多处使用 `env(safe-area-inset-*)`；触摸目标部分按钮达 44px，但也有 36px 的（如 `.im-send` 36px、`Friends.tsx:866` 工具栏 36px），未全仓达标；横向溢出、横竖屏、桌面内容宽度静态无法核实，需真机 |
| §8 无障碍与韧性 | 未覆盖。未系统核查 focus 可见性、icon-only 控件的 accessible name、仅靠颜色传达状态等问题 |
| §9/§10 护栏与检查 | 部分遵守。`check-style-contracts.mjs` 只断言白底 canvas、单一 `:root`、token 导入顺序，未断言 `--qz-*` 全量 token、未断言禁用原生控件、未断言主按钮渐变。建议扩断言，把本次发现的硬规则写进检查脚本 |

### 3.8 `.wrap` 底部留白 40px 小于 Dock 高度 72px

- 证据：两树 `styles.css:18` `@media(min-width:769px){.wrap{padding-bottom:40px}}` 仍在（Phase 1 B-3）。
- 影响：桌面端页面底部内容可能被 Dock 遮挡。
- 建议修法：桌面端 `.wrap` 底部留白改为 ≥ Dock 高度 + 间距。

---

## 4. 权限冲突

### 4.1 管理员用户名登录直调 `resolve_login_email` 已被撤销，浏览器调用必失败

- 证据：`supabase/migrations/20261031104452_026_secure_username_login.sql:74`（附注释“remove browser access”）：`revoke all on function public.resolve_login_email(text) from public, anon, authenticated;`，且该文件之后无任何重新授权。前端仍在浏览器直调：`src/pages/AdminLogin.tsx:190`：`supabase.rpc('resolve_login_email', { ident: id})`。用户名登录分支（`!id.includes('@')`）必然抛错，只有邮箱登录能走通。
- 影响：管理员用用户名登录失败（与 MEMORY 记载一致）。
- 新 main 对照：无法对照。新 main 已无 `src/pages/AdminLogin.tsx`（管理后台已拆到 `qznb-admin` 仓），须在 `qznb-admin` 侧核对是否已改走服务端。
- 建议修法：用户名解析改走 Edge Function 服务端调用（`username-login` 已有服务端路径），或恢复受限授权并做防枚举；前端调用点必须同步改。

### 4.2 权限 role 判断：字面比较 7 处 + `my_role()` 各自调用 9 处，无共享 hook

- 证据：`my_role()` 调用点（本地 9 处，各自 `useState` + 各自拉取，无共享 hook、无刷新机制）：`src/App.tsx:1112`、`src/main.tsx:91`、`src/pages/MyProfile.tsx:128`（存 `role` 字符串）；`src/components/PostList.tsx:261`、`src/pages/LoveWall.tsx:154`、`src/pages/AlbumDetail.tsx:149`、`src/pages/Board.tsx:72`（存 `isAdmin` 布尔）；`src/pages/AdminLogin.tsx:47`、`src/components/AdminSystemCenter.tsx:216`（一次性校验）。字面比较 `role === 'admin' || role === 'super_admin'`（本地 7 处）：`App.tsx:500`、`main.tsx:170`、`MyProfile.tsx:456`、`PostList.tsx:262`、`LoveWall.tsx:154`、`AlbumDetail.tsx:150`、`Board.tsx:73`。
- 分歧点（行为不一致）：
1. **登录校验双标**：`AdminLogin.tsx:47-65` 先调 `my_role`，再调 `admin_login_is_admin` 二次核验；而 `main.tsx:170` 与 `App.tsx:500` 只认 `my_role` 一次。两处对“什么是管理员”的判定 RPC 不一样。
2. **过期状态不刷新**：`PostList/LoveWall/Board/AlbumDetail` 的 `isAdmin` 只在挂载时拉一次；角色被改/撤销后，已打开的页面仍显示删除按钮（直至刷新）。`main.tsx` 有 `roleRefresh` 机制，`App.tsx` 没有。
3. **超管门控双通道**：旧后台内以 `Admin.tsx:179` `isSuper = verifiedRole === 'super_admin'` 为唯一源头向下透传 `isSuper` prop（10+ 组件），是好的；但 `AdminSystemCenter.tsx:249` 又自己调 `my_role` 算 `roleOk = role === 'super_admin'`，只用于健康检查展示——同一页内两种超管来源。
4. **命名空间碰撞**：`Chat.tsx:772` 的群组角色 `myGroupRole`（`owner/admin/member`）与站点角色共用 `admin` 字面量（`Chat.tsx:2544,2569,2600` 的群管理门控），虽是独立 state，但 grep 与新人接手时极易误把群管理员当站点管理员。
5. 角色中文标签三元重复 3 处，且文案不一致：`AdminAccountManagement.tsx:328` 与 `AdminMemberModal.tsx:145` 用“内容管理员/管理员”混写，`AdminBroadcast.tsx:645` 的 `admin` 标“管理员”——同一角色两种叫法。
- 为什么不是 P0：抽查未发现前端“无 `my_role` 即放行”的分支——各处失败时默认非管理员；真正拦截在服务端 RLS/RPC。前端分歧只影响按钮显隐，不影响越权。
- 新 main 对照：未修，且新增一处——`my_role` 调用点 7 处（旧后台两处随文件删除；新增 `MeSettings.tsx:277`，且该处把 RPC 结果又转成 `role = fromRpc.isAdmin? 'super_admin': 'member'`，与别处直接取 `my_role` 返回值口径不同）；字面比较仍 7 处（`main.tsx` 一处消失，新增 `lib/appDownloads.ts:190` `isAdminRole`）；`main.tsx` 在新 main 已无 `my_role`/角色逻辑（后台迁出后主站入口不再守后台门）。
- 建议修法：新建 `src/lib/useSiteRole.ts`（`{ role, isAdmin, isSuper, refresh}`，单例拉取 + `roleRefresh` 事件），9 处调用点全部改用；`AdminLogin` 的 `admin_login_is_admin` 二次核验若确有必要，收进该 hook 的登录分支并注释原因，否则删除；角色中文标签抽成 `roleLabel(role)`；群组角色改名 `myChatGroupRole`。

### 4.3 二级 PIN 门控：无前端共享状态，门控全靠服务端

- 证据：本地全仓**不存在** `pinVerified` / `pin_verified` / `isPinVerified` 任何状态（grep 零命中）。PIN 只在 `src/pages/AdminLogin.tsx:8,82-157` 一个文件里走完（`admin_secondary_password_status` → `secondary_pin_verify/setup`），改密码在 `src/components/AdminSecondaryPassword.tsx:64`。唯一的前端记载是 `src/main.tsx:167-168` 注释：“DB returns a restricted role until the current Supabase session verifies its PIN”（即 `my_role()` 在 PIN 未验证时返回受限角色，前端只凭这个返回值守门）。
- 影响：若服务端某次回归把未验证 PIN 的会话也返回完整 `admin/super_admin`，前端 `main.tsx:170` / `Admin.tsx` 会直接放行——前端没有任何第二道检查。这不是已证实的漏洞，是单点依赖。
- 新 main 对照：未变——快照内 `pinVerified/pin_verified` 仍零命中；`AdminLogin.tsx` 随旧后台迁出，新 main 主站仓内已无 PIN 流程，需到 `qznb-admin` 仓复核。
- 建议修法：不建议前端自造 PIN 状态（会与服务端漂移）；建议在 `useSiteRole`（§4.2）里显式暴露 `pinVerified` 语义——即 `my_role` 返回受限值时明确标记 `pinPending: true` 并在后台入口展示“需验证二级 PIN”，让“未验证”成为可见状态而非隐含空值；并在审计回归里加一条“未验证 PIN 的会话调 `my_role` 必须不返回 admin”的断言。

### 4.4 问答可被匿名覆盖（C-08）

- 证据：新 main `20261220030200_couple_quiz_completed_immutable.sql:78` 只剩 `where status <> 'completed'`。残余风险仍在：函数无 `auth.uid()` 归属检查，知道 UUID 可改写 in_progress 会话（Batch 2-3 复核已核实）。
- 影响：情侣问答站的进行中会话可被知道 UUID 的人改写。
- 建议修法：独立设计归属凭证（提交时校验 `auth.uid()` 与会话归属绑定），不能只靠 `status <> 'completed'`。

### 4.5 转发绕禁言（C-04）

- 本地无法证实（本地无对应迁移）；新 main `20261220030000_forward_chat_message_mute_guard.sql:52` 加 `member_moderation_allows('chat')` 校验。已修。

### 4.6 维护订阅滥用（C-05）

- 本地仍坏：`App.tsx:268` 仍直插 `maintenance_notify_emails`；新 main `App.tsx:407` 改走 `maintenance-subscribe` Edge Function + `20261220030100` 收紧 `mne_ins` 为仅管理员。已修。
- 但原报告“攻击者可自选 token 直插 + 自行确认”路径已被 Batch 2-3 复核证伪，改为“未证实”；残留疑点：`maintenance-subscribe` 是否转发访客 `cf-connecting-ip` 做限速未证实；且 `maintenance-subscribe` 源码不在 qznb/main（列入第 9 批）。

### 4.7 定向消息仅超管、通知只见本人（Phase 4）

- 本地函数只验 admin；新 main Batch 7：`admin_send_notification_campaign` 定向要求 super_admin（迁移 `:43` “targeted notification requires super administrator” 42501），`admin_send_member_message` 本就仅超管；新增 `admin_list_notifications`（迁移 `:130`）解决通知管理员视图受限。已修。

### 4.8 禁言/封禁状态机三处各表一词，且发送侧前端零检查

- 证据：用户端 `MeHub.tsx:15-24` 本地 `ModerationRestriction`（`'community_mute' | 'chat_mute' | 'interaction_suspend'` + `banned_until`）读 `my_account_status`（`:110`）；管理端 `AdminMemberModeration.tsx:6-9,21` 同名 `ActionType` 另加 `'warning'`（管理端多一个值，用户端无）；审计文案另有 `member_ban/member_unban`（`admin/Logs.tsx:41-42`）。且 `Chat.tsx`/`PostList.tsx` 全文 grep `mute|banned|restrict|accountStatus` **零命中**——禁言只在 MeHub 展示横幅，发送侧是否拦截全靠服务端；若服务端漏拦，前端会放行、只在事后报错。
- 新 main 对照：未修（`MeHub.tsx:23,103` 同款 `my_account_status`）。
- 建议修法：抽共享 `useMyRestrictions()`，Chat/PostList/好友申请入口发送前先读后禁；`'warning'` 是否进用户端枚举需定夺。

### 4.9 其他权限相关（未修/待定）

| 项 | 状态 |
|---|---|
| `public_*` 更新 RPC 无门控（Phase 5 C S3） | 未修复（待定夺）。FIX-5-10 迁移注释明说“保持生产现状”，未加门控 |
| 健康探针 key 归属（Phase 4） | 本地 `Settings.tsx:191` 仍硬编码 `sb_publishable_4dNtXkAYz6Q2KE0hZdZyKw_vF7b9T5q`；新 main 该文件已删，新后台探针未核对 |
| 改密码不验旧密码（Phase 2 S15） | 未修复。本地 `MeAccount.tsx` 无“旧密码” |
| 无 TURN 只有 STUN（Phase 2 S26） | 未修复。两树 `call.tsx` 均只有两个 Google STUN，无 `turn:`；跨网通话需真机定性 |
| 信任设备/限流登录链接开关（Phase 2 S1/S2） | 未修复。`deploy.yml:19` 仍引用仓库变量 `VITE_USERNAME_TRUSTED_DEVICE_ENABLED`；是否开启取决于 GitHub 变量值，需用户决策 |
| `admin_update_profile` 禁改超管目标（Phase 4） | 本地无法证实；新 main 已修（`20261121114000_guard_admin_profile_edit_target_role.sql`，限制普通管理员改管理员资料） |
| 胶囊未到期可读 tc_sel（Phase 3） | 本地未修（FIX-3-11 注释明言保持无门控）；新 main 已修（Batch 7 `20261220120000_audit_batch7_security_data.sql:14` 加 `open_at` 门控，作者/管理员豁免） |
| 删号外键阻塞（C-11） | 本地无法证实；新 main 已修（Batch 7 迁移两处外键改 `ON DELETE SET NULL`） |
| 直删无审计（C-13） | 本地未修；新 main DB 侧已修（Batch 7 新增 `admin_purge_post` 等三个 purge RPC，迁移 `:202`），前端旧文件已删 |
| 三函数 `search_path` 含 `pg_temp`（C-20） | 未修复。本地 `20261031140000_038_authorized_request_queue.sql:29,94`；新 main `20261213210000_admin_fill_data_fields.sql:89` 仍有 `pg_temp` |
| 匿名分析 RPC 可刷量（C-21） | 未修复。两树 `VisitCounter.tsx:23` 仍调 `bump_page_view`，无频率限制 |
| `videos` 桶全员可读（C-30） | 已证实无问题（纠正旧记录）：`videos_sel` 仅本人/管理员/已批准视频可读 |
| `bootstrap_super_admin`（C-25）、`resolve_login_email` 授权本身（C-26）、17 函数 `search_path=public`（C-27）、分群 ALL 策略（C-29） | 已证实无问题，无需修 |

---

## 5. 遗留问题（旧报告逐项复核）

### 5.1 FIX-1～FIX-5 逐项复核结论

- **FIX-1～FIX-4 共 31 项：本地已修复**（commit 可查：FIX-1 `da9018e` PR #755、FIX-2 `70e8040` PR #759、FIX-3 `706514a` PR #761、FIX-4 `e895dff` PR #766；新 main 同样已修复）。其中 FIX-4 的 4 项（FIX-4-1 三页签入口、FIX-4-2 药丸/齿轮死路、FIX-4-3 匿名提问子栏、FIX-4-4 段位撤销、FIX-4-6 五处小修）在新 main 是“随旧后台删除而不适用”，不是代码级修复。
- **FIX-5 共 10 项：本地无法证实**（FIX-5 提交 `d89b632` PR #772 存在于本地 `git log --all`，但不在本地 HEAD 祖先链内；本地无 `AUDIT_PHASE_5.md`）。新 main 已修复 7 项：FIX-5-1 签名页铺底音关不掉（新 main `signature/index.html:2572` 有 `stopPad()`）、FIX-5-2 固定导出截尾（`OUTRO_MS = 3000`）、FIX-5-4 文档+fee=8、FIX-5-5 过时文案（文件已随旧后台删除）、FIX-5-7 更新检查竞态（新 main `App.tsx:567-590` 先 `await upsert` 再调 RPC；本地 `App.tsx:386-425` 仍是 `void …upsert` 不 await）、FIX-5-10 漂移收敛 part 4（新 main 存在 `20261121095000_audit_phase5_drift_convergence.sql`）。FIX-5-3 “堯”账号 overlay 无法直接证实（内容是 gzip+base64 编码 blob）；FIX-5-6 未逐项核对；FIX-5-8 Jamendo secret 需 Cloudflare API 核对，仓库内无法证实；FIX-5-9 宽限 5 秒 vs 25 秒待用户定夺，未改代码。

### 5.2 第 2～8 批（全部晚于本地基底，本地无法证实；新 main 代码侧已确认上线）

| 批次 | 新 main 结论 | 残留 |
|---|---|---|
| 第 2 批 Chat 按需列 + 轮询降频（PR #1160） | 已修复。`MESSAGE_COLUMNS`（`types/message.ts:14`）、Chat `select('*')` 0 处、维护 30 秒、配置 60 秒、Friends 60 秒 + 仅可见、Home `lim: 50` 均已确认 | `member_directory` 超 50 人后作者名查不到需改库（另立批）；`love_wall_published()` 误报 |
| 第 3 批安全（PR #1162） | 已修复。3 个迁移均在（`20261220030000/30100/30200`），函数体/策略已确认 | C-08 残余归属风险；maintenance-subscribe 源码缺失列入第 9 批 |
| 第 4 批首屏拆包（PR #1167） | 已修复。顶栏玻璃整块撤掉、`dialog.tsx:8` `GlassDialog` 懒加载、MusicIsland 握手节流均已确认；preload 194,388 B 数字本次未跑构建，未复核 | 真机与弱网首屏测试仍待做 |
| 第 5 批死入口（PR #1168） | 已修复。Explore 补话题广场/命运笔记本卡片已确认 | `/music` 假阳性、`/admin` 有意、`/capsule` 与 `/wishes` 在 f61c228 基底已有入口（Batch 0 静态漏查） |
| 第 6 批 D-04 空 catch（PR #1169/#1170） | 已修复。`auth.tsx:96`、`App.tsx:820,1294` 三处日志在；`site config load failed` 在新 main 已无（PR #1170 撤回已确认） | 其余空 catch 未动（见 §5.4 D-04） |
| 第 7 批安全/数据（PR #1172） | 已修复（DB 侧）。迁移 `20261220120000` 存在：tc_sel 门控、定向通知仅超管、新增 `admin_list_notifications`、三个 purge RPC、外键 SET NULL 均已确认 | 前端 `AdminNotificationCenter`/`Moderate` 在新 main 已随旧后台删除，新后台侧未核对 |
| 第 8 批样式收敛（PR #1173） | 已修复。`styles-light-cleanup.css` 已删、`Chat.polish.*.css` 8 个分块存在、`check-style-contracts.mjs:122` 冻结 6982、`App.tsx` 青绿已清、深海块已删 | D-UI-06 `!important` 实测 5325 处（另一口径）；圆角/字号/硬编码未覆盖 |

### 5.3 Phase 1～4 未修项（摘录仍未修的）

- Phase 1：A-S1 `/admin` 行为矛盾（`App.tsx:210` `AdminRoute` 无条件回 `/`，同时 `:1339` 未登录渲染 `AdminLogin`）；A-S6 绝对路径与 base 不一致（两树 `index.html:7,10` 仍是 `/mobile-polish.css`、`/logo.svg`）；B-3 `.wrap` 40px（见 §3.8）；C-Q1 落地页旧文案“把我们的青春，留在这里”（两树 `App.tsx` 仍有）；C-Q10 两套改密 UI（`ResetPassword` 与 forgot 态并存）；L-03 注册协议默认勾选——代码侧已解决（两树 `Login.tsx` `policyAccepted` 初始均为 `false` 且有门禁），但第 1 阶段云浏览器称“默认已勾选”，仍待用户手机确认。
- Phase 2：S10 两套改密 UI；S12 设备页无其他设备列表（`MeDevices.tsx` 只有“退出其他设备”按钮）；S15 改密码不验旧密码；S16 表白墙无点赞；S26 无 TURN；S29 Chat 全量无分页——本地未修，新 main 已大幅缓解（`select('*')` 0 处、`MESSAGE_COLUMNS`、PAGE_SIZE = 50、无 12000 轮询）。
- Phase 3：P3 “我的评论”无列表、各列表 50/100 上限无分页、卡片进原页只跳列表；热门特效自动上新无实现；灵动岛去留已闭环（用户 2026-11-21 已定“灵动岛已上线，不删”）。
- Phase 4：邀请码口径（普通 vs 超管）未逐行核对；公告横幅保存口径（本地 `BoardMgr` 仍直写 `site_settings`）；`ss_sel=true` 收紧——本地 FIX-4-7 注释保持 `using (true)`，新 main 已修（见 §2.1）；NAV_GROUPS 死 id `broadcast`（本地 `AdminWorkspace.tsx:24,47` 仍有，`Admin.tsx` TABS_ALL 无；新 main 随旧后台删除消失）；`admin-bulk-email`/`maintenance-notify` 无 CI 部署步骤（`.github/workflows/verify-pr.yml` 只 `deno check`）。

### 5.4 A/B/D/E 线遗留（摘录）

- A 线：两套后台并存——本地仍成立；新 main qznb 仓内已解决（旧后台删除），新后台在独立仓未核对。Folia 版本漂移——本地文档 v0.7.27、检出 0.7.28；新 main 文档已更新至 v0.7.29（`FOLIA_UPSTREAM.md:4,15`），子模块未检出，检出版本无法核对。
- B 线性能：P1-02 全局 CSS 20 文件/`!important`——新 main 部分（Batch 8 拆分 + 冻结）；P2-12 超大组件未修（新 main Chat 约 4609 行）；P1-14 `select('*')` 25 处——新 main Chat 已清零，其他文件未逐个核对；P2-11 无 `_128`/`_480`——本地缺失，新 main 小图派生已存在（`media.ts:76`）。
- D 线 UI：D-UI-01 深海块靠 `!important` 反向覆盖——本地仍在（`styles.css:386`），新 main 已修（Batch 8 删除）；D-UI-02 青绿残留 4 处——本地仍在，新 main 已修；D-UI-15 Chat.polish 单文件——本地仍在（4360 行），新 main 已拆 8 文件；D-UI-07 圆角 20 档 / D-UI-08 7–9px 字号 / D-UI-09 颜色硬编码 / D-UI-10 1875 内联 style / D-UI-11 19 层引入链——均未核对（无批次覆盖）；D-L-07 死组件、D-L-21 `pglite` 未引用——均未修复。
- E 线质量：D-01 void rpc ×3——本地仍在（`BroadcastPopup.tsx:168,190`、`Login.tsx:196` 均为裸 `void …});`），新 main 已修复（三处均带 `.then(() => undefined, () => undefined)`）；D-04 空 catch 约 55 处——本地仍在，新 main 部分修复（Batch 6 仅补 App/auth/Login/Chat 关键链路 3 处日志，其余未动）；D-05 `any` 泛滥未修复（本地 `App.tsx:270`、新 main `:315` 仍有 `as any`）；D-06 超大文件未修复；D-07 死文件 5 个未删除；测试覆盖本地 E 线实测 45 文件/329 测试（本次未跑），新 main Batch 0 实测 138 文件/1661 测试（本次未跑，未复核）。
- Phase 5（仅新 main 存在，134 项）：代码层面有结论的——B16 轻音乐关不掉已修复、 B24 固定导出截尾已修复、B23 MP4 导出已修复（`signature/index.html:3054` 有 `video/mp4` muxer）；未修——C S3 `public_*` 无门控、C S1 音乐下载版三方不一致（部分/未证实）、C S2 管理版历史缺 1.1（需生产库）、A S1 宽限 5 秒 vs 25 秒（待用户定夺）；其余 A 线 13 项、C 线 26 项为 BLOCKED，需真实会话/真机验证。

### 5.5 重复实现清单（第 5 项审计汇总）

| # | 重复组 | 优先级 | 本地基底 | 新 main（75f55df）对照 |
|---|---|---|---|---|
| 1 | `formatTime` 同名异义（字符串日期 vs 秒数） | P1 | 4 处定义；日期版空值文案分歧（`时间未知` vs `暂无记录`） | 字符串版随旧后台删除；秒数版 2 处仍在 |
| 2 | 相对时间/日期内联 | P2 | `timeAgo`（`src/lib/time.ts:2-8`，有单测）+ 6 套内联 | `formatFeedTime` 已抽至 `lib/myFeed.ts`；其余 4 套仍在 |
| 3 | `mm:ss` 时长格式化 | P1 | 8 处、3 种行为（补零/不补零、守卫不一）；`lib/call.tsx:37` 无守卫可吐 `NaN:NaN` | 全部仍在，分歧被单测锁定 |
| 4 | 文件大小格式化 | P2 | 4 处、3 种舍入/空值口径 | 旧后台 2 处删除；**新增 3 个 `formatFileSize` + 1 个 `formatBytes`，恶化** |
| 5 | 头像 URL/组件 | P2 | `useAvatar.ts` 死代码（零引用）+ 3 内联 Avatar；共享版 `Photo.tsx:9` 只有 `Member.tsx:292` 在用 | Friends 已收敛至 `NazmulAvatar`；Board/PostList 仍在；`useAvatar` 仍死；新增缩略图体系（`thumbPathFor`/`useThumbSignedUrl`/`makeThumbFile`，头像改走 `_128`） |
| 6 | 权限 role 字面判断 | P1 | `my_role` 9 处、字面比较 7 处 | 7 处调用、7 处比较；新增 `appDownloads` 一处、`MeSettings` 口径分歧（见 §4.2） |
| 7 | 二级 PIN 门控 | P1 | 无前端 `pinVerified` 状态 | 未变（PIN 流程已随旧后台迁出，主站仓无从复核） |
| 8 | 复制到剪贴板 | P2 | 6 处直调，无共享 helper，兜底口径三样，无一处有 `execCommand` 兜底 | 旧后台 4 处删除；新增 `recruit.ts:555` 与 `ScriptCopyBtn.tsx:20` 两套兜底，仍无共享函数 |
| 9 | 下载/导出 Blob | P2 | 4 种写法 | 旧后台 3 处删除；主站仓内已无存量 |
| 10 | 图片压缩/缩略图 | P1 | `downscaleImage`（`media.ts:310`，含 GIF 守卫）+ Login/Wallpaper 内联绕过（无 GIF 守卫，GIF 背景会被压成静态 JPEG） | `downscaleImage` 已收敛至 `canvasToJpeg` + 缩略图体系；两处内联仍在 |
| 11 | 未读数计算 | P1 | 免打扰也亮红点 | **已修**（`fetchMessageUnreadCount`，排除 muted） |
| 12 | 在线心跳/Presence | P2 | 3 处 upsert + 两套在线定义 | 后台 1 处删除；App 2 处仍在，第一处改为 `await`（FIX-5-7） |
| 13 | 防抖/节流 | P2 | 无通用 `debounce`（grep 零命中） | 未变 |

### 5.6 核心流程状态机冲突汇总（第 2+3 项审计）

| # | 流程 | 优先级 | 结论 |
|---|---|---|---|
| C1 | 好友关系两套并行实现 | **P0** | Friends 页读 `my_friends` + `friend_requests` + `friendships.status='pending'` 直查 + `my_blocked_members`（`Friends.tsx:306-312`）；Member 页读 `relationship_state` RPC（`Member.tsx:91-100`）。同一对用户两页读不同接口，口径漂移时两页会同时显示“已是好友”和“等待通过”。新 main 未修 |
| C2 | `send_friend_request` 返回值裸字符串枚举 | P1 | Friends 处理 `'sent' \| 'accepted' \| 'already_friends' \| 'already_pending'` 四种；Member 只处理后三种，其余落入 `else` 当“已发送”；`withdraw` 返回 `'withdrawn'` 只在 Member 判断，Friends 根本不读 `data`。服务端新增返回值（如 `'blocked'`）时两页行为分叉 |
| C3 | 拉黑后“好友关系”与“会话访问”无联动回读 | P1 | block/unblock 成功后只调 `load()`，不清理本地 `conversations`；若服务端仍返回被拉黑者的会话，列表里人还在，只是点进去才被拦——与 Member 页文案“双方将无法查看或发送彼此的私聊”不一致 |
| C6 | 消息撤回无本地乐观删除 | P2 | `Chat.tsx:2013-2024` 调 `delete_chat_message` 后全量重拉；realtime 与手动 `load()` 之间有窗口，撤回瞬间对方若正在 load 可能先看到旧消息再刷新。新 main 未修 |
| C7 | 消失消息 | P2 | 前后端口径一致，不算 bug；缺口：① `Chat.tsx:743-749` 只在 load 时读一次 `disappearing_mode`，对方改模式后 banner 脱节；② `finishVanish`（`:553-571`）本地先过滤再调 cleanup，若 cleanup 失败，消息只在本地消失、重进会话会“复活”。新 main 未修 |
| C8 | 匿名提问 `QuestionBox` 的 `status` 字段形同虚设 | P2 | `status` 裸 `string`（`QuestionBox.tsx:13-14`），前端只消费 `'pending'`，无 `'answered'`/`'rejected'` 分支；回答后靠 `answer/answered_at` 是否为空判断 |
| C9 | 禁言状态机三处各表一词，发送侧零检查 | P2 | 见 §4.8 |
| C10 | 左滑隐藏会话“5 秒撤销”只在 Friends 本地 | P2 | `pendingHiddenIds`（`Friends.tsx:216-217`）+ 延迟调 `hide_conversation`；跨页即丢。新 main 未修 |

已核实不是问题的项（免得重复修）：`saveDisappearing` 是先 RPC 成功再 `setDisappearingMode`（`Chat.tsx:1173-1190`），不是乐观更新；`Friends.load()` 有 `loadSequenceRef` 防重叠请求互相覆盖；`after_read` 的已读联动在服务端迁移里真实存在（`20261116235500_disappearing_messages.sql:230-245`）；`PostList.toggleLike` 是先等写完再 `load()`，无乐观点赞——与 `voteForImpression`（乐观更新 + 失败回滚）风格不一致，但不算 bug。

### 5.7 假阳性清单（原报告定性有误，本次确认，不返工）

- Batch 0 #1/#2/#3/#4/#5：`/jobs`、broadcast-wake、小图、液态玻璃、5 个 RPC 均因本地分支落后而误报，新 main 均存在。
- Batch 0 #13 `guest_browse_enabled`：误报，key 本就如此。
- C-12 游客图片门控：假阳性（`love_wall_media_public_readable` 两分支均已要求 `status='published'`，审计写错列名）。
- A-S3 `/music` 空 div、D-L-02：假阳性（`MusicIsland` 全屏嵌音乐站），不返工。
- C-Q4 / Phase 2 S29 相关“首页表白全量”：服务端已有 limit 100（`007/008_love_wall.sql`），属误报。
- Phase 2 S25 相关 F3“已读回执假功能”说法不准确：服务端早已分离回执与未读清零，`20261212191000` 只是堵竞态。
- C-05 原攻击路径描述已更正为未证实（见 §4.6）。

### 5.8 验证缺口（本次审计无法证实，需另行安排）

- 登录态 BLOCKED 合计约 473 项（Phase 2: 106 + Phase 3: 152 + Phase 4: 175 + Phase 5: 40），需可登录测试账号。
- qznb-admin 相关结论（Batch 0 #8/#20、D-L-10、D-02、P1-05、§4.1 的 `resolve_login_email` 新后台侧、§4.3 的 PIN 流程）因快照缺失全部无法核对，需另取 qznb-admin 快照复核。
- 生产库实况（授权、策略、Storage 桶策略、配置键值、P0 补档是否已入库）仓库无法证实。
- 真机验证积压：字号/行高全量、§4.2 匿名区分、岛/Dock 各状态可见性与遮挡、横向溢出、横竖屏、焦点可见性与 aria、Phase 5 的听觉项（B15 轻音乐听觉）等。

---

## 6. 按优先级排序的 Top 10 清单

| # | 优先级 | 问题 | 状态 | 证据 |
|---|---|---|---|---|
| 1 | **P0** | P0 自升超管的生产修复没有仓库补档，仓库仍不是生产的真实记录 | 新 main 仍存在 | §2.10；两树均无 `20261220_profiles_self_promotion_fix` 迁移文件 |
| 2 | **P0** | 情侣问答 `couple_quiz_submit` 无 `auth.uid()` 归属检查，知道 UUID 可改写他人 in_progress 会话 | 新 main 半修复、残留 | §4.4；`20261220030200_couple_quiz_completed_immutable.sql:78` 只剩 `where status <> 'completed'` |
| 3 | **P0** | 本地基底过期一个月（11-21 → 12-20，88 个迁移缺失）；本次对照快照在 `/tmp`，VM 重建会丢 | 遗留流程问题 | §0.1；本地 128 迁移 vs 新 main 216 |
| 4 | **P1** | `posts`/`comments` 的 `deleted_at` 列两树皆无 + `admin_set_post_hidden` 只存在于标注“未执行”的 009 文件 | 新 main 仍存在 | §2.4、§2.6；`009_admin_moderation_hidden.sql:1` |
| 5 | **P1** | `profiles.intro_video_path` / `intro_video_status` 列无 DDL，却被 3 个迁移的 RPC 读写 | 新 main 仍存在 | §2.5；`010_admin_role_null_guard.sql:92` 等 |
| 6 | **P1** | `MeHub.tsx:149` 对无 `id` 列的 `post_likes` 查 `select('id')`，获赞数恒为 0 | 新 main 仍存在（一字未改） | §2.7；`004_v2.sql:140-145` |
| 7 | **P0** | 好友关系两套并行实现（Friends 六路直查 vs Member `relationship_state` RPC），全站无好友/会话共享 store | 新 main 仍存在 | §5.6 C1、§1.1；`Friends.tsx:306-312`、`Member.tsx:91-100` |
| 8 | **P1** | DESIGN.md token 体系缺失（12/15 未定义）+ 硬编码颜色遍布 + DESIGN.md 自 11-15 未更新、与用户口径冲突 | 新 main 仍存在 | §3.1、§3.2、§3.3；`styles-ios26-tokens.css:43-46` |
| 9 | **P1** | `my_role()` 9 处各拉、无共享 hook，字面比较 7 处；二级 PIN 前端零状态、单点依赖服务端 | 新 main 仍存在（新增一处口径分歧） | §4.2、§4.3；`MeSettings.tsx:277` |
| 10 | **P1** | `Friends.load()` 局部失败整批旧数据滞留 + 未读三套口径未根治 + `mm:ss` 8 处分歧被单测锁定 + 文件大小格式化新增重复恶化 | 新 main 仍存在 | §1.2、§1.3、§5.5 #3/#4 |

### 补充：本地基底的 P0 在新 main 已修（不在 Top 10 内，但应记录）

- `site_settings` `ss_sel using(true)` 任意成员可读全部配置键（§2.1）——新 main 已拆 `ss_sel_public` + `ss_sel_admin`。
- 10 张表无建表迁移、5 个 RPC 无定义（§2.2、§2.3）——新 main `drift_baseline` 已补齐。
- FIX-5-7 更新检查竞态（`void upsert` 不 await）——新 main 已修。
- 未读数免打扰也亮红点——新 main `fetchMessageUnreadCount` 已修。
- 私信深海军蓝主题——新 main Telegram 浅色版已修（§3.4）。
- 第 2~8 批（轮询降频、转发禁言、维护订阅、tc_sel 门控、首屏拆包、死入口、空 catch、样式收敛）代码侧均已确认上线（§5.2）。

### 建议处理顺序

1. **先做数据层补档**：Top 10 #1（P0 补档迁移）、#4（`deleted_at` + 009 转正）、#5（`intro_video_*` 列）、#6（`MeHub` 一行修）——均为幂等迁移/一行前端改动，无行为争议。
2. **再做 C-08 归属检查**（#2）：需独立设计归属凭证，不能只靠 `status` 判断。
3. **再做好友/会话共享 store**（#7 + §1.2/§1.3）：这是 P0/P1 里影响面最大的根因，C2/C3/A2/A3 多半随之消失。
4. **再做权限 hook**（#9：`useSiteRole` + PIN 可见状态）与 **DESIGN.md 修订**（#8：先裁决 token 终值与“DESIGN.md vs 用户口径以哪个为准”，再修订 DESIGN.md，否则后续审计会反复判同一批“违反”）。
5. **最后做重复收敛**（#10）：`mm:ss`、`formatFileSize`、剪贴板、图片压缩内联绕过等纯前端重构、无迁移；注意 `formatFileSize` 在新 main 是新增重复，需先止血再收敛。
6. **流程**：把本地仓库更新到新 main（或把 `/tmp/qznb-main-20261220` 快照移到持久目录），否则下一次审计仍以过期基底开局；另取 qznb-admin 快照复核 §5.8 的新后台缺口；登录态 BLOCKED 约 473 项需可登录测试账号才能闭环。

---

*报告完。本报告只读审计，未改仓库代码、未执行迁移、未动生产库。按用户 2026-12-20 10:32 定，维修清单同步到审计仓库（2407734521m-lgtm/qianzhi-pw-audit）时，本报告可作为底稿同步。*
