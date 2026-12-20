# 模块 5 批 1 测试报告 — 会话列表 + 1:1 私聊核心

- 批号：B1
- 版本：`2.0-batch18` / code `34`（后被 B2 覆盖为 code 35；B1 代码以 0dd446c8 为准）
- 构建：云端 GitHub Actions run **50578194212**，结论 **success**（B1+B2 合并验证，见批 2 报告）
- 报告日期：2026-12-20

## 云端构建经过（B1 单独跑的三次失败 + 根因）

| 尝试 | 提交 | 结果 | 根因 |
|---|---|---|---|
| 1 | db5b55a4 | `:core:data:compileDebugKotlin` 失败 | `contentOrNull` 扩展属性缺 import；`:core:data` 未依赖 `supabase-realtime` |
| 2 | bc3df0bd | `:core:data:compileDebugKotlin` 失败 | supabase-kt 3.9 的 `subscribe()` 是 suspend、无回调形式；`removeChannel()` 也是 suspend |
| 3 | 0dd446c8 | chat 单测步骤挂 30 分钟以上（后取消） | 兜底 ticker 无限循环 + `runTest` 收尾 `advanceUntilIdle`（见下） |

三次失败的完整日志见 `~/workspace/tools/cloud-build/fail-log.txt`（每次运行覆盖）。

### 挂起根因（已修，详见批 2 修复 4）

`ConversationViewModel` 的 15 秒兜底 ticker 是 `while (true) { delay(15_000); … }`。
`runTest` 收尾会 `advanceUntilIdle`，未取消的 ticker 永远有下一个待办，
测试任务永远不结束。本地 kotlinc 复现（`/tmp/m5-repro/`）证实：
无 `close()` 时收尾挂住（栈顶 `advanceUntilIdleOr`），有 `close()` 时正常返回。
修法：`ConversationViewModel.close()` 停 ticker/状态收集/事件收集，
测试体返回前调 `close()`（后又包进 `try/finally`，见批 2 修复 4）。

另：B1 构建中还发现一个产品 bug（空会话发送后发送箱永不消失），
修在批 2 修复 4（`loadIncremental` 无消息时静默首屏重载）。

## 单元测试结果（run 50578194212，全绿）

| 套件 | 用例 | 结果 |
|---|---|---|
| `:feature:chat` ChatListViewModelTest | 3（加载+过滤/失败/游客不调仓储） | 3/3 通过 |
| `:feature:chat` ConversationViewModelTest | 11（首屏/发送成功/发送失败重试/Realtime 合并与忽略/过期过滤/加载更早×2/媒体×3） | 11/11 通过 |
| `:core:data` ChatModelsTest | 模型纯函数（媒体解析、预览、排序、合并去重、过期、截断、文件大小） | 通过 |
| `:core:data` ChatRepositoryTest | 列表合并/部分失败、分页游标参数、发送、已读 | 通过 |
| 其余模块（auth/home/discover/update/my/data） | 回归套件 | 全部通过（构建成功为证） |

## APK

- 与 B2 同一构建产物：`main-debug.apk`，28,163,858 字节，
  SHA-256 `8002f2fb4c7b62c15273ee4f29acebf6c36550ac42191be8f8f3228f6cd886f9`，
  本地 aapt2 核对：`package='pw.qianzhi.app.native.debug' versionCode='35' versionName='2.0-batch19'`
  （B1 的 code 34 已被 B2 的 code 35 覆盖；B1 单独的 code 34 包未保留）。

## 未验证（需真机 / 后续批次）

- Realtime 真实连接（云端单测只覆盖假频道）；首屏/发送/已读的真实会话验证。
- 群聊行只显示，未做群管理（B5）。
- 媒体只显示摘要文本（B2 已补）。
- 表情回应只取数未渲染、长按菜单/搜索/转发未做（B3）。
- 已读回执偏好未接线（B1 固定 `sendReceipt=true`，服务端 AND 兜底；B6 接线）。
