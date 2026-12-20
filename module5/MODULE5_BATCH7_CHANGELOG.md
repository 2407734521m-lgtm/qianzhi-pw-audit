# 模块 5 批 7 变更记录 — UI 统一（对照网站私聊界面）

- 批号：B7
- 版本：`2.0-batch24` / code `40`
- 日期：2026-12-20
- 上游：B6（`2052135a`）

> **用户令跳过测试（2026-12-20 13:22 用户新指令）：** 本批不写新测试、不跑测试套件；
> 云端构建只用于确认编译通过并产出 APK，构建失败只修编译错误。功能未经自动化测试验证，
> 需用户真机验收，问题后续再修。测试报告（MODULE5_BATCH7_TEST_REPORT.md）中如实注明。

## 本批做了什么

### 1. 富文本渲染（网站同款标记，之前只去标记显示纯文本）

- 新增 `feature/chat/.../ChatRichText.kt`：`parseChatRichText()`，左到右扫描、
  最早匹配优先，支持 `**粗体**`、`__斜体__`、`` `代码` ``、`~~删除线~~`、
  `++下划线++`、`[label](url)` 链接、`@[label](id)` @提及、`||剧透||`。
  未闭合的标记按原文显示（网站同款）。
- 气泡正文改走富文本 `Text`（带 `LinkAnnotation`）：链接下划线+蓝色，
  点按走系统浏览器；@提及加粗蓝色（点按无动作——原生没有从气泡进个人页
  的入口，见“未做”）；剧透未展开时是实色块（文字透明），点按切换展开/收起，
  每条消息独立记展开状态；代码等宽字体+底色。
- 列表预览与引用预览仍用纯文本 `stripChatRichText`（网站同款，预览不渲染富文本）。

### 2. 隐形墨水点按展开（之前只显示 •••，点不开）

- 隐形墨水气泡点按切换显示/隐藏原文（`inkRevealed`，按消息 id+正文记状态）；
  列表预览仍只显示 •••，不泄漏原文（网站同款）。

### 3. 气泡特效入场（slam / loud / gentle，之前只透传标记）

- 10 秒内新到的消息：slam 从 1.4 倍缩回、loud 从 1.15 倍缩回（200ms）、
  gentle 淡入（500ms）；打开历史记录不重播旧特效。
- 全屏特效（screen-气球/礼花/激光等）未做原生播放：网站是全屏 DOM 特效，
  无原生对等实现；标记仍透传保留、转发/编辑时保留前缀。是否做、怎么做，
  需用户定夺（见“未做”）。

### 4. 撤回 scatter 飞散（网站同款，之前只改 deletedAt）

- `ConversationViewModel.deleteMessage()` 改为网站规则：点确认瞬间本地
  标已撤回、RPC 同一刻发出，失败时把原行插回原位并报错、不丢消息；
  同时置 `withdrawEffectId` 触发飞散。
- 新增 `feature/chat/.../ScatterBurst.kt`：Compose Canvas 粒子飞散。
  来源说明（直接照搬口径）：上游是 WebGL2/DOM 的 JS 库
  vanilla-disintegrate@1.6.1（MIT，https://github.com/uvarov-frontend/vanilla-disintegrate），
  代码无法直接搬进 Kotlin，因此**只照搬它已公开的 scatter 预设 17 个字段的数值**
  （1100ms、stagger 70、release left、releaseRandomness 0.22、fadeStart 0.12、
  horizontalTravel [-125, 125]、verticalTravel [-105, 36]、horizontalDrift 42、
  swirl 8、endScale 0.4、rotation [0, 0]、curve burst、alphaThreshold 0、
  particleSize auto、waveTurns 1、layoutRelease 0.6），按这些数值在 Canvas 里
  重画同款行为——48 个气泡色小方块从左到右依次脱落、往上飘淡出；
  许可证与来源已写进文件头注释。
- 会话页：每行上报窗口坐标（`onGloballyPositioned`），撤回时在该行
  最后位置上叠加飞散层，1100ms 后清状态；无坐标时直接清状态、不卡住。
- 与网站的一处偏差：原生行在确认瞬间就变成「消息已撤回」占位，
  网站是播完飞散才拉回占位。原生为保列表不跳动，先取了占位立即出现；
  飞散仍在占位上方播 1100ms。

### 5. 已有的统一项（B1–B6 已做，本批核对无改动）

- Telegram 浅色：白底、自己的气泡蓝 #3390ec、时间贴气泡右下角、已读双勾 ✓✓、
  群已读数；列表置顶/免打扰标签、未读角标、置顶优先排序。
- 长按菜单、回应芯片、搜索面板、转发选择器、群信息/建群页均已按网站文案接线。

## 改动文件

- `feature/chat/src/main/java/pw/qianzhi/feature/chat/ChatRichText.kt`（新增）
- `feature/chat/src/main/java/pw/qianzhi/feature/chat/ScatterBurst.kt`（新增）
- `feature/chat/src/main/java/pw/qianzhi/feature/chat/ConversationViewModel.kt`
  （撤回乐观+失败恢复、withdrawEffectId）
- `feature/chat/src/main/java/pw/qianzhi/feature/chat/ConversationScreen.kt`
  （富文本正文、隐形墨水点按、特效入场、飞散层、行坐标上报；
  同时含 B6 的编译修复：`showReceipts` 改为 `MessageList` 参数，
  B6 提交 run 50586602843 曾因此变量未定义而编译失败）
- `app/main/build.gradle.kts`（code 40 / 2.0-batch24）
- `.github/workflows/android.yml`（debug badging code 40）

## 未改动 / 未做

- 无新表 / 新 RPC / 新 Storage / 新 RLS / 无迁移。复用既有后端。
- 模块 1–4 未动。
- 无新增测试（用户令跳过测试）。
- 全屏特效（screen-…）未做原生播放，需用户定夺。
- @提及点按无动作（无原生个人页入口），需用户定夺是否接。
- 群头像上传、壁纸/气泡设置、贴纸面板、语音/视频通话、消失消息设置 UI、
  公开群发现、Typing 指示：均不在本批范围（见最终报告的用户定夺清单）。

## 已知风险 / 待真机验收

- 云端构建记录：B7 首提交 `26d41b12` 的 run **50587384012** 编译失败
  （`:feature:chat:compileDebugKotlin`，两处：`ChatRichText.kt` 的
  `LinkAnnotation.Clickable` 在本项目 Compose 版里没有 `onClick` 参数；
  `ConversationScreen.kt` 包 Box 的改动漏了一个闭合大括号，级联报错）。
  修复提交 `71d8d920` 的 run **50587970948** 仍编译失败（`LinkInteraction`
  类不存在；`boundsInWindow()` 已删）。修复提交 `087f2317` 的 run
  **50588666174 success**：经实查 ui-text 1.9.4 jar，`LinkInteractionListener`
  是单方法接口 `onClick(LinkAnnotation)`，改用 SAM lambda；窗口 Rect 改用
  `localToWindow(Offset.Zero)` + size 手工拼。最终 APK 2.0-batch24 / code 40，
  28,344,078 字节，SHA-256 `ba125940687b91a676388562ae6063559d82cedb510330e18a80cfc9154b122d`。
- 富文本解析器是新写的纯函数，未跑测试：标记嵌套（如粗体里套链接）、
  标记跨行、链接 URL 含括号等边界情况可能解析走样，需真机验。
- 链接点按走 `LinkAnnotation.Url`（Compose 经 LocalUriHandler 打开），
  未真机验；@提及点按无动作。
- 飞散粒子是 Canvas 重画、不是网站的快照采样：粒子是按气泡色画的方块，
  不是气泡内容的真实碎片；位置取行坐标、不是气泡精确框。真机观感需用户验。
- 特效入场只对 10 秒内新消息生效；Realtime 到达与历史加载的边界靠
  `createdAt` 判断，时钟偏差大的设备可能不播或误播。
- 撤回失败恢复：恢复的是删除前的原行对象；若同一条消息在 RPC 期间
  又被 Realtime 更新过，恢复会盖掉那次更新（小概率，需真机验）。
