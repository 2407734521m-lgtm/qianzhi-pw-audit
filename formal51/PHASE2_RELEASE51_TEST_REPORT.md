# 第二阶段正式版构建/测试报告 — 2.0-batch35 / code 51（已完成）

- 版本：`2.0-batch35` / code `51`；升版提交 `5813d51d426ed449f9855ed0c234ca1504fa99b1`（基底 `89af6951`）；修复提交 `692e9c7d8b147bd46209a0b103c74d1ec5dc4df2`（只加 1 处 Manifest 声明）
- Debug 构建（同升版 HEAD，push 触发）：run `51866990277`，**success**
- Release 构建（第一次）：run `51866995794`（workflow_dispatch，HEAD `5813d51d`），**failure**——死在 `:app:main:lintVitalRelease`，assembleRelease 未执行，无 APK 产物
- Release 构建（修复后重跑）：run `51869251673`（workflow_dispatch，HEAD `692e9c7d`），**success**——`lintVitalRelease` 通过，8 组单测全部 BUILD SUCCESSFUL，badging 与签名指纹门控通过，正式 APK 7,796,196 字节，SHA-256 `e2d7a6c56597a6a99c52da27270170cb63582c59e8485d126bde16a167be2592`

## Release 构建步骤（第一次失败）

- keystore 解码证书门控通过（SHA256 `5D:F0:32:E8:00:92:11:01:F7:FA:54:2A:EF:20:FE:9A:C7:04:B5:C1:27:6C:06:ED:65:50:97:5A:2D:85:F2:7F`，与正式密钥一致）
- 单测：auth / home / discover / update / my / admin / data / supabase 八组任务全部 BUILD SUCCESSFUL（Release 任务不跑 `:feature:chat` 单测；聊天单测由同 HEAD 的 Debug 构建覆盖，见下）
- `lintVitalRelease` **FAILED**——唯一错误：`Missing dataSync foregroundServiceType in the AndroidManifest.xml [SpecifyForegroundServiceType from androidx.work]`，指向 `DownloadWorker.kt:143`（`FOREGROUND_SERVICE_TYPE_DATA_SYNC`）
- `assembleRelease` 未执行；badging 校验与 apksigner 指纹门控未跑到；产物 artifact `qznb-batch2-my-release` 不存在

## Release 构建步骤（修复后重跑，run 51869251673，success）

- keystore 解码证书门控通过（SHA256 `5D:F0:32:E8:00:92:11:01:F7:FA:54:2A:EF:20:FE:9A:C7:04:B5:C1:27:6C:06:ED:65:50:97:5A:2D:85:F2:7F`，与正式密钥一致）
- 单测：auth / home / discover / update / my / admin / data / supabase 八组任务全部 BUILD SUCCESSFUL（Release 任务不跑 `:feature:chat` 单测；聊天单测由同 HEAD 的 Debug 构建覆盖，见下）
- `lintVitalRelease` **通过**（修复后唯一变化：Manifest 补了 `SystemForegroundService` 的 `dataSync` 声明）
- `assembleRelease` 完成；`Dump APK badging` 与 `Verify release signing certificate fingerprint` 两步均 success；产物 artifact `qznb-batch2-my-release`（7,149,856 字节）
- 正式 APK 本地核对：7,796,196 字节，SHA-256 `e2d7a6c5…2592`；AXML 解析 package `pw.qianzhi.app.native`、versionCode `51`、versionName `2.0-batch35`

## 测试计数（Debug run 51866990277 上传的 test XML，逐文件计数）

**848 项，0 失败，0 错误，0 跳过（53 个 XML 文件）。**

与第二阶段最终版同一口径（run 50672176564 也是 848/848），升版未破坏任何测试。分套件计数（XML 文件名 → 项数）：

| 套件 | 项数 |
|---|---|
| Batch11Test | 12 |
| Batch4SystemTest | 34 |
| BoardLogicTest | 4 |
| BoardRepositoryTest | 7 |
| ChatMediaTest | 7 |
| ChatModelsTest | 13 |
| ChatRepositoryTest | 26 |
| DiscoverRepositoryTest | 20 |
| FeedbackRepositoryTest | 2 |
| GamifyModelsTest | 10 |
| GamifyRepositoryTest | 8 |
| MemberProfileLogicTest | 6 |
| MemberProfileRepositoryTest | 17 |
| MyOverviewFailureTest | 5 |
| NotificationLogicTest | 7 |
| NotificationRepositoryTest | 6 |
| SearchRepositoryTest | 5 |
| SiteConfigRepositoryTest | 9 |
| TopicLogicTest | 5 |
| PasskeyApiTest | 9 |
| PasskeySupportTest | 3 |
| Batch10AdminTest | 29 |
| Batch11AdminTest | 10 |
| Batch9AdminTest | 34 |
| AuthValidationTest | 10 |
| LoginViewModelPasskeyTest | 3 |
| MaintenanceValidationTest | 3 |
| ChatListViewModelTest | 13 |
| ChatRichTextTest | 9 |
| ChatVideoSourceTest | 1 |
| ConversationViewModelTest | 41 |
| GroupViewModelTest | 15 |
| NotificationCenterViewModelTest | 12 |
| Phase3IntegrationTest | 10 |
| ScatterBurstTest | 5 |
| Batch6DiscoverTest | 41 |
| DiscoverModuleTest | 40 |
| Batch2HomeModuleTest | 2 |
| HomeModuleTest | 21 |
| AuthJsonNullTest | 5 |
| Batch4MyModuleTest | 4 |
| Batch5MyModuleTest | 14 |
| Batch7ModuleTest | 37 |
| ContentModuleTest | 28 |
| GrowthModuleTest | 29 |
| MemberProfileViewModelTest | 15 |
| MyListsModuleTest | 27 |
| MyModuleTest | 25 |
| PrivacyModuleTest | 42 |
| ProfileEditModuleTest | 36 |
| SignedUrlRefreshTest | 5 |
| UiPolishModuleTest | 23 |
| UpdateModuleTest | 44 |

## 根因（与升版无关）

`DownloadWorker`（第二阶段批 4，`PHASE2_BATCH4_CHANGELOG.md:48`）用前台服务 dataSync 保活下载，`createForegroundInfo()` 在 API 29+ 传 `FOREGROUND_SERVICE_TYPE_DATA_SYNC`，但 `AndroidManifest.xml` 只声明了 `FOREGROUND_SERVICE_DATA_SYNC` 权限、没有声明对应 `<service>` 的 `foregroundServiceType`。lint `SpecifyForegroundServiceType` 只在 Release 构建的 lintVitalRelease 上是硬错；Debug 构建不跑它，所以 848 项测试全过也发现不了；上一次 Release 构建（41 版，2026-12-20）时这个 Worker 还不存在。

修法已执行：Manifest 加 1 处 `SystemForegroundService` 的 `dataSync` 声明（提交 `692e9c7d`），与 `MusicPlaybackService` 的 `mediaPlayback` 声明同款写法；重跑 Release run `51869251673` success。

计数说明：修复提交只改了 `AndroidManifest.xml`（无 Kotlin 代码改动），且 workflow 的 push 路径过滤（`**.kt` / `**.kts` / `gradle/**` / workflow 文件）不含 Manifest，故修复提交没有触发新的 push Debug 构建；848/848 的计数仍以同代码基底的 Debug run `51866990277` 为准，Release 任务内的 8 组单测在重跑时也全部通过。

## 已做 / 待验证

- 正式 APK 已核对（AXML 解析、SHA-256），已托管到 qznb `/releases/51/`（提交 `8bfba6a0`），Pages 部署 run `51871904650` success，线上回下载 SHA 一致
- 未通过管理后台发布（主代理浏览器步骤，须用户输二级 PIN）；未合并 PR #1
- 真机验收仍待用户：手机上弹窗更新到 2.0-batch35 后，核对安装器显示 2.0-batch35、设置页读 2.0-batch35（51）、更新提示不再弹出
