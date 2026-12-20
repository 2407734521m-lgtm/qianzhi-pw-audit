# 模块 5 批 7 测试报告 — UI 统一（富文本 / 隐形墨水 / 特效入场 / 撤回 scatter）

- 批号：B7
- 版本：`2.0-batch24` / code `40`
- 构建：云端 GitHub Actions run **50588666174**，结论 **success**
- 报告日期：2026-12-20

> **用户令跳过测试、未验证（2026-12-20 13:22 用户新指令，立即生效）：**
> 跳过第三阶段集成测试与各批次的单测/集成测试验证环节，不再跑测试套件、
> 不再为新功能补写测试。本报告因此**不核对、不声称任何测试结果**：
> 云端构建的测试步骤是否跑过、跑过多少项、是否通过，本批均未下载测试报告、
> 未核对。**B7 功能未经自动化测试验证，需用户真机验收，问题后续再修。**
> 云端构建只用于确认编译通过并产出 APK；构建失败只修编译错误。

## 云端构建经过

| 尝试 | 提交 | 结果 | 根因 |
|---|---|---|---|
| 1 | 26d41b12（B7） | **failure**（run 50587384012） | `:feature:chat:compileDebugKotlin`：`ChatRichText.kt` 的 `LinkAnnotation.Clickable` 在本项目 Compose 版里没有 `onClick` 参数；`ConversationScreen.kt` 包 Box 的改动漏了一个闭合大括号，级联报 ConversationTopBar/SearchPanel/MessageList 等未定义 |
| 2 | 71d8d920（修复 1） | **failure**（run 50587970948） | `LinkInteraction` 类在本项目 Compose 1.9.4 里不存在；`LayoutCoordinates.boundsInWindow()` 已删 |
| 3 | 087f2317（修复 2） | **success**（run 50588666174） | 修复 2 经实查 ui-text 1.9.4 jar：`LinkInteractionListener` 是单方法接口 `onClick(LinkAnnotation)`，改用 SAM lambda；窗口 Rect 改用 `localToWindow(Offset.Zero)` + size 手工拼 |

## APK

- `main-debug.apk`，28,344,078 字节，
  SHA-256 `ba125940687b91a676388562ae6063559d82cedb510330e18a80cfc9154b122d`，
  本地 aapt2 核对：`package='pw.qianzhi.app.native.debug' versionCode='40' versionName='2.0-batch24'`。
  云端产物路径：`~/workspace/tools/cloud-build/apk/main-debug.apk`。
  （最终交付以 Phase 4 的 APK 为准；本批构建即最终构建，见最终交付报告。）

## 未验证（需真机验收）

- 富文本解析：标记嵌套、跨行、链接 URL 含括号等边界可能走样，未跑测试、未真机验。
- 链接点按（`LinkAnnotation.Url` 走 LocalUriHandler）、剧透点按展开、
  隐形墨水点按展开：未真机验。
- 撤回 scatter 飞散：Canvas 重画、非网站快照采样；粒子是气泡色方块、
  位置取行坐标；占位立即出现（与网站播完才拉回占位有一处偏差）。未真机验。
- 特效入场（slam/loud/gentle）只对 10 秒内新消息生效，未真机验。
- 撤回失败恢复：恢复原行对象，若 RPC 期间 Realtime 又更新过同一条，
  恢复会盖掉那次更新（小概率），未真机验。
- 全屏特效未做原生播放；@提及点按无动作（见 B7 变更记录）。
