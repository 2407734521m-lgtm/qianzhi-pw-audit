# 模块 5 批 3 变更记录 — 回复跳转 / 表情回应 / 长按菜单 / 搜索 / 转发 / 编辑 / 撤回

- 批号：B3
- 版本：`2.0-batch20` / code `36`
- 基底：B2 提交 `83965a15`（云端构建已绿，run 50578194212）
- 审计依据：`MODULE5_AUDIT.md` §(b)/(c)（reactions 表、search/edit/delete/forward RPC、Storage copy 规则）
- 状态：代码与测试已写完；云端构建验证待跑。

## 改动文件

### 新增

| 文件 | 内容 |
|---|---|
| `MODULE5_BATCH3_CHANGELOG.md` | 本文件 |
| `MODULE5_BATCH3_TEST_REPORT.md` | 测试报告（构建后更新） |

### 修改

| 文件 | 改动 |
|---|---|
| `core/data/.../ChatModels.kt` | 新增 `CHAT_TAPBACKS`（网站 6 个 tapback：❤️ 👍 👎 😂 ‼️ ❓） |
| `core/data/.../ChatRepository.kt` | 接口 + 实现新增 `addReaction`（insert `message_reactions`）、`removeReaction`（suspend delete，双字段过滤）、`searchMessages`（RPC `search_conversation_messages`，空白查询直接返回空）、`editMessage`（RPC `edit_chat_message`，void 不解码）、`deleteMessage`（RPC `delete_chat_message`，void 不解码）、`forwardMessage`（RPC `forward_chat_message`，解码 Long 新消息 id）、`copyChatMediaObject`（Storage `copy(from, to, chat-media)`）；新增 `ChatSearchHit`（message_id/body/sender_id/created_at） |
| `core/data/.../ChatRealtime.kt` | 新增事件 `ReactionChanged(messageId)`；`SupabaseChatChannel.start` 增加全局 `message_reactions` 订阅（INSERT/UPDATE 读 record，DELETE 读 oldRecord），VM 按已加载消息过滤 |
| `core/data/.../ChatRepositoryTest.kt` | 新增 7 项仓储单测：addReaction POST 路径、removeReaction DELETE 双过滤、searchMessages 解码 + 空白不请求、edit/delete void RPC 成功/失败、forward 解码 Long + 失败、copy 的 Storage copy 端点 |
| `feature/chat/.../ConversationViewModel.kt` | 新增 `_notice`/`notice` + `showNotice`（一次成功提示，3 秒自动消失）；`_jumpTargetId`/`jumpTargetId` + `jumpToMessage`（已加载直接定目标；否则逐页向上翻最多 60 轮，命中定目标、未命中报错）+ `clearJumpTarget`；搜索状态（`searchOpen/searchQuery/searchResults/searching`）+ `setSearchOpen` + `updateSearchQuery`（300ms 防抖、请求号守卫）；`toggleReaction`（乐观切换，一人一回应，同表情取消、换表情先删后加，失败从服务端回滚 + 报错）；`editMessage`（保留气泡特效前缀、2000 字截断、乐观更新 body + editedAt）；`deleteMessage`（乐观置 deletedAt）；`loadForwardTargets`（会话列表作转发目标）；`forwardMessage`（禁转当前会话；媒体先复制到目标会话文件夹再调 RPC，成功提示“已转发”）+ `copyForwardMedia`（图片/音频/视频/文件四种体构造，小图/海报尽力复制）；`loadOlder` 拆出 `loadOlderPage(): Boolean` 供跳转复用；Realtime 处理新增 `ReactionChanged`（已加载才刷新）；去重重复 import（`chatImageThumbPath` / `parseChatMediaBody` 各删一处，保留 `mergeChatMessages` / `thumbPathFor`） |
| `feature/chat/.../ConversationScreen.kt` | 顶栏加搜索按钮；搜索面板（查询框、加载中、无结果、结果列表点按跳转并关闭搜索，隐身墨水结果只显示 `•••`）；成功提示条（primaryContainer，3 秒自动消失）；消息气泡长按 `combinedClickable` 弹出底部操作表（6 个 tapback、回复、复制、转发、编辑/撤回仅自己未撤回消息、下载仅媒体消息）；气泡下回应小芯片（分组计数、自己的高亮、点按切换）；引用点击跳原文（未加载的引用点按同样走跳转翻页）；跳转目标滚动 + 淡黄高亮 1.5 秒后清除；转发目标选择对话框（列表头像用首字母占位）；编辑对话框（预填去特效正文）；撤回确认对话框 |
| `feature/chat/.../ConversationViewModelTest.kt` | Fake 仓储补 7 个新接口方法（可配行为：回应/搜索/编辑/删除/转发/复制 + `reactionsByMessage`）；新增 16 项 B3 单测（回应增/删/换/失败回滚、搜索防抖/空白清除、跳转已加载/翻页命中/未命中报错、编辑保留特效前缀/失败、撤回置 deletedAt、转发文本/禁转当前/图片复制后转发、Realtime ReactionChanged 刷新） |
| `feature/chat/.../ChatListViewModelTest.kt` | Fake 仓储补 7 个新接口方法（列表 VM 不调用，默认返回） |
| `app/main/build.gradle.kts` | versionCode 36 / versionName `2.0-batch20` |
| `.github/workflows/android.yml` | debug badging 改 36 / 2.0-batch20 |
| `MODULE5_BATCH1_TEST_REPORT.md`、`MODULE5_BATCH2_TEST_REPORT.md` | B1/B2 测试报告（此前只在本地，本批一并推送） |

## 已完成功能

- 回复/引用跳转：点引用气泡跳原文；原文已加载直接滚动高亮；未加载时逐页向上翻最多 60 轮（网站同款上限），命中滚动高亮、未命中提示“找不到这条消息，可能已撤回或太久远。”
- 表情回应：气泡下小芯片分组显示（表情 + 计数，自己的高亮）；点芯片切换；长按表顶部 6 个 tapback 一键回应；一人一回应，换表情先删后加；失败从服务端重拉回滚并提示。
- 长按菜单：回复（设引用目标）、复制（正文去特效；媒体复制预览文本）、转发、编辑（仅自己未撤回，保留气泡特效前缀）、撤回（确认框，成功后行内显示“消息已撤回”）、下载（仅媒体消息，走已有 DownloadManager）。
- 会话内搜索：顶栏搜索入口，300ms 防抖，RPC `search_conversation_messages`（上限 30，服务端定），结果点按关闭搜索并跳转原文；隐身墨水消息在结果里只显示 `•••`。
- 转发：选目标会话（列表复用 `loadConversations`），禁转当前会话；媒体先复制对象到目标会话文件夹（小图/海报尽力复制），再调 `forward_chat_message`，成功提示“已转发”。
- Realtime：`message_reactions` 全局订阅，变化时只刷新已加载消息的回应。

## 数据库 / RPC / Storage / RLS

- 无新增、无修改。复用 `message_reactions` 表（已有 RLS：插自己 + 会话成员 + 未撤回 + 功能开关 + 纪律门控；删自己）；复用 RPC `search_conversation_messages` / `edit_chat_message` / `delete_chat_message` / `forward_chat_message`（生产 `pg_proc` 已核对返回类型：search 返回 TABLE，edit/delete void，forward bigint；转发禁言门控是纪律 `member_moderation_allows`，不是会话静音）；复用 `chat-media` 桶 Storage copy（同桶内复制，路径 `<目标会话>/<自己>/<唯一名>`）。

## 影响 Modules 1–4

- 无功能影响。只改聊天模块与版本/badging；`ChatRepository` 接口新增方法，旧调用方不受影响。

## 已知风险 / 待验证

1. `BucketApi.copy(from, to, destBucket)` 参数顺序以云端构建 + 仓储单测为准（javap 确认为三 String 参数；运行时行为待真机/云端验证）。
2. `addReaction` 的 insert + `select()` 解码 `List<JsonObject>` 需云端构建验证。
3. `removeReaction` 的 suspend delete DSL 形状（filter 内双 eq）需云端构建验证。
4. 跳转滚动用 `LazyColumn.scrollToItem`（reverseLayout 下按布局索引）；真机上需确认滚动位置与高亮可见。
5. 撤回的 dust 动画是 B7（本批只做 RPC + 行内“消息已撤回”）；富文本渲染也是 B7（本批气泡仍显示去标记纯文本）。
6. 长按菜单的编辑/撤回未在 UI 层做“仅自己”以外的权限校验——后端 RPC/RLS 会拦，失败时提示；群聊里非自己消息不显示这两项。

## 下一批任务（B4）

- 会话管理：置顶/静音/隐藏/恢复（RPC `set_conversation_pin` / `set_conversation_mute` / `hide_conversation` / `unhide_conversation` / `my_hidden_conversations`，先核对返回类型）；列表长按菜单；左滑隐藏 + 5 秒撤销（撤销窗内不调隐藏 RPC）；隐藏会话列表入口与恢复。
