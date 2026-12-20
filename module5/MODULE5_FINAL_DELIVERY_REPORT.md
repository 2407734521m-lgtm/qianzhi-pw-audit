# 模块 5：原生私聊界面 — 最终完整交付报告

- 仓库：`2407734521m-lgtm/qznb-compose`
- 分支：`feat/batch2-login`（**未合并 main，未开 PR**；是否合并由主代理按用户决定处理）
- 版本：versionCode 40，versionName `2.0-batch24`
- 报告日期：2026-12-20
- 基底：审计（`MODULE5_AUDIT.md`，网站 live main 实查 + 生产库只读核查）→ Batch 1～7
- **测试状态（用户令，2026-12-20 13:22 立即生效）：跳过第三阶段集成测试与各批次的单测/集成测试验证环节；不再跑测试套件、不再为新功能补写测试。云端构建只用于确认编译通过并产出 APK，构建失败只修编译错误。本模块 B5–B7 的功能未经自动化测试验证，B1–B4 的测试结果见各批 TEST_REPORT（写于用户令之前）。全部功能需用户真机验收，问题后续再修。**

## 1. 各批完成情况

| 批次 | 内容 | 代码提交 | 云端 run | 结论 |
|---|---|---|---|---|
| 审计 | 网站私聊实查 + 生产库只读核查 + 功能对照表 | `db5b55a4`（随 B1） | — | 完成 |
| Batch 1 | 会话列表 + 1:1 消息核心（收发、已读、未读、草稿、Realtime） | `db5b55a4`、`bc3df0bd`、`0dd446c8` | 50578194212（与 B2 一并） | 完成，云端 success |
| Batch 2 | 媒体消息（图片/语音/视频/文件：上传、预览、播放、下载） | `698b9017`、`b7da74ee`、`9ba152a5`、`a5294146`、`0241ff68`、`ace3bca1`、`83965a15` | 50578194212 success | 完成 |
| Batch 3 | 回复/引用、回应、长按菜单、会话内搜索、转发、编辑、撤回 | `08b63285`、`cf525b5b`、`fedc59c1`、`2f11b1f2`、`1a267007`（测试报告） | 50583182472 success | 完成 |
| Batch 4 | 会话管理（置顶/免打扰/隐藏 5 秒撤销/隐藏列表恢复） | `00848f5e`、`31c6f123`（测试报告） | 50584272266 success（一次通过） | 完成 |
| Batch 5 | 群组（群信息/成员管理/建群/改名/邀人/移除/转让/退群） | `1eff03ed`、`0b8699f7`（测试报告） | 50585595308 success（一次通过） | 完成（测试已跳过，见 B5 测试报告） |
| Batch 6 | 失败/重试/离线恢复 + Realtime 生命周期硬化 | `2052135a` | 50586602843 failure（编译错误，修复随 B7） | 完成（测试已跳过；编译验证见 B7 构建） |
| Batch 7 | UI 统一（富文本/隐形墨水/特效入场/撤回 scatter 飞散） | `26d41b12`、`71d8d920`、`087f2317` | 50587384012 failure → 50587970948 failure → **50588666174 success** | 完成（测试已跳过） |
| 第三阶段 | 集成测试 | — | — | **用户令跳过，未执行**（见 `MODULE5_PHASE3_INTEGRATION_TEST.md`） |

- 各批提交哈希以各批 CHANGELOG 为准；B6 的编译修复在 B7 提交里完成（B6 无单独修复提交）。
- B1–B4 的单测结果（用户令之前已核对）：B3 422 项 0 失败；B4 433 项 0 失败。B5–B7 未下载核对测试报告。

## 2. 最终功能清单及对应入口

入口均为 Dock 第三栏「私聊」（`ChatHost`，`feature/chat/...`），游客点按只见登录提示、不调聊天 RPC。

| # | 功能 | 入口（原生路由） | 网站对照 | 批次 |
|---|---|---|---|---|
| 1 | 会话列表：1:1 + 群聊、置顶优先、未读角标、筛选（全部/未读/私聊/群聊） | `list` | Friends 页会话列表 | 1 |
| 2 | 1:1 文本收发：乐观 outbox、失败原位重试、1.2 秒发送态、草稿保存 | `conversation/{cid}` | `/chat/{cid}` | 1 |
| 3 | 已读回执：1:1 双勾、群已读数、400ms 防抖、底部才标记 | 会话内 | Chat.tsx receipts | 1 + 6（偏好接线） |
| 4 | Realtime 收发：消息增/改/删、成员回执、回应变更；断开 15 秒兜底轮询、重连增量、切回前台恢复 | 会话内 | `chat-{cid}` 频道 | 1 + 6 |
| 5 | 图片消息：15MB 上限、1440 下采样、_480 小图、点开原图 | 会话内 | chatMedia | 2 |
| 6 | 语音消息：录音 60 秒上限、AAC .m4a、播放/暂停/进度 | 会话内 | 语音录制 | 2 |
| 7 | 视频消息：50MB 上限、封面 poster、点开系统播放器 | 会话内 | 视频消息 | 2 |
| 8 | 文件消息：50MB 上限、禁扩后缀、DownloadManager 下载 | 会话内 | 文件消息 | 2 |
| 9 | 回复/引用 + 跳转原文（未加载时分页 60 轮） | 会话内 | reply_to_id / jumpToMessage | 1 + 3 |
| 10 | 长按菜单：回应/回复/复制/转发/下载/编辑/撤回 | 会话内 | 长按菜单 | 3 |
| 11 | emoji 回应：6 个 tapback、单人单回应、乐观+失败回滚 | 会话内 | imessageTapbacks | 3 |
| 12 | 会话内搜索 + 点结果跳转（300ms 防抖） | 会话内搜索面板 | search_conversation_messages | 3 |
| 13 | 编辑消息（保留气泡特效前缀，2000 字上限） | 长按菜单 | edit_chat_message | 3 |
| 14 | 撤回消息（确认瞬间消失、RPC 同发、失败插回、scatter 飞散 1100ms） | 长按菜单 | delete_chat_message + scatter | 3 + 7 |
| 15 | 转发（媒体先复制到目标会话文件夹再调 RPC） | 长按菜单/转发选择器 | forward_chat_message | 3 |
| 16 | 置顶/免打扰（乐观+失败回滚） | 列表长按菜单 | set_conversation_pin/mute | 4 |
| 17 | 隐藏会话：左右滑/长按、5 秒撤销窗、隐藏列表恢复 | `list` / `hidden` | hide/unhide_conversation | 4 |
| 18 | 建群：群名 40 字、好友多选上限 49、成功进新群会话 | `create-group` | Friends 创建群聊 | 5 |
| 19 | 群信息：改名、邀人、移除、转让、退群（群主须先转让）、解散横幅 | `group/{cid}` | Chat.tsx 群详情 | 5 |
| 20 | 已读回执偏好真实接线（发送/显示两档走 PreferencesSyncManager） | 会话内 | userPreferences.chat | 6 |
| 21 | 解散群发送拦截（失败文案含 dissolved 即标解散、横幅+输入框禁用） | 会话内 | dissolved 规则 | 6 |
| 22 | 防重复点按（置顶/免打扰/恢复/转发/回应在途拦截） | 列表/会话内 | — | 6 |
| 23 | 富文本：粗体/斜体/代码/删除线/下划线/链接/提及/剧透点按 | 会话内气泡 | 富文本标记 | 7 |
| 24 | 隐形墨水点按展开（预览仍只显示 •••） | 会话内气泡 | invisible-ink | 7 |
| 25 | 气泡特效入场（slam/loud/gentle，10 秒内新消息） | 会话内气泡 | 气泡特效 | 7 |
| 26 | 过期消息过滤（读侧；消失消息设置 UI 未做，需用户定夺） | 会话内 | disappearing | 1（读侧） |
| 27 | 聊天限制横幅（chat_mute / interaction_suspend 时禁用输入框） | 会话内 | my_account_status | 1 |

**网站有、原生无的功能（未做假按钮，需用户定夺）**：语音/视频通话（1:1 与群组）、
聊天壁纸设置 UI、气泡与全屏特效设置 UI、贴纸面板、消失消息设置 UI（模式/时长）、
群头像上传入口、公开群发现/加入、Typing 指示、全屏特效原生播放、@提及点按跳转。
随用户定夺后再立项。

## 3. 主要代码文件和架构变化

### 3.1 模块结构（新增 `:feature:chat`）

| 模块 | 职责 | 关键新增（模块 5） |
|---|---|---|
| `:core:data` | 数据模型与 Repository | `ChatModels.kt`、`ChatRepository.kt`、`ChatRealtime.kt`、`ChatMedia.kt`（+ `ThumbPath.kt` 复用、`UserPreferencesModels.kt` 复用） |
| `:core:supabase` | Supabase 客户端 | 未新增（复用 Postgrest/Realtime/Storage/Functions/Auth；模块 5 是首个 Realtime 消费者） |
| `:feature:chat` | **私聊全部页面（新增模块）** | 全部页面/VM 文件（见 §3.2） |
| `:feature:home` | 首页 + 占位页 | `PlaceholderTabs.kt` 的 `ChatScreen()` 占位已删，Chat Tab 改走 `ChatHost` |
| `:app:main` | Application、DI 容器、导航 | `QianzhiApp.kt`：`ChatContainer`（chat 仓储/draft store/未读/各 VM 工厂）；`MainNav.kt`：Chat Tab 接 `ChatHost` + 未读角标 |

### 3.2 私聊主要文件（`feature/chat/src/main/java/pw/qianzhi/feature/chat/`）

- `ChatHost.kt`（嵌套 NavHost：`list` / `hidden` / `create-group` / `group/{cid}` / `conversation/{cid}`；`ChatFactory`/`ChatContainer`）
- `ChatListScreen.kt`（列表、筛选、长按菜单、滑删、撤销条、隐藏列表页）
- `ChatListViewModel.kt`（列表加载/筛选/置顶/免打扰/隐藏/恢复、防重点按）
- `ConversationScreen.kt`（会话页：消息列表、富文本气泡、媒体气泡、搜索面板、长按表、转发选择器、编辑/撤回弹窗、飞散层）
- `ConversationViewModel.kt`（会话 VM：分页、Realtime、outbox、已读、回应、搜索、跳转、转发、撤回、偏好、解散、防重）
- `GroupScreens.kt` + `GroupViewModel.kt`（群信息/建群）
- `ChatMediaPrep.kt`（图片预处理、视频封面、语音录制/播放、拍照 FileProvider）
- `ChatDraftStore.kt`（草稿 DataStore，键与网站 localStorage 一致 `qz-chat-draft-<cid>`）
- `ChatRichText.kt`（B7 富文本解析）
- `ScatterBurst.kt`（B7 撤回 scatter 飞散，参数照搬 vanilla-disintegrate scatter 预设）
- `ChatUi.kt`（ChatBlue #3390EC、时间格式、头像）
- `core/data/.../ChatModels.kt`（行模型、游标、合并/排序、预览文案、媒体标记解析、群角色）
- `core/data/.../ChatRepository.kt`（全部聊天仓储：列表/消息/媒体/回应/搜索/编辑/撤回/转发/会话管理/群组）
- `core/data/.../ChatRealtime.kt`（`chat-<cid>` 频道：messages/members/reactions）
- `core/data/.../ChatMedia.kt`（媒体常量/校验/文件名/标记体）
- 单测文件（用户令之前已写，B5–B7 未补新测试）：`ChatModelsTest`、`ChatMediaTest`、`ChatRepositoryTest`、`ChatListViewModelTest`、`ConversationViewModelTest`、`GroupViewModelTest`。

### 3.3 架构变化要点

- 私聊从占位页变为独立 `:feature:chat` 模块 + `:core:data` 专属 Repository 层；其余模块只在接线处改动，业务逻辑未动（模块 1–4 未动）。
- 导航：`MainNav` 四栏不变；私聊内部用嵌套 `NavHost`（`ChatHost`），返回先弹嵌套栈。
- Realtime：supabase-kt 3.9 `RealtimeChannel`，`subscribe(blockUntilSubscribed = true)` 挂起式订阅，状态经 `ch.status` StateFlow 按枚举名映射；`removeChannel` 走独立 cleanup scope（VM onCleared 后仍可执行）。
- 消息分页：首段最新 50，游标 `(created_at, id)`；增量按水位拉取；UPDATE 未加载行忽略（防游标漂移）；过期消息客户端过滤 + 调 cleanup RPC。
- 媒体：上传走与头像同款 Storage REST 网关（带进度），`chat-media` 桶路径 `<cid>/<uid>/<唯一文件名>`；图片下采样 1440 / JPEG 82 / `_480` 小图；视频封面 `<base>_480.jpg`；语音 AAC .m4a。
- 权限：全部走后端 RLS/RPC（见 §4），客户端不自造权限判断；游客不调任何聊天 RPC。

## 4. 新增或修改的 RPC、表结构、Storage、RLS 及迁移

### 4.1 新增 RPC：无

模块 5 **未新建任何 RPC、表、列、Storage 桶、RLS 策略、迁移**，全部复用网站已有后端（审计结论；B1–B7 均无数据库改动）。

### 4.2 复用的 RPC（均已在网站生产使用，审计时只读核实）

| RPC | 用途 | 批次 |
|---|---|---|
| `my_conversations` / `my_group_conversations` / `my_hidden_conversations` | 会话列表 / 群列表 / 隐藏列表 | 1 / 4 |
| `get_or_create_conversation` | 1:1 会话（预留，列表入口已覆盖） | 1 |
| `mark_conversation_read` | 标记已读（`p_send_receipt` 走真实偏好，B6） | 1 / 6 |
| `search_conversation_messages` | 会话内搜索 | 3 |
| `edit_chat_message` / `delete_chat_message` | 编辑 / 撤回 | 3 |
| `forward_chat_message` | 转发（媒体正文可选） | 3 |
| `set_conversation_pin` / `set_conversation_mute` | 置顶 / 免打扰 | 4 |
| `hide_conversation` / `unhide_conversation` | 隐藏 / 恢复 | 4 |
| `cleanup_expired_messages` | 过期消息清理 | 1 |
| `create_group_conversation` | 建群（不传 `p_visibility`，走服务端默认 private） | 5 |
| `get_group_conversation_details` | 群详情（含 visibility / dissolved_at） | 5 |
| `add_group_members` / `remove_group_member` / `leave_group_conversation` | 邀人 / 移除 / 退群 | 5 |
| `rename_group_conversation` / `transfer_group_ownership` | 改名 / 转让群主 | 5 |
| `my_friends` | 好友列表（建群/邀人选择器） | 5 |
| `set_chat_background` / `set_disappearing_mode` | 背景/消失模式（原生未做设置 UI，仅读侧过期过滤） | — |

### 4.3 表结构：无新增表

复用：`conversations`、`conversation_members`、`messages`、`message_reactions`、`conversation_hides`（均为网站已有，RLS 已启用；`conversation_members` 无直写策略，写操作一律走 RPC）。

### 4.4 Storage

- `chat-media` 桶（私有，50MB 上限）：图片/语音/视频/文件上传与复制；策略要求路径首段为会话 id、次段为本人 uid（B2/B3 已按此接线）。
- `avatars` 桶（私有，2MB）：会话/群头像签名（`_128` 小图优先；群头像走 `avatars` 桶是假设，未验证，见 §6）。

## 5. 测试与构建结果

| 批次 | 云端 run | 结论 | APK |
|---|---|---|---|
| Batch 1+2 | 50578194212 | success | 2.0-batch19 / code 35，28,163,858 字节 |
| Batch 3 | 50583182472 | success | 2.0-batch20 / code 36，28,229,390 字节 |
| Batch 4 | 50584272266 | success（一次通过） | 2.0-batch21 / code 37，28,262,158 字节 |
| Batch 5 | 50585595308 | success（一次通过） | 2.0-batch22 / code 38，28,327,694 字节 |
| Batch 6 | 50586602843 | **failure**（编译错误，修复随 B7） | — |
| Batch 7 | 50587384012 / 50587970948 / **50588666174** | failure → failure → **success** | **2.0-batch24 / code 40，28,344,078 字节** |
| 第三阶段 | — | **用户令跳过，未执行** | — |

- B1–B4 单测结果（用户令之前已核对，见各批 TEST_REPORT）：B3 422 项 0 失败；B4 433 项 0 失败。
- B5–B7：按用户令跳过测试验证，未下载核对测试报告；云端构建的测试步骤是否跑过、结果如何，均未核对。
- 最终 APK（run 50588666174，artifact `qznb-batch2-my-debug` id `17351365066`）：`main-debug.apk`，**28,344,078 字节，SHA-256 `ba125940687b91a676388562ae6063559d82cedb510330e18a80cfc9154b122d`**，本地 aapt2 核对 `package='pw.qianzhi.app.native.debug' versionCode='40' versionName='2.0-batch24'`。
- 云端构建成功不等于真机验收通过（见 §7）。

## 6. 尚未解决的问题（各批遗留汇总）

1. **建群 uuid[] 编码未实测**（B5）：`create_group_conversation` / `add_group_members` 的 uuid 数组以 JSON 数组发送，仓储 MockEngine 只核对 URL/解码，服务端是否接受未真机验。
2. **群头像桶假设未验证**（B5）：群头像签名走 `avatars` 桶；网站无群头像上传入口；签名失败时 UI 回落首字母，未真机验。
3. **解散群失败文案依赖**（B6）：解散状态自动标上依赖发送失败文案含 `dissolved`；若 PostgREST 错误串不同，该分支不触发（打开已解散群时服务端 `dissolved_at` 分支不受影响）。
4. **撤回失败恢复的覆盖窗口**（B7）：RPC 期间若 Realtime 又更新过同一条消息，失败恢复会盖掉那次更新（小概率）。
5. **富文本边界**（B7）：标记嵌套、跨行、链接 URL 含括号等可能解析走样，未跑测试。
6. **飞散是重画非快照采样**（B7）：粒子是气泡色方块、位置取行坐标，不是气泡内容的真实碎片；占位立即出现（网站是播完飞散才拉回占位）。
7. **特效入场时钟依赖**（B7）：只对 10 秒内新消息生效，靠 `createdAt` 判断，时钟偏差大的设备可能不播或误播。
8. **防重点按只在 VM 层**（B6）：快速连点时第二次点按无反馈（按钮未置灰），可接受但未真机验。
9. **ON_RESUME 与 Realtime 重连增量可能重叠**（B6）：合并按 id 去重，未真机验。
10. **B5–B7 全部功能未经自动化测试验证**（用户令跳过）：见 §7 清单。
11. **网站侧已知缺口（非原生问题，记录备查）**：群聊 `send_room_message` 拒 `[[im-` 开头正文（工单 #55 第 10 批已知缺口，后端未放宽）；与本模块的私聊转发/媒体标记无关。

## 7. 需要用户在手机上进行的真机验收项目

**云端构建成功不等于真机验收通过。以下全部无真实设备证据，未验前不称可用。**

### 7.1 私聊（Batch 1～7，全部）

- 390px 显示：会话列表、会话页、群信息、建群页、搜索面板、长按菜单、转发选择器
- 会话列表真实数据往返：1:1 与群聊、置顶排序、未读角标、筛选、头像小图
- 文本收发真实往返：发送、对方已读双勾、群已读数、草稿保存/恢复、失败重试
- Realtime 真实往返：对方发来即时出现、断网重连后补齐、切后台回来补齐、15 秒兜底
- 图片/语音/视频/文件真实往返：上传、预览、播放、下载、大小上限报错
- 回复/引用跳转、搜索/跳转、回应、编辑、撤回（飞散观感）、转发真实往返
- 置顶/免打扰/隐藏 5 秒撤销/隐藏列表恢复真实往返与手感
- 建群/群信息/改名/邀人/移除/转让/退群/解散真实往返
- 已读回执偏好：关掉「发送已读回执」后对方是否看不到已读；关掉「显示已读回执」后自己是否看不到双勾
- 富文本：粗体/斜体/代码/删除线/下划线/链接点按/剧透点按；隐形墨水点按展开
- 气泡特效入场、撤回 scatter 飞散的真机观感
- 游客点私聊只见登录提示
- 弱网/失败重试、重复点按、空会话/空搜索/空好友

### 7.2 全项目回归（真机）

- 首页、发现、登录、我的、Dock 四栏切换、更新检查真机流程（模块 1–4 未动，但 B1–B7 的构建覆盖全项目）

## 8. 最终 APK 的构建结果及文件位置

- 最终 APK：**云端 run `50588666174`**，versionCode 40，versionName `2.0-batch24`，包名 `pw.qianzhi.app.native.debug`
- 文件：`main-debug.apk`，28,344,078 字节，SHA-256 `ba125940687b91a676388562ae6063559d82cedb510330e18a80cfc9154b122d`
- 本次 zip 内含该 APK（文件名见 zip 清单）；工作区副本：`~/workspace/tools/cloud-build/apk/main-debug.apk`
- **未生成正式签名密钥，未发布正式 APK。** 本 APK 为 Debug 包，仅供测试。Compose PR **#1** 仍 open、**未合并**（合并仍等真机验收通过后用户点头）。

## 9. 交付物清单（zip 内容）

- 最终 Debug APK（见 §8）
- 审计 `MODULE5_AUDIT.md`
- 各批 CHANGELOG：Batch 1～7
- 各批 TEST_REPORT：Batch 1～7（B5–B7 注明“用户令跳过测试、未验证”）
- 第三阶段记录 `MODULE5_PHASE3_INTEGRATION_TEST.md`（跳过，未执行）
- 本报告 `MODULE5_FINAL_DELIVERY_REPORT.md`（放进 zip 内，也留在工作区）

## 10. 需要用户定夺的问题（原话问题）

1. 消失的私信设置 UI（模式/时长选择）做不做？（读侧过期过滤已做。）
2. 壁纸 / 气泡与全屏特效 / 贴纸面板做不做？（特效标记透传已做；全屏特效未做原生播放。）
3. 语音/视频通话是否另行立项？（模块 5 不含通话。）
4. 群头像上传入口：网站没有，原生是否也不做？（默认不做。）
5. 底部导航“私聊”是否显示未读角标？（B1 已按拟做实现：列表总未读数角标，与网站 Friends 页未读口径一致；仍作为确认项。）
6. Typing 指示：网站有，不在 11 项范围内，是否后续加上？
7. 公开群发现/加入：网站有（工单 #55 第 10 批），不在模块 5 的 11 项范围内，是否后续加上？
8. 全屏特效（screen-气球/礼花/激光等）原生播放做不做、怎么做？
9. @提及点按是否接个人页？（原生目前无从气泡进个人页的入口。）
10. 管理后台是否需要为私聊加任何东西？（模块 5 未发现需要；如有，另立项。）
