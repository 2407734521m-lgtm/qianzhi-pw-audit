# 模块 5 批 2 测试报告 — 媒体消息（图片 / 语音 / 视频 / 文件）

- 批号：B2
- 版本：`2.0-batch19` / code `35`
- 构建：云端 GitHub Actions run **50578194212**，结论 **success**
- 报告日期：2026-12-20

## 云端构建经过

| 尝试 | 提交 | 结果 | 根因 |
|---|---|---|---|
| 1 | 698b9017 | `:feature:chat:compileDebugKotlin` 失败 | 附件/语音图标（Image/Mic/PhotoCamera/Videocam/AttachFile/Download/Pause）只在 `material-icons-extended`，不在 core；录音计时 `LaunchedEffect` 在 `sendRecordedVoice` 声明之前调用了它（局部 fun 不能前向引用） |
| 2 | b7da74ee | `:feature:chat:compileDebugUnitTestKotlin` 失败 | `ChatListViewModelTest` 缺 `import ChatUploadResult` |
| 3 | 9ba152a5 | chat 单测步骤挂 30 分钟以上（后取消） | 见批 1 报告：ticker 挂起（当时只加了 `close()`，未包 `try/finally`；且另有产品 bug 待修） |
| 4 | a5294146 | chat 单测步骤 12 分钟超时 | 超时与逐个通过日志已加上；日志定位到 `sendText_failureStaysForRetry` 失败后跳过 `close()` 导致收尾挂住（见修复 4） |
| 5 | 0241ff68 | `:feature:chat` 通过；`:core:data` 1 失败 | `sendMedia_uploadFailureStaysForRetry` 假数据 id 不一致 + 过期用例时间炸弹（见修复 5） |
| 6 | ace3bca1 | `:core:data` 1 失败 | 游标断言写错 PostgREST 参数形态（见修复 6） |
| 7 | 83965a15 | **success** | — |

## 修复记录（批 2 构建中发现的问题）

- **修复 4（产品 bug）**：空会话发送成功后，`loadIncremental` 无水位线直接 return，
  真实行不到、Sent 发送箱条目永不消失；且失败的 assert 跳过 `close()` 后
  `runTest` 收尾撞上未取消的 ticker 挂住 CI。修法：无消息时静默首屏重载
  （不闪 spinner、不拍成 Failed）；首屏重载带回已发送行时丢弃对应发送箱条目；
  全部 11 个会话 VM 用例包 `try/finally` 调 `close()`。
- **修复 5（测试假数据）**：`sendMedia_uploadFailureStaysForRetry` 假 insert 回 Ok(7)
  但重载行 id 是 9，发送箱按 realId 匹配留下来是正确行为——把假 insert 改 Ok(9)；
  `init_expiredMessagesAreFiltered` 的过期时间 07:00 在 runner 时钟 03:33 时还没过期——
  改成 2020 年过期。
- **修复 6（测试断言）**：游标断言写 `created_at=lt.`，但 supabase-kt 3.9 发出的
  or 参数是点形态 `created_at.lt."…"`——本地 kotlinc + 真 supabase-kt 3.9.0 +
  MockEngine 复现（`/tmp/m5-sb/`）证实 URL 形态；改成 `created_at.lt.`。

## 单元测试结果（run 50578194212，全绿）

| 套件 | 用例 | 结果 |
|---|---|---|
| `:feature:chat`（列表 3 + 会话 11） | 14 | 14/14 通过 |
| `:core:data`（全部，含 ChatModels/ChatRepository/ChatMedia/Feedback 等） | 30 | 30/30 通过 |
| 其余模块（auth/home/discover/update/my） | 回归套件 | 全部通过（构建成功为证） |

## APK

- `main-debug.apk`，28,163,858 字节，
  SHA-256 `8002f2fb4c7b62c15273ee4f29acebf6c36550ac42191be8f8f3228f6cd886f9`，
  本地 aapt2 核对：`package='pw.qianzhi.app.native.debug' versionCode='35' versionName='2.0-batch19'`。
  云端产物路径：`~/workspace/tools/cloud-build/apk/main-debug.apk`。

## 未验证（需真机 / 后续批次）

- 图片/语音/视频/文件的真实上传与播放（只做了 Storage REST + 标记体的单测与
  UI 接线；未做真实会话上传）。
- 语音 60 秒自动发送、录音权限拒绝分支、视频系统播放器、文件下载——均未真机验。
- 撤回/编辑/转发/搜索/表情回应未做（B3）。
- 群管理未做（B5）；弱网/重试硬化未做（B6）；UI 统一未做（B7）。
