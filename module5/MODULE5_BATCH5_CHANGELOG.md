# 模块 5 批 5 变更记录 — 群组（群信息 / 成员管理 / 建群）

- 批号：B5
- 版本：`2.0-batch22` / code `38`
- 基底：B4 提交 `31c6f123`（测试报告补推；云端构建已绿，run 50584272266）
- 审计依据：`MODULE5_AUDIT.md` §(b)/(c)（群 RPC 与 `conversation_members` 角色模型）+ 网站实查（`Chat.tsx` 群信息面板、`Friends.tsx` 建群弹窗、`src/lib/roles.ts`）
- 状态：代码与测试已写完；云端构建验证待跑。

## 改动文件

### 新增

| 文件 | 内容 |
|---|---|
| `feature/chat/.../GroupViewModel.kt` | `GroupInfoViewModel`（加载群信息、改名、邀人、移除、转让、退群、角色门控、头像签名）与 `CreateGroupViewModel`（加载好友、选人上限 49、建群） |
| `feature/chat/.../GroupScreens.kt` | `GroupInfoScreen`（群头像/名/人数/公开私密/我的身份、解散横幅、改名行、成员列表 + 转让/移除、邀人选择器、退群）与 `CreateGroupScreen`（群名输入、好友多选、创建） |
| `feature/chat/.../GroupViewModelTest.kt` | 群信息与建群 VM 单测（Fake 仓储全接口） |
| `MODULE5_BATCH5_CHANGELOG.md` | 本文件 |
| `MODULE5_BATCH5_TEST_REPORT.md` | 测试报告（构建后更新） |

### 修改

| 文件 | 改动 |
|---|---|
| `core/data/.../ChatModels.kt` | `GroupDetails` 加 `visibility`（公开/私密）与 `dissolvedAt`；新增 `parseGroupRole` / `isGroupAdmin` / `isGroupOwner` / `groupRoleLabel`（网站 roles.ts 单一来源：owner/admin/member，未知按 member；群角色绝不推导站点权限）；新增 `ChatFriend`（`my_friends` 行） |
| `core/data/.../ChatRepository.kt` | 接口 + 实现新增 `createGroup`（RPC `create_group_conversation`，解码 Long 新会话 id；不传 p_visibility，走服务端默认 private）、`addGroupMembers`（RPC `add_group_members`，解码 Int 加入数）、`removeGroupMember` / `leaveGroup` / `renameGroup` / `transferGroupOwnership`（void RPC）、`loadFriends`（RPC `my_friends`，失败返回 null）；`loadGroupDetails` 解析新增 visibility/dissolved_at |
| `core/data/.../ChatRepositoryTest.kt` | 新增 4 项仓储单测：建群解码 Long + 失败 null、加人解码 Int、四个 void 群 RPC 成功/失败 + 端点断言、好友列表解码 + 失败 null |
| `feature/chat/.../ChatHost.kt` | 加 `group/{cid}`（群信息）与 `create-group`（建群）路由；会话页传 `onGroupInfo`；`ChatContainer` 加 `groupInfoViewModel` / `createGroupViewModel` |
| `feature/chat/.../ConversationScreen.kt` | `ConversationScreen` 加 `onGroupInfo` 参数；群聊时点标题进群信息（`ConversationTopBar` 标题可点）；1:1 不变 |
| `feature/chat/.../ChatListScreen.kt` | 标题行加“新建群聊”按钮（`onCreateGroup` 参数） |
| `feature/chat/.../ChatListViewModelTest.kt`、`ConversationViewModelTest.kt` | Fake 仓储补 7 个新接口方法（默认返回） |
| `app/main/.../QianzhiApp.kt` | `AppContainer` 实现 `groupInfoViewModel` / `createGroupViewModel` |
| `app/main/build.gradle.kts` | versionCode 38 / versionName `2.0-batch22` |
| `.github/workflows/android.yml` | debug badging 改 38 / 2.0-batch22 |

## 已完成功能

- 群信息页：群头像/名/人数/公开私密/我的身份（群主/群管理员/群成员）；成员列表（头像、名、@用户名、角色标签）；解散群显示“该群已解散”横幅并隐藏操作按钮。
- 改群名：群主/群管理员可见，1–40 字，保存成功更新标题、失败提示。
- 邀人：群主/群管理员可见“添加成员”，好友列表 = `my_friends` 减去现有成员，多选后调 `add_group_members`，成功刷新成员列表。
- 移除成员：群主可移除除自己与群主外的任何人；群管理员只能移除普通成员；普通成员无此按钮；移除前确认框。
- 转让群主：仅群主可见（每位非自己成员一行“转让”），确认框，成功后刷新（自己变普通成员）。
- 退群：非群主可见“退出群聊”，成功后回列表页；群主只见提示“群主需先转让群主身份才能退出”。
- 建群：列表页“新建群聊”入口；群名输入（40 字上限）+ 好友多选（最多 49 人，超限不再勾选）；校验（空名/零选人不调接口）；成功后直接进新群会话；失败提示。
- 角色口径：与网站 `roles.ts` 一致，`my_role` 未知值一律按普通成员；群管理员身份不带来任何站点权限。

## 数据库 / RPC / Storage / RLS

- 无新增、无修改。复用 RPC `create_group_conversation`（p_visibility 有服务端默认值 private，客户端不传；名字 1–40 字、1–49 位好友、须为已接受好友——服务端校验，失败提示透传为通用失败）、`get_group_conversation_details`（返回新增 visibility/dissolved_at 列，客户端已解析）、`add_group_members`（返回加入数）、`remove_group_member` / `leave_group_conversation` / `rename_group_conversation` / `transfer_group_ownership`（void）、`my_friends`。头像签名复用 `avatars` 桶已有规则（`_128` 小图优先）。

## 影响 Modules 1–4

- 无功能影响。只改聊天模块与版本/badging；`ChatRepository` 接口新增方法，旧调用方不受影响；`GroupDetails` 只加了两个可空字段。

## 已知风险 / 待验证

1. 建群的 uuid[] 参数以 `JsonArray(JsonPrimitive)` 发送——云端仓储单测只断言 URL 与解码，真实服务端对数组参数的接受度需真机建群验证（失败时提示“创建群聊失败”）。
2. 群头像签名沿用 B1 假设的 `avatars` 桶；若群头像实际存在别的桶/路径，群信息页头像回落首字母占位（不影响功能）。
3. 解散群的会话内发送行为（网站是报错并置解散态）属于 B6 弱网/失败分支，未在本批处理。
4. 公开群发现/加入（`list_public_rooms` / `join_public_room`，工单 #55 第 10 批）是网站新功能，不在模块 5 的 11 项范围内，未做。
5. 群语音入口（Chat.tsx 详情面板有“加入群语音”）属于通话，不在模块 5 范围内，未做。

## 下一批任务（B6）

- 失败/重试/离线恢复 + Realtime 生命周期硬化：真实回执偏好接线（替代 B1 的固定 true）、弱网行为、重复点按防抖、空态/错误态、重连增量、频道泄漏检查、Modules 1–4 回归。
