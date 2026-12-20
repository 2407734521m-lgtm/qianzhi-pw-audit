# 模块 5 批 1 变更记录 — 会话列表 + 1:1 私聊核心

- 批号：B1
- 版本：`2.0-batch18` / code `34`
- 基底：Compose 分支 `feat/batch2-login`，tip `772c05a214b972d8f16354bd12256abbf7614933`（正式版 2.0-batch17 / code 33）
- 审计依据：`MODULE5_AUDIT.md`（2026-12-20）
- 状态：代码与测试已写完；云端构建验证待跑（见测试报告）。

## 改动文件

### 新增

| 文件 | 内容 |
|---|---|
| `MODULE5_AUDIT.md` | 审计结论：网站 vs 原生对照表、RPC/表/策略复用清单、数据兼容性、风险 |
| `core/data/.../ChatModels.kt` | 消息/会话/反应/成员行类型、群成员与群详情、ChatPeer、ChatRestriction、游标、合并/排序/过期过滤、气泡特效解析、媒体体解析、富文本剥离、预览文本、文件大小格式化 |
| `core/data/.../ChatRepository.kt` | `ChatRepository` 接口 + `ChatRepositoryImpl`（my_conversations / my_group_conversations / 消息分页与增量 / 反应 / 成员 / markRead / sendText / restriction / 群详情 / peer / signedUrl / cleanupExpired） |
| `core/data/.../ChatRealtime.kt` | `ChatChannel`（`chat-<cid>` 频道，messages insert/update/delete + conversation_members update → `ChatRealtimeEvent`，状态 Connected/Disconnected/Error） |
| `core/data/.../ChatModelsTest.kt` | 模型纯函数单测（媒体解析、预览、排序、合并去重、过期、截断、文件大小） |
| `core/data/.../ChatRepositoryTest.kt` | MockEngine 仓储单测（列表合并/部分失败、分页游标参数、发送、已读） |
| `feature/chat/build.gradle.kts` | 新模块 `:feature:chat`（Compose + lifecycle + datastore + serialization + coil） |
| `feature/chat/.../ChatDraftStore.kt` | 草稿 DataStore（key `qz-chat-draft-<cid>`，与网站 localStorage 同键名） |
| `feature/chat/.../ChatListViewModel.kt` | 会话列表状态机（加载/失败/过滤 全部/未读/私聊/群聊、头像签名、总未读回调） |
| `feature/chat/.../ConversationViewModel.kt` | 会话状态机（首屏 50 条、加载更早、增量拉取、乐观发送箱、重试、Realtime 事件合并、回执、草稿、限制横幅、15s 兜底轮询、断线重连增量） |
| `feature/chat/.../ChatUi.kt` | `ChatBlue #3390EC`、日期/时间格式化、`ChatAvatar` |
| `feature/chat/.../ChatListScreen.kt` | 私聊列表页（筛选 chips、置顶/免打扰标记、预览、未读角标 99+） |
| `feature/chat/.../ConversationScreen.kt` | 会话页（日期分隔、气泡、已撤回/转发/引用/编辑标记、已读双勾、群已读人数、发送箱状态、回复栏、输入框、限制横幅） |
| `feature/chat/.../ChatHost.kt` | 嵌套导航 list / conversation/{cid}、游客提示、ChatFactory（本地，避免 :feature:chat 依赖 :app 造成模块循环） |
| `feature/chat/.../ChatListViewModelTest.kt` | 列表 VM 单测（加载/过滤/失败/游客不调仓储） |
| `feature/chat/.../ConversationViewModelTest.kt` | 会话 VM 单测（首屏/发送成功/发送失败重试/Realtime 合并与忽略/过期过滤/加载更早） |
| `MODULE5_BATCH1_CHANGELOG.md` | 本文件 |
| `MODULE5_BATCH1_TEST_REPORT.md` | 测试报告（构建后更新） |

### 修改

| 文件 | 改动 |
|---|---|
| `settings.gradle.kts` | `include(":feature:chat")` |
| `app/main/build.gradle.kts` | versionCode 34 / versionName `2.0-batch18`；`implementation(project(":feature:chat"))` |
| `app/main/.../QianzhiApp.kt` | `AppContainer` 实现 `ChatContainer`（chatRepository / chatDraftStore / chatUnreadTotal / myId / 两个 VM 工厂） |
| `app/main/.../MainNav.kt` | `Tab.Chat` 改走 `ChatHost`；私聊 tab 图标带总未读角标（99+ 封顶） |
| `feature/home/.../PlaceholderTabs.kt` | 删除 `ChatScreen()` 占位（只剩共享 `PlaceholderTab` 辅助） |
| `.github/workflows/android.yml` | debug 作业加 `:feature:chat:testDebugUnitTest`；debug badging 改 34 / 2.0-batch18；测试报告产物加 chat 结果 |

## 已完成功能

- 会话列表：1:1 + 群聊合并（`my_conversations` + `my_group_conversations`），置顶优先再按最后消息时间排序；筛选 全部/未读/私聊/群聊；未读角标；置顶/免打扰标记；预览文本（撤回/图片/语音/视频/文件/“你发送了…”）；头像 `_128` 小图签名 URL。
- 1:1 与群聊会话页：首屏最新 50 条（oldest-first 展示）、向上翻加载更早（游标 `(created_at, id)`）、Realtime 新消息/编辑/撤回/回执合并、断线 15 秒兜底轮询、重连只拉增量（水位线）。
- 文本发送：2000 码点上限、乐观发送箱（发送中 ≥1.2s 可见 → 已发送/失败）、失败原地变红点按重试、引用回复（`reply_to_id`）、草稿持久化（每会话）。
- 已读/未读：进会话且在底部 400ms 后调 `mark_conversation_read`；1:1 显示对方回执双勾（蓝=已读）；群聊显示已读人数；列表总未读上导航角标。
- 限制：`my_account_status` 的 `chat_mute` / `interaction_suspend` 显示横幅并禁用输入框。
- 游客：点私聊 tab 只显示登录提示，不调任何聊天 RPC。
- 数据正确性：过期消息（`expires_at`）加载时过滤并尽力调 `cleanup_expired_messages`；撤回行保留“消息已撤回”；转发/引用/编辑标记透传显示；隐形墨水显示 `•••`。

## 未做（后续批次）

- B2：媒体消息（图片/语音/视频/文件上传、预览、播放、下载）——B1 媒体只显示摘要文本。
- B3：回复跳转原文、表情回应渲染与切换、长按菜单、会话内搜索、转发、编辑/撤回操作。
- B4：置顶/免打扰/隐藏/恢复操作（B1 只显示标记）。
- B5：群信息、成员管理、建群/改名/加人/移人/退群/转让。
- B6：真实已读回执偏好接入（B1 固定 `sendReceipt=true`，服务端与已存偏好 AND）、弱网/重试硬化、回归。
- B7：对照网站聊天 UI 的统一（富文本渲染、撤回 dust 动画等）。

## 数据库 / RPC / Storage / RLS

- 无新增、无修改。全部复用生产已有：`my_conversations`、`my_group_conversations`、`messages`（直插）、`message_reactions`（只读本批）、`conversation_members`（只读）、`mark_conversation_read`、`cleanup_expired_messages`、`my_account_status`、`member_directory`、`chat-media` / `avatars` 签名 URL。无迁移文件。

## 影响 Modules 1–4

- 无。只删了 `Tab.Chat` 占位（该 tab 本来就是占位），其余模块未动。`QianzhiApp`/`MainNav` 的改动只接线聊天容器与导航角标。

## 已知风险 / 待验证

1. supabase-kt 3.9.0 Realtime 与 PostgREST DSL 的具体签名（`postgresChangeFlow`、`subscribe`、`removeChannel`、`or/and` 过滤、`decodeAs<Long>()`、insert-select 回填）本地无 Gradle 缓存无法核对，**以云端构建为准**；失败时按日志逐项修正。
2. 群头像签名目前按 `avatars` 桶处理；若生产群头像实际走别的桶/路径，UI 回落首字母，B5 再核实。
3. `formatChatFileSize` 用 `String.format`，依赖默认语言环境的十进制分隔符（中文环境为 `.`），与网站 `toFixed(1)` 行为一致；如遇语言环境异常再改显式 Locale。
4. 发送箱与服务端回显的去重依赖 body + replyToId + 10 秒窗口；极端情况下（同一用户 10 秒内发两条完全相同文本）回显可能错误匹配一条发送箱条目，另一条仍由增量拉取补齐，不丢消息。

## 下一批任务（B2）

- 媒体消息：图片（下缩 1440 / 0.82、`_480` 小图）、语音（MediaRecorder AAC .m4a ≤60s、播放）、视频（≤50MB、海报）、文件（≤50MB、禁可执行后缀、DownloadManager 下载）上传到 `chat-media`，先传后插消息，失败清理已传对象；权限 RECORD_AUDIO + 媒体读取；消息体标记与网站一致（`[[im-image:…]]` 等）。
