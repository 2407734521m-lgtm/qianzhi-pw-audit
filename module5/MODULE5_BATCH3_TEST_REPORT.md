# 模块 5 批 3 测试报告 — 回复跳转 / 表情回应 / 长按菜单 / 搜索 / 转发 / 编辑 / 撤回

- 批号：B3
- 版本：`2.0-batch20` / code `36`
- 构建：云端 GitHub Actions run **50583182472**，结论 **success**
- 报告日期：2026-12-20

## 云端构建经过

| 尝试 | 提交 | 结果 | 根因 |
|---|---|---|---|
| 1 | 08b63285 | `:core:data:compileDebugKotlin` 失败 | `ChatRealtime.kt` reactions 订阅的 `when (action)` 漏了 `PostgresAction.Select` 分支——supabase-kt 3.9 的 `PostgresAction` 密封类含 Select，when 必须穷尽（见修复 1） |
| 2 | cf525b5b | `:core:data:testDebugUnitTest` 失败，`copyChatMediaObject_postsToStorageCopy` 1 项失败 | `client.storage.from()` 触发默认磁盘 resumable 缓存，`Settings()` 在 Gradle test worker 里抛 NPE（见修复 2/3） |
| 3 | fedc59c1 | 同上 1 项失败（诊断版） | 临时诊断打印证实：`DIAG raw copy THREW java.lang.NullPointerException`，XML system-err 栈顶 `NoArgKt.Settings <- SettingsResumableCache <- createDefaultResumableCache <- StorageImpl.get`（见修复 2/3） |
| 4 | 2f11b1f2 | **success** | — |

## 修复记录（批 3 构建中发现的问题）

- **修复 1（编译）**：reactions 订阅 `when` 补 `is PostgresAction.Select -> null`
  （Select 无行变更，直接忽略）。
- **修复 2（根因定位）**：`copyChatMediaObject` 的包装 `try/catch` 把异常吞成
  `false`，云端只看到 `assertTrue` 失败。临时诊断版直接调一次
  `client.storage.from().copy()` 并打印异常，XML system-err 定位到
  `SettingsResumableCache.<init>` 里的 `Settings()` 抛 NPE——与本地不同，
  本地 JUnit + runTest + MockEngine 全过（15/15），且本地 kotlinc +
  真 supabase-kt 3.9.0 复现证实 `POST /storage/v1/object/copy` 本身正确。
  本地另用 `-Duser.home` 指向不可写目录复现 prefs 损坏仍全过，排除
  prefs 目录权限问题；NPE 来自 Gradle test worker 环境下的
  multiplatform-settings no-arg 工厂。
- **修复 3（测试）**：copy 单测的测试客户端改配内存 resumable 缓存——
  `install(Storage) { resumable { cache = MemoryResumableCache() } }`；
  copy 路径本来就不碰 resumable 缓存；删掉临时诊断代码。生产代码不动：
  Android 上 `Settings()` 走 SharedPreferences，本来就正常。本地 JUnit
  复核 15/15 通过。另记：`deleteChatMediaObjects` 同样走 `client.storage.from()`，
  目前只有 VM 假仓储测试、没有仓储级 MockEngine 测试，未受影响；以后加时
  同样配内存缓存。

## 单元测试结果（run 50583182472，全绿，共 422 项 0 失败）

| 套件 | 用例 | 结果 |
|---|---|---|
| `ChatRepositoryTest`（仓储，含 B3 新增 7 项：add/removeReaction、search、edit/delete void RPC、forward 解码 Long、copy 端点） | 15 | 15/15 通过 |
| `ConversationViewModelTest`（会话 VM，含 B3 新增 16 项：回应增/删/换/失败回滚、搜索防抖/空白清除、跳转已加载/翻页命中/未命中报错、编辑保留特效前缀/失败、撤回、转发文本/禁转当前/图片复制后转发、Realtime ReactionChanged 刷新） | 27 | 27/27 通过 |
| `ChatListViewModelTest` | 3 | 3/3 通过 |
| `ChatModelsTest` / `ChatMediaTest` | 8 / 7 | 全部通过 |
| 其余模块（auth/home/discover/update/my + Feedback/MyOverview） | 其余 362 项 | 全部通过 |

## APK

- `main-debug.apk`，28,229,390 字节，
  SHA-256 `45e357909edd82074266c08e9042a328db582986202cd869e524b0d6f6e4f813`，
  本地 aapt2 核对：`package='pw.qianzhi.app.native.debug' versionCode='36' versionName='2.0-batch20'`。
  云端产物路径：`~/workspace/tools/cloud-build/apk/main-debug.apk`。

## 未验证（需真机 / 后续批次）

- 回复跳转的真实滚动位置与高亮可见性、长按菜单与转发选择框的真机手感——
  只做了 VM/仓储单测与 UI 接线，未真机验。
- 撤回的 dust 动画未做（B7）；富文本渲染未做（B7）。
- 会话管理（置顶/静音/隐藏/恢复）未做（B4）；群管理未做（B5）；
  弱网/重试硬化未做（B6）；UI 统一未做（B7）。
