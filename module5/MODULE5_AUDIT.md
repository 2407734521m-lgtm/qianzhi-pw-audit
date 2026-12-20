# 模块 5：私聊界面原生化 — 审计报告（Phase 1）

- 审计时间：2026-12-20 08:41–09:10 Asia/Shanghai（UTC+8）
- 审计员：模块 5 协调子代理（只读核查本阶段；未执行任何写操作、未修改生产数据）
- 网站仓 `2407734521m-lgtm/qznb` main 尖端（API 核实）：`618f891a07d39e32c8cc2ba20bb84f4bb604792a`（PR #1165 合并）
- Compose 仓 `2407734521m-lgtm/qznb-compose` 分支 `feat/batch2-login` 尖端（API 核实）：`772c05a214b972d8f16354bd12256abbf7614933`（正式 2.0-batch17 / code 33）
- Supabase 正式项目 `class-youth-archive2`（ref `ldypnxxxgscibopgiaso`，ap-southeast-1）；旧项目 `class-youth-archive` 未碰
- 网站聊天源码来源：GitHub contents API `ref=main` 逐文件拉取（`/tmp/m5-audit/qznb-main/`），本地 `~/workspace/qznb` 副本停在 `f61c228`（PR #1162），**不以本地副本为准**；`Chat.tsx` 在 main 上为 4610 行（本地副本 3304 行，已过期）
- 数据库来源：Supabase MCP `execute_sql` 只读 SELECT（information_schema / pg_policies / pg_proc / storage.buckets / pg_publication_tables）

## 0. 结论总览

- 网站私聊是完整实现（`src/pages/Chat.tsx` 4610 行 + `src/pages/Friends.tsx` 会话列表 + chatscope UI kit + Telegram 样式），后端全部现成：**无需新建表、RPC 或 Storage 桶**即可覆盖任务书 11 项范围；全部走现有表/RPC/策略复用。
- 原生端现状：`Tab.Chat` 仍是 `PlaceholderTabs.kt` 里的 `ChatScreen()` 占位（“第 1 批只做骨架页，私聊列表与消息后面补”）；`core:supabase` 已装 `Realtime` + `Storage` + `Functions`，但全仓尚无任何 Realtime 订阅代码——模块 5 是第一个 Realtime 消费者。
- 架构决定：新建 `:feature:chat` 模块（与 `:feature:my` 等平级），`ChatRepository` 放 `:core:data`（与 `MyRepository` 等同层）；`MainNav` 的 `Tab.Chat` 路由改挂 `ChatHost`，`PlaceholderTabs.kt` 的 `ChatScreen()` 删除。
- 版本：沿用 code 33 / 2.0-batch17 续编；B1 → code 34 / 2.0-batch18，之后每批 +1；每次同步改 `app/main/build.gradle.kts` 与 `.github/workflows/android.yml` 里的 badging 硬校验行（`versionCode='34' versionName='2.0-batch18'`），并在 workflow 加 `:feature:chat:testDebugUnitTest` 一步。
- 不做正式 Release、不生成新签名密钥；模块 5 只交付 Debug APK；Compose PR #1 保持可合并但不合并（与模块 4 同口径）。

## (a) 功能对照表：网站 vs 原生现状

| # | 网站功能（已核实） | 网站实现位置 / 口径 | 原生现状 | 模块 5 批次 |
|---|---|---|---|---|
| 1 | 会话列表（1:1 + 群聊） | `Friends.tsx`：`my_conversations` + `my_group_conversations` RPC；置顶优先（pinned_at 倒序）再按最后消息时间倒序；过滤 全部/未读/私聊/群聊 | 占位 | B1 |
| 2 | 实时收发 + 消息状态同步 | `Chat.tsx`：channel `chat-<cid>`，postgres_changes 订阅 `messages` / `conversation_members` / `message_reactions`；断线 15 秒兜底轮询 + 可见性恢复增量拉取；乐观 outbox（临时键 → 真实 id，时钟 → 双勾 ≥1.2 秒可见，失败原地变红点按重试） | 无 | B1 + B6 |
| 3 | 文本 / 图片 / 语音 / 视频 / 文件 | 文本 2000 字符（grapheme 计）；图片下采样 1440/0.82 + `_480` 小图尽力上传，15MB；语音最长 60 秒；视频 50MB + JPEG 封面尽力上传；文件 50MB，禁 exe/apk/bat/cmd/sh/com/msi/scr；全部先传 `chat-media` 桶再插消息行 | 无 | B1（文本）/ B2（媒体） |
| 4 | 回复/引用 + 跳转原消息 | `reply_to_id` 列；引用气泡点按 `jumpToMessage`（未加载时逐页 `loadOlder` 最多 60 轮，找不到提示“可能已被撤回或太久远”） | 无 | B3 |
| 5 | 长按菜单 + 表情回应 | 长按消息出菜单：回复 / 转发 / 复制 / 编辑（仅自己）/ 撤回（仅自己，Thanos dust 粒子动画后调 RPC）/ 下载（媒体）；Tapback 6 个：❤️ 👍 👎 😂 ‼️ ❓（`src/lib/imessageTapbacks.ts`）；滑动回复手势 | 无 | B3（转发并入本项，见 §(b)） |
| 6 | 置顶 / 免打扰 / 隐藏 + 恢复 | 列表长按菜单：置顶 / 消息免打扰 / 隐藏会话；左滑隐藏（5 秒撤销窗口，过期后才调 `hide_conversation`）；隐藏列表 `my_hidden_conversations` + `unhide_conversation`；新消息进会话时触发器自动取消隐藏 | 无 | B4 |
| 7 | 会话内搜索 + 跳转结果 | `search_conversation_messages` RPC（p_limit 30，300ms 防抖，序号守卫）；结果点按复用 `jumpToMessage`；隐形墨水摘要只露 `•••` | 无 | B3 |
| 8 | 未读数 / 已读状态 | 未读数来自两个列表 RPC 的 `unread_count`；已读回执用 `conversation_members.last_receipt_message_id`（单聊看对方位，群聊数已读人数）；`mark_conversation_read(p_conversation_id, p_send_receipt)`，回执开关与库里偏好 AND；打开会话 400ms 后调一次 | 无 | B1（未读）/ B1+B6（回执） |
| 9 | 群聊资料 / 成员管理 / 群操作 | `get_group_conversation_details`（members jsonb + my_role）；建群 `create_group_conversation`（名 + ≥1 好友）；改名 / 加人 / 移人 / 退群 / 转让群主 | 无 | B5 |
| 10 | 发送失败 / 重试 / 网络错误恢复 | 文本 outbox 失败原地重试；媒体上传失败删已传对象后报错；Realtime 断线增量兜底；`loadIncremental` 水位游标 + 单飞 + 排队 | 无 | B6 |
| 11 | 图片预览 / 语音播放 / 文件下载 | 图片点按全屏预览（小图 `_480` → 原图）；语音波形播放（`ChatAudioWaveform`）；视频播放器（`ChatVideoPlayer`）；文件卡片 + 下载按钮（带进度） | 无 | B2 |
| — | 消失的私信 | 模式 off/timed/after_read + 秒数；`expires_at` 由触发器写；过期消息客户端过滤 + 淡出动画；`cleanup_expired_messages` RPC | 无 | **不在 11 项内**：只做读侧过期过滤（数据正确性），设置 UI 需用户定夺（见 §(d) 末） |
| — | 语音/视频通话（1:1 + 群） | `useCall` / `useGroupCall`，Chat 页内有入口 | 无 | **不在范围**：第 2 批计划已定“不做真通话”（`compose-batch2-plan-20261219.md`），需用户另行立项 |
| — | 壁纸 / 气泡与全屏特效 / 贴纸 / GIF 选择器 | `set_chat_background`、`[[im-bubble-effect:…]]`、贴纸面板 | 无 | **不在 11 项内**：特效标记须原样透传（转发/编辑时保留，见 §(c)），UI 不做，需用户定夺 |
| — | 转发 | `forward_chat_message` RPC + 客户端把媒体对象复制到目标会话目录 | 无 | 并入 B3（长按菜单项），见 §(b) |

## (b) 后端复用清单：原样复用 vs 需新增

### 原样复用的表（RLS 均已开启，生产库实测）

| 表 | 列（生产库实测） | 关键策略（生产库实测） | 原生用法 |
|---|---|---|---|
| `conversations` | id, created_at, conversation_type('direct'), group_name, group_avatar_path, created_by, updated_at, disappearing_mode('off'), disappearing_seconds, disappearing_started_at | `c_sel` SELECT：仅 `chat_private.is_conversation_member(id)` | 只读（详情页读 disappearing_mode/seconds） |
| `conversation_members` | conversation_id, profile_id, last_read_message_id, last_receipt_message_id, chat_background('default'), member_role('member'), joined_at, pinned_at, muted(false) | `cm_sel` SELECT：仅成员；**无 INSERT/UPDATE/DELETE 策略** → 直接写会被拦，必须走 RPC | 读回执/置顶/免打扰/背景；写走 RPC |
| `messages` | id, conversation_id, sender_id, body, created_at, reply_to_id, edited_at, deleted_at, expires_at, forwarded_from_message_id, forwarded_from_sender_id, forwarded_from_name | `m_sel` SELECT：仅成员；`m_ins` INSERT：sender=uid + 成员 + `site_feature_enabled('chat')` + 回复父消息须同会话；**无 UPDATE/DELETE 策略** → 编辑/撤回走 RPC；另有 RESTRICTIVE `md_messages_insert_guard`（`member_moderation_allows('chat')`） | 直接 INSERT 发消息；SELECT 分页读；编辑/撤回走 RPC |
| `message_reactions` | message_id, profile_id, reaction, created_at | insert：本人 + 成员 + 消息未删除 + `site_feature_enabled('chat')` + RESTRICTIVE 纪律守卫；delete：本人；select：成员 | 直接 INSERT/DELETE |
| `conversation_hides` | profile_id, conversation_id, hidden_at | 本人行 CRUD（profile_id = auth.uid()） | 只读隐藏列表经 RPC；隐藏/恢复走 RPC（与网站一致） |

### 原样复用的 RPC（生产库实测，全部 SECURITY DEFINER；凡查到定义的均 `SET search_path TO ''`）

| RPC | 签名（生产库实测） | 用途 |
|---|---|---|
| `my_conversations()` | RETURNS TABLE(conversation_id, conversation_created_at, other_profile_id, username, display_name, avatar_path, last_message_id, last_message_body, last_message_at, last_message_sender_id, last_message_deleted boolean, unread_count, other_last_read_message_id, pinned_at, muted, …) | 1:1 列表 |
| `my_group_conversations()` | RETURNS TABLE(conversation_id, conversation_created_at, group_name, group_avatar_path, member_count, last_message_id, last_message_body, last_message_at, last_message_sender_id, last_message_deleted boolean, unread_count, pinned_at, muted) | 群聊列表 |
| `my_hidden_conversations()` | （生产库存在；客户端类型见 Friends.tsx `HiddenConversation`） | 隐藏列表 |
| `get_or_create_conversation(other uuid)` | SECURITY DEFINER | 从好友开 1:1 会话 |
| `create_group_conversation(p_group_name text, p_member_ids uuid[])` | SECURITY DEFINER | 建群 |
| `get_group_conversation_details(p_conversation_id bigint)` | RETURNS TABLE(conversation_id, group_name, group_avatar_path, created_by, member_count, my_role text, members jsonb) | 群资料 + 成员 |
| `add_group_members` / `remove_group_member` / `leave_group_conversation` / `rename_group_conversation` / `transfer_group_ownership` | SECURITY DEFINER | 群操作 |
| `set_conversation_pin(p_conversation_id, p_pinned)` / `set_conversation_mute(…, p_muted)` | SECURITY DEFINER | 置顶/免打扰 |
| `hide_conversation` / `unhide_conversation` | SECURITY DEFINER | 隐藏/恢复 |
| `mark_conversation_read(p_conversation_id, p_send_receipt DEFAULT true)` | RETURNS bigint；校验 auth.uid() + `is_member()` + 成员身份；回执与库里开关 AND | 已读 + 回执 |
| `search_conversation_messages(p_conversation_id, p_query, p_limit DEFAULT 30)` | RETURNS TABLE(message_id, body, sender_id, created_at)；STABLE | 会话内搜索 |
| `edit_chat_message(p_message_id, p_body)` / `delete_chat_message(p_message_id)` | SECURITY DEFINER | 编辑/撤回 |
| `forward_chat_message(p_source_message_id, p_target_conversation_id, p_forwarded_media_body)` | RETURNS bigint；SECURITY DEFINER；校验双方成员身份 + 未删除/未过期 + `site_feature_enabled('chat')` + `member_moderation_allows('chat')` 纪律守卫（即审计第 3 批 PR #1162 的“转发禁言门控”——**不是会话免打扰**，生产库函数体实测不含任何 `mute` 字样） | 转发 |
| `cleanup_expired_messages(p_conversation_id)` | SECURITY DEFINER | 清过期消息 |
| `set_chat_background` / `set_disappearing_mode` | SECURITY DEFINER | 壁纸/消失设置（仅读侧复用；设置 UI 不在范围） |
| `my_friends()` / `member_directory()` | 已有；`member_directory` 原生端已在复用 | 好友选择器（建群/开会话） |

**需新增的 RPC / 表 / 迁移：无。** 全部 11 项 + 转发均可由上述现成后端覆盖；如开发中发现缺口，先记入批记录、按 G-1/G-5/G-2 模式处理（连接器执行 + `supabase/migrations/` 留档 + qznb PR），绝不为图方便关 RLS。

### 原样复用的 Storage

- 桶 `chat-media`：私有（public=false），上限 50MB（生产库实测；旧迁移 `006_chat_media.sql` 写 15MB 已漂移，以生产库为准）；允许 MIME：图片 jpeg/png/webp/gif/heic/avif、音频 webm/mp4/ogg/aac/mpeg/x-m4a、视频 mp4/webm/quicktime/3gpp、文档 pdf/doc/docx/xls/xlsx/ppt/pptx/odt/ods、txt/csv、zip/rar/7z、octet-stream。
- 对象路径：`<conversation_id>/<sender_id>/<filename>`；insert/select/delete 策略均以该路径 + 成员身份校验（`006_chat_media.sql` 定义，生产库桶配置一致）。
- 小图：图片 `_480` 后缀派生（与头像 `_128` 同机制，见 `thumbPathFor`）；列表/气泡用小图，预览用原图；小图上传失败不阻塞发送。
- 桶 `avatars`：复用现有头像签名 URL 机制（模块 4 已有）。

### Realtime（生产库实测）

- 出版物 `supabase_realtime` 包含 `messages`、`conversation_members`、`message_reactions`；**不包含 `conversations`**（与网站订阅面一致）。
- 网站订阅：`supabase.channel('chat-' + cid)` 上三路 postgres_changes（messages 与 conversation_members 带 `conversation_id=eq.<cid>` 过滤；message_reactions 全局订阅、按已加载 id 本地过滤）；另 `chat-typing:<cid>` broadcast 频道做输入状态。

## (c) 数据兼容性说明

- **消息体是带标记的纯文本**（`messages.body` text，无独立 media 列）：
  - `[[im-image:<path>]]` 图片；`[[im-audio:<path>]]` 语音；`[[im-video:<path>|<posterPath>]]` 视频；`[[im-file:<path>|<name≤80>|<size>]]` 文件（`|` 与 `]` 在文件名里会被替换为 `_`）。
  - 前缀 `[[im-bubble-effect:<kind>]]`（slam|loud|gentle|invisible-ink|screen-echo|spotlight|balloons|confetti|love|lasers|fireworks|celebration）；转发时保留非 screen 类、去掉 screen 类；编辑时保留原特效前缀；搜索摘要里 invisible-ink 只露 `•••`。
  - 富文本：`**加粗** __斜体__ \`等宽\` ~~删除线~~ ++下划线++ [链接](url) @[提及](id)`，`||…||` 隐形墨水。原生 B1 先做纯文本 + 链接可点；富文本渲染排 B7（只做已核实的标记，不自创）。
  - 空内容守卫：剥掉标记后为空且无媒体的消息显示占位文案，不留空白气泡。
- **消息列**：`MESSAGE_COLUMNS` = id, conversation_id, sender_id, body, created_at, reply_to_id, edited_at, deleted_at, expires_at, forwarded_from_message_id, forwarded_from_sender_id, forwarded_from_name（12 列全量；审计第 2 批要求显式列名、不用 `select('*')`）。
- **分页游标**：`(created_at, id)` 复合游标；首屏最近 50 条倒序取后正序展示；向上翻页 `created_at < cursor 或 (= 且 id <)`；增量 `created_at > watermark 或 (= 且 id >)`，每轮 200 条、最多 5 轮；合并按 id 去重后按 `(created_at, id)` 排序。
- **已读模型**：未读数 = 列表 RPC 的 `unread_count`（按 `last_read_message_id` 算）；回执位 = `last_receipt_message_id`（与 `last_read_message_id` 是两个字段，别混用）；单聊看对方回执位，群聊数 `last_receipt_message_id ≥ 最新我方消息 id` 的成员数。
- **群模型**：`conversations.conversation_type='group'` + `group_name`/`group_avatar_path`/`created_by`；成员在 `conversation_members`，角色 `member_role`（`my_role` 由详情 RPC 返回）；群头像目前网站无上传入口（只读 `group_avatar_path`，为空时显示默认群头像——不自创上传入口）。
- **转发快照**：`forwarded_from_message_id/sender_id/name` 三列；界面显示“↗ 转发自 <name>”；媒体转发须先把对象复制到目标会话目录（`<targetCid>/<me>/<新文件名>`），再调 RPC 传 `p_forwarded_media_body`；路径须过三段式校验（`<cid>/<uid>/<文件名>`，禁 `.`/`..`/`\`）。
- **撤回**：`delete_chat_message` 后行不物理删除（`deleted_at` 置位）；列表预览显示“消息已撤回”；已撤回消息不可再转发（RPC 校验 `deleted_at`）。
- **游客**：网站游客没有 Dock、进不了私聊；原生访客态点“私聊”显示登录引导（复用 Discover 的 `onGoToLogin` 模式），绝不调任何聊天 RPC（anon 下 `my_conversations` 等无权限）。
- **受限成员**：`my_account_status` 返回聊天受限状态（网站 `chatBlocked`）；原生复用模块 4 已有的 `parseAccountStatus` 解析，置灰输入区 + 发送入口拦截；服务端另有 `member_moderation_allows('chat')` RESTRICTIVE 策略兜底。
- **草稿**：网站按会话存 localStorage（300ms 防抖，进会话恢复，发送成功清除）。原生用 DataStore 按 `chat-draft-<cid>` 同款键保存（B1 做文本草稿；媒体草稿不做）。

## (d) 技术风险

1. **Realtime 生命周期（最大风险）**：supabase-kt 的 Realtime 频道须随会话切换重建、随应用前后台挂起/恢复；频道 `SUBSCRIBED` 失败或 `CHANNEL_ERROR`/`TIMED_OUT` 时必须走 15 秒兜底增量拉取（网站同款），否则断网期间消息静默丢失。实现：`ChatRepository` 持频道句柄，`ConversationViewModel.onCleared` + 会话切换时 `removeChannel`；订阅状态暴露为 StateFlow；重连成功只拉水位之后增量，不整表重拉。
2. **乐观消息与回声去重**：文本先本地上屏（tempKey），服务器回包后按真实 id 合并；Realtime INSERT 回声与 `loadIncremental` 可能重复到达——合并一律按 id 去重；失败条目保留原文可点按重试，不自动重发（避免断网恢复后连发多条）。
3. **消息排序**：`created_at` 相同毫秒时以 id 决胜；分页游标必须同时带 `created_at` 与 `id`，否则同毫秒消息会丢页或重复。
4. **媒体上传弱网**：supabase-kt Storage 上传无断点续传；大文件（视频/文件 50MB）弱网失败须整文件重试 + 删已传对象；上传进度用 `HttpAvatarUploadGateway` 同款直调 Storage REST（带进度回调），不走无进度回调的 supabase-kt upload。图片先本地下采样（1440/0.82）再传，与网站一致，省流量。
5. **语音录制/播放生命周期**：Android `MediaRecorder` 只支持 AAC/AMR 系容器——录 `audio/mp4`（.m4a，桶允许）与网站 webm 互通（播放端只认 `[[im-audio:]]` 标记，不认容器）；录音最长 60 秒（网站同值），超时自动停；`MediaPlayer` 须在离开会话/切歌时 release，同一时间只播一条（网站 `qz-chat-media-play` 全局互斥事件同款语义）。
6. **视频播放**：版本目录无 media3/exoplayer——用框架 `MediaPlayer` + `SurfaceView`（AndroidView 承载），封面用 Coil 载 poster 签名 URL；不支持的编码直接报错、不静默转码。
7. **分页锚点**：向上加载旧消息时 `LazyColumn` 须保锚点（key=id + 加载期间不跳滚动）；首屏须先滚到底再允许触发加载（网站 `firstRef` 守卫同款），否则挂载即白拉一页。
8. **文件下载**：Android 10+ 分区存储——下载用 `DownloadManager` 进系统 Downloads（无需存储权限），文件名取 `[[im-file:]]` 里的原名；下载失败可重试；不把聊天媒体写进应用私有目录冒充“已下载”。
9. **权限**：新增 `RECORD_AUDIO`（语音）、`READ_MEDIA_IMAGES/VIDEO/AUDIO`（Android 13+ 选图/选视频/选文件）运行时权限；拍照走系统相机 Intent + FileProvider（不另要 CAMERA 权限）；权限拒绝时给明确提示、不静默失败。
10. **RLS/数据泄漏**：所有读都以成员身份过滤（`is_conversation_member`）；原生绝不拼 `or` 跨会话查询；`conversations` 表不在 Realtime 出版物里——列表刷新靠进页 RPC + Realtime 消息事件触发的增量，不订阅 conversations 表。回归测试须含“非成员读消息被拒”断言（用 PostgREST 401/空结果验证思路见批记录）。
11. **性能**：会话列表不做全量消息拉取（只调两个列表 RPC）；消息页 50 条起步；reactions 按已加载 id 批量取，不逐条查；图片列表用 `_480` 小图；长会话不做无限预加载。
12. **Dust 撤回动画**：网站撤回是 `disintegrateElement` 粒子动画（Vanilla Disintegrate dust 预设，MIT，PR #1135 照抄上游）。原生 B3 先做确认弹窗 + 直接撤回（功能先行）；粒子动画排 B7，且须照抄上游实现、不自写仿版（用户 2026-12-19 直接照搬口径）。

## 未核实项（诚实标注）

- `my_conversations` 返回列尾部（`muted` 之后是否还有列）：生产库函数体未完整取回；Friends.tsx 的 `ConversationPreview` 类型已覆盖全部原生需要的列（muted 在内），以客户端类型为准，不影响开发。
- `my_hidden_conversations` / `hide_conversation` / `unhide_conversation` 的完整函数体未逐行读；行为以 Friends.tsx 调用点 + 触发器 `unhide_conversation_on_message` 存在性为准。
- 网站群聊 `my_role` 的取值集合（owner/admin/member）未在代码里看到枚举；以 `get_group_conversation_details` 返回的 `my_role` 原值透传、界面只按 owner 区分“可转让/可移人”，其余以实测为准。
- `member_directory` 与 `my_friends` 的返回字段差异：建群选人用 `member_directory`（原生已复用），以模块 4 的解析为准。

## 批次调整（相对任务书建议分批）

- B1 会话列表 + 1:1 消息核心（发送/接收、已读、未读、乐观 outbox、Realtime 订阅、草稿）——含新模块骨架、导航接入、版本 34 / 2.0-batch18。
- B2 媒体消息（图片/语音/视频/文件：上传、预览、播放、下载、Storage 策略复用）——含权限与 MediaRecorder/MediaPlayer。
- B3 回复/引用、回应、长按菜单、会话内搜索、转发——含 jumpToMessage。
- B4 会话管理（置顶/免打扰/隐藏+恢复、左滑隐藏 5 秒撤销、隐藏列表）。
- B5 群聊（资料、成员管理、建群/改名/加人/移人/退群/转让）。
- B6 失败/重试/离线恢复 + Realtime 生命周期加固 + 回归（模块 1–4 单测全过）。
- B7 界面统一（对照网站聊天 UI：Telegram 浅色、蓝气泡 `#3390ec`、时间贴气泡右下角、已读双勾；Dust 撤回动画照抄上游）。

## 需用户定夺（不阻塞开工，记入最终报告）

1. 消失的私信设置 UI（模式/时长选择）做不做？（读侧过期过滤会做。）
2. 壁纸 / 气泡与全屏特效 / 贴纸面板做不做？（特效标记透传会做。）
3. 语音/视频通话是否另行立项？（模块 5 不含通话。）
4. 群头像上传入口：网站没有，原生是否也不做？（默认不做。）
5. 底部导航“私聊”是否显示未读角标？（B1 拟做：列表总未读数角标，与网站 Friends 页未读筛选口径一致。）
