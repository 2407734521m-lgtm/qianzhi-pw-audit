# 模块 5 批 4 测试报告 — 会话管理（置顶 / 免打扰 / 隐藏 / 恢复）

- 批号：B4
- 版本：`2.0-batch21` / code `37`
- 构建：云端 GitHub Actions run **50584272266**，结论 **success**（一次通过）
- 报告日期：2026-12-20

## 云端构建经过

| 尝试 | 提交 | 结果 | 根因 |
|---|---|---|---|
| 1 | 00848f5e | **success** | — |

## 单元测试结果（run 50584272266，全绿，共 433 项 0 失败）

| 套件 | 用例 | 结果 |
|---|---|---|
| `ChatRepositoryTest`（仓储，含 B4 新增 4 项：pin/mute void RPC 成功/失败、hide/unhide 双 RPC、隐藏列表解码 + 失败返回 null） | 19 | 19/19 通过 |
| `ChatListViewModelTest`（列表 VM，含 B4 新增 7 项：置顶乐观+重排+取消、置顶失败回滚、免打扰乐观、隐藏 5 秒窗内不调 RPC/窗满调 RPC、撤销取消并重载、隐藏列表加载+恢复、恢复失败报错） | 10 | 10/10 通过 |
| `ConversationViewModelTest` | 27 | 27/27 通过 |
| `ChatModelsTest` / `ChatMediaTest` | 8 / 7 | 全部通过 |
| 其余模块（auth/home/discover/update/my + Feedback/MyOverview） | 其余 362 项 | 全部通过 |

## APK

- `main-debug.apk`，28,262,158 字节，
  SHA-256 `e18f1a938ed3dee0721ab4a378464a469ee6a38b662e11afb1d75b70cb83cdce`，
  本地 aapt2 核对：`package='pw.qianzhi.app.native.debug' versionCode='37' versionName='2.0-batch21'`。
  云端产物路径：`~/workspace/tools/cloud-build/apk/main-debug.apk`。

## 未验证（需真机 / 后续批次）

- 左滑/右滑隐藏的手感与行消失动画、长按菜单、撤销条 5 秒窗口——
  只做了 VM/仓储单测与 UI 接线，未真机验。
- 连续隐藏两条时第一条 RPC 为 fire-and-forget（失败不提示，下次刷新重现），未真机验。
- 群管理未做（B5）；弱网/重试硬化未做（B6）；UI 统一未做（B7）。
