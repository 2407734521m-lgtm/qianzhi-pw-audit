# 模块 5 批 6 变更记录 — 失败/重试/离线恢复 + Realtime 生命周期硬化

- 批号：B6
- 版本：`2.0-batch23` / code `39`
- 日期：2026-12-20
- 上游：B5（`1eff03ed` + 测试报告 `0b8699f7`）

> **用户令跳过测试（2026-12-20 13:22 用户新指令）：** 本批不写新测试、不跑测试套件；
> 云端构建只用于确认编译通过并产出 APK，构建失败只修编译错误。功能未经自动化测试验证，
> 需用户真机验收，问题后续再修。测试报告（MODULE5_BATCH6_TEST_REPORT.md）中如实注明。

## 本批做了什么

### 1. 已读回执偏好真实接线（网站同款，不再写死 true）

- `ConversationViewModel` 新增构造参数（均带默认值 `true`，旧调用方/旧测试无需改动）：
  `sendReadReceipts: () -> Boolean`、`showReadReceipts: () -> Boolean`。
- `markReadSoon()` 改为传 `sendReceipt = sendReadReceipts()`（网站 `Chat.tsx` 传
  `userPreferences.chat.sendReadReceipts`；服务端仍会与库里存的偏好做 AND）。
- `QianzhiApp.conversationViewModel()` 从共享的 `PreferencesSyncManager` 实时读取
  `prefs.value.chat.sendReadReceipts / showReadReceipts`（模块 4 批 7 的同一份偏好，
  与网站 `userPreferences.chat` 同源，跨设备同步由该管理器负责）。
- `ConversationScreen`：`showReadReceipts` 关时，自己的消息不显示 ✓✓，
  也不显示群「已读 N 人」（网站同款：`userPreferences.chat.showReadReceipts` 门控）。
  `MessageBubble` 新增 `showReceipts: Boolean = true` 参数。

### 2. 解散群的发送行为（网站同款）

- 发送失败文案含 `dissolved`（忽略大小写）时，VM 把本地群信息标为已解散
  （`group.copy(dissolvedAt = now)`），并报错「该群已解散，无法发送消息。」，
  不再让用户对着已解散的群反复重试；失败的 outbox 条目照常标 Failed 可重试
  （重试时 `sendText/sendMedia` 的解散前置检查会直接拦截并提示）。
- `sendText()` / `sendMedia()` 增加解散前置检查（第二道防线：输入框已禁用时仍防
  止已排队的发送漏网）。
- 会话页：解散时顶部出现「该群已解散，无法发送消息。」横幅，输入框禁用，
  占位文案变为「该群已解散」；打开已解散的群（服务端 `dissolved_at` 非空）
  立即就是这个状态。

### 3. 重复点按防护

- 列表 VM：`togglePin` / `toggleMute` / `restoreHidden` 增加按会话 id 的在途集合
  `actionBusy`，同一会话的上一次 RPC 未完成时忽略新的点按（之前快速连点会让
  乐观翻转执行两次、第一次的失败回滚恢复成错误状态）。
- 会话 VM：`forwardMessage` 增加 `forwarding` 标志，一次只转发一条
  （之前连点会在媒体复制 + RPC 期间把同一条消息转发两次）；
  `toggleReaction` 增加按消息 id 的 `reactionBusy`，同一条消息的上一次
  切换未完成时忽略新的点按（之前快速连点会让 remove/add 交错、芯片与服务端不一致）。
- 已有的防护不变：`retryOutbox` 只重试 Failed 条目；群操作（改名/邀人/移除/
  转让/退群）与建群已有 `busy` / `creating` 标志（B5）。

### 4. Realtime 生命周期与离线恢复硬化

- 会话页新增 `ON_RESUME` 恢复：`DisposableEffect(LocalLifecycleOwner)` 监听
  `Lifecycle.Event.ON_RESUME`，调用 `viewModel.refreshOnResume()` 拉一次增量
  （无水位时安静重载首段），切回前台/从别的页面回来后，不用等 Realtime
  重连或 15 秒兜底轮询就能看到离线期间到的消息。
- 其余生命周期机制已在 B1 就位，本批核对无改动：
  `SupabaseChatChannel.start()` 先 `stop()` 再建新 channel（可重复调用不泄漏）；
  VM `close()` 取消兜底轮询/状态收集/事件收集并 `removeChannel`；
  重连后只拉水位增量；未连接时 15 秒兜底轮询。
- 弱网错误态：发送/媒体/搜索/回应/编辑/撤回/转发/置顶/免打扰/隐藏/群操作
  的失败都已有真实报错文案与重试入口（B1–B5 已实现），本批未新增；
  空态/加载失败态亦已在 B1–B5 就位。

## 改动文件

- `feature/chat/src/main/java/pw/qianzhi/feature/chat/ConversationViewModel.kt`
  （偏好参数、解散处理、forward/reaction 防重、refreshOnResume、注释更新）
- `feature/chat/src/main/java/pw/qianzhi/feature/chat/ChatListViewModel.kt`
  （pin/mute/restore 防重）
- `feature/chat/src/main/java/pw/qianzhi/feature/chat/ConversationScreen.kt`
  （已读勾门控、解散横幅+输入框禁用、ON_RESUME 恢复）
- `core/data/src/main/java/pw/qianzhi/core/data/ChatRepository.kt`（注释更新）
- `app/main/src/main/java/pw/qianzhi/app/QianzhiApp.kt`（偏好接线）
- `app/main/build.gradle.kts`（code 39 / 2.0-batch23）
- `.github/workflows/android.yml`（debug badging code 39）

## 未改动

- 无新表 / 新 RPC / 新 Storage / 新 RLS / 无迁移。复用既有后端。
- 模块 1–4 未动。
- 无新增测试（用户令跳过测试）。

## 已知风险 / 待真机验收

- 云端构建记录：B6 提交 `2052135a` 的 run **50586602843** 编译失败
  （`:feature:chat:compileDebugKotlin`，`ConversationScreen.kt` 的
  `MessageList` 里引用了只在 `ConversationScreen` 里定义的 `showReceipts`），
  修复（把 `showReceipts` 改为 `MessageList` 的参数、由调用方传入）随 B7
  提交一并推送，B6 代码的编译验证以 B7 的构建为准。详见 B7 变更记录。
- 已读回执偏好：关掉「发送已读回执」后，对方是否真的看不到已读——需真机验
  （服务端 AND 逻辑 + 本端传参都已接线，但未跑测试、未真机验）。
- 解散群：服务端返回的失败文案是否含 `dissolved` 取决于 PostgREST 错误串；
  若文案不同，解散状态不会自动标上——需真机验（打开已解散群时服务端
  `dissolved_at` 分支不受此影响）。
- ON_RESUME 增量拉取：与 Realtime 重连增量可能重叠拉取同一批消息，
  合并按 id 去重（B1 的 `mergeChatMessages`），未真机验。
- 防重点按：只在 VM 层拦截，未在按钮层置灰；快速连点时第二次点按无反馈，
  属可接受行为，未真机验。
