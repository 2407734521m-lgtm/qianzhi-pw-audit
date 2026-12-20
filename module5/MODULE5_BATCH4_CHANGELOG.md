# 模块 5 批 4 变更记录 — 会话管理（置顶 / 免打扰 / 隐藏 / 恢复）

- 批号：B4
- 版本：`2.0-batch21` / code `37`
- 基底：B3 提交 `1a267007`（测试报告补推；云端构建已绿，run 50583182472）
- 审计依据：`MODULE5_AUDIT.md` §(b)/(c)（pin/mute/hide RPC 与 `conversation_hides` 规则）
- 状态：代码与测试已写完；云端构建验证待跑。

## 改动文件

### 新增

| 文件 | 内容 |
|---|---|
| `MODULE5_BATCH4_CHANGELOG.md` | 本文件 |
| `MODULE5_BATCH4_TEST_REPORT.md` | 测试报告（构建后更新） |

### 修改

| 文件 | 改动 |
|---|---|
| `core/data/.../ChatRepository.kt` | 接口 + 实现新增 `setConversationPin`（RPC `set_conversation_pin`）、`setConversationMute`（RPC `set_conversation_mute`）、`hideConversation`（RPC `hide_conversation`）、`unhideConversation`（RPC `unhide_conversation`）、`loadHiddenConversations`（RPC `my_hidden_conversations`，解码 `HiddenConversationRow`；失败返回 null 以区别于空列表）。四个写 RPC 均返回 void，不解码 |
| `core/data/.../ChatRepositoryTest.kt` | 新增 4 项仓储单测：pin/mute void RPC 成功/失败 + 端点断言、hide/unhide 双 RPC 端点、隐藏列表解码 + 失败返回 null |
| `feature/chat/.../ChatListViewModel.kt` | 新增 `_actionError`（置顶/免打扰/隐藏/恢复失败提示）、`PendingHide` + `_pendingHide` + `hideJob`、`_hiddenConversations` + `_hiddenLoading`；新增 `togglePin`（乐观改 pinnedAt 并用 `sortConversations` 重排，失败回滚）、`toggleMute`（乐观改 muted，失败回滚）、`hideWithUndo`（行立即离列表、5 秒撤销窗内不调隐藏 RPC，窗满调 RPC；已有待隐藏时先把上一条的 RPC 立即发出，不静默丢弃）、`undoHide`（取消任务并重载列表）、`loadHidden`、`restoreHidden`（成功后从隐藏列表移除并刷新主列表）；`emitLoaded` 同步更新未读总数回调；`onCleared` 取消隐藏任务 |
| `feature/chat/.../ChatListScreen.kt` | 列表长按弹出底部操作表（置顶/取消置顶、免打扰/取消免打扰、隐藏会话、取消）；每行包 `SwipeToDismissBox`（左/右滑都触发隐藏）；待隐藏提示条（“已隐藏「名字」”+ 撤销按钮）；过滤 chips 下加“已隐藏的会话”入口行；新增 `HiddenConversationsScreen`（返回栏、隐藏列表、每行恢复按钮、空态/失败态）；`ConversationRow` 改 `combinedClickable`（点按打开、长按菜单） |
| `feature/chat/.../ChatHost.kt` | 加 `hidden` 路由（`HiddenConversationsScreen`，复用列表 VM）；列表页加 `onOpenHidden` 回调；回列表时静默刷新（恢复的会话重新出现） |
| `feature/chat/.../ChatListViewModelTest.kt` | Fake 仓储补 5 个新接口方法（可配行为 + 调用记录）；新增 7 项 B4 单测（置顶乐观+重排+取消、置顶失败回滚、免打扰乐观、隐藏 5 秒窗内不调 RPC/窗满调 RPC、撤销取消并重载、隐藏列表加载+恢复、恢复失败报错） |
| `feature/chat/.../ConversationViewModelTest.kt` | Fake 仓储补 5 个新接口方法（会话 VM 不调用，默认返回） |
| `app/main/build.gradle.kts` | versionCode 37 / versionName `2.0-batch21` |
| `.github/workflows/android.yml` | debug badging 改 37 / 2.0-batch21 |

## 已完成功能

- 置顶/取消置顶：长按菜单，乐观改置顶标记并立即重排（置顶在前），失败回滚并提示。
- 免打扰/取消免打扰：长按菜单，乐观改静音标记，失败回滚并提示；免打扰只影响通知口径，不影响未读角标（与网站一致）。
- 隐藏会话：左滑或右滑、长按菜单“隐藏会话”都触发；行立即从列表消失，顶部出现 5 秒撤销条；5 秒内点撤销取消隐藏（不调 RPC，重载列表恢复）；5 秒窗满才调 `hide_conversation`；窗内再隐藏另一条时，上一条的隐藏 RPC 立即发出（不静默丢弃）；隐藏失败提示并重载列表以与服务端对齐。
- 已隐藏的会话：列表入口行进隐藏列表页（`my_hidden_conversations`），每行显示标题/最后消息/恢复按钮；点恢复调 `unhide_conversation`，成功后该行消失、主列表刷新；点行本身进会话（新消息会自动取消隐藏，服务端触发器行为）。
- 注意：隐藏不是删除——会话数据与消息都在；对方发新消息后该会话自动回列表（服务端 `unhide_conversation_on_message` 触发器）。

## 数据库 / RPC / Storage / RLS

- 无新增、无修改。复用 RPC `set_conversation_pin` / `set_conversation_mute` / `hide_conversation` / `unhide_conversation` / `my_hidden_conversations`（生产 `pg_proc` 已核对：四个写 RPC 返回 void，隐藏列表返回 TABLE(conversation_id, is_group, title, avatar_path, hidden_at, last_message_body, last_message_at)）；复用 `conversation_hides` 表已有 RLS（仅本人行 CRUD）。

## 影响 Modules 1–4

- 无功能影响。只改聊天模块与版本/badging；`ChatRepository` 接口新增方法，旧调用方不受影响。

## 已知风险 / 待验证

1. `SwipeToDismissBox` 的 `confirmValueChange` 返回 true 后行离列表是 VM 同步更新驱动的；真机上需确认左滑手感与行消失动画不冲突。
2. 连续隐藏两条时第一条的 RPC 是 fire-and-forget（失败不提示）；下次刷新时该行会重新出现（服务端未隐藏），属可接受的最终一致。
3. 隐藏列表的头像用 `avatars` 桶签名（与主列表同一规则）；群隐藏行的头像路径若是群头像，B1 假设的 `avatars` 桶待 B5 核对。
4. 未读总数在隐藏/恢复后按当前列表重算；服务端总数口径以 `loadConversations` 返回为准。

## 下一批任务（B5）

- 群组：群信息页（成员列表/角色/入群时间）、建群（名字必填 + 至少 1 位好友，选择器复用 `member_directory` / `my_friends`，先核对返回形态）、改群名、加人、移出成员、退群、转让群主；核对 `my_role` 取值与群头像桶/路径；不做群头像上传（网站无此入口）。
