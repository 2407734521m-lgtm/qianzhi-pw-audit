# 审计修复第 2 批记录：Chat 按需列 + 轮询降频

- 执行日期：2026-12-20 02:26–02:40 CST
- 基底：`f6c1a47`（第 0 批基线）；合并时 main 已前进到 `49469dd2`（PR #1159，工单 #55 第 5 批）
- 工作区：`~/workspace/qznb-audit-b2`，分支 `feat/audit-b2-chat-polling`
- PR：qznb #1160，合并提交 `cb2f6eed`
- Pages 部署：run 50524216293（Deploy to GitHub Pages，head cb2f6eed）completed / success

## 改了什么（5 个文件，+31 / -9）

| 文件 | 改动 | 前 → 后 |
|---|---|---|
| `src/types/message.ts` | 新增 `MESSAGE_COLUMNS` 常量 | — → 显式 12 列，与 `ChatMessage` Pick 一致 |
| `src/pages/Chat.tsx` | 4 处消息查询改显式列 | `select('*')` → `select(MESSAGE_COLUMNS)`（loadInitial / loadOlder / loadIncremental / refreshMessageById）；分页逻辑不动 |
| `src/App.tsx` | 维护校验轮询 | 5 秒 → 30 秒 |
| `src/App.tsx` | 站点配置刷新（`public_guest_landing`） | 15 秒 → 60 秒 |
| `src/pages/Friends.tsx` | 断线兜底轮询 | 15 秒 → 60 秒，且仅页面可见时跑 |
| `src/pages/Home.tsx` | `member_directory` 参数 | `lim: 100` → `lim: 50`（服务端本就按 `least(lim,50)` 截断，行为不变） |

## 前后对照（请求/轮询变化）

- Chat 首屏消息：仍拉最新 50 条（PAGE_SIZE 不变），但列从 `*` 改为 12 个显式列；当前表正好 12 列，响应体大小不变，改动防将来加列后无声变宽。向上翻页、增量拉取、单条刷新同理。
- 常驻轮询（单标签页，页面可见时）：App 维护校验 12 次/分 → 2 次/分（无 token 时本来就不发请求）；站点配置 4 次/分 → 1 次/分；Friends 兜底 4 次/分 → 1 次/分且后台标签页停跑。合计约 20 次/分 → 约 4 次/分。
- 语义影响：维护权限被收回后最长 30 秒踢出（切回页面立即再验）；定时维护切换、游客会话 epoch 变化最长晚 60 秒生效（切页时重新拉）；Friends 漏掉的 Realtime 事件最长 60 秒后由兜底补上。广播秒级刷新（broadcast-wake）与在线人数（60 秒 presence 心跳）未动。

## 核实后未改的项（不是遗漏）

1. **`love_wall_published()` 首页表白无 limit——误报**。函数体在 `007_love_wall.sql:59` 与 `008_love_wall_profile_hide_name.sql:53` 均有 `limit 100`，服务端已封顶；首页首屏只展示 10 条。想再压小需给 RPC 加可选 `p_limit` 参数（改库），留待后续数据库批。LoveWall 页调同一 RPC，同样受 100 封顶。
2. **Chat 12 秒轮询**：main 上已不存在（第 0 批复核），不用再修。
3. **Chat 15 秒兜底**（`Chat.tsx:1459`）：只在 Realtime 断开且页面可见时跑增量，已是正确形态，不动。
4. **`member_directory` 的 50 人上限**：该 RPC 按 `created_at` 顺序返回、不按作者 id 过滤，班级超 50 人后部分作者名会查不到；真修需加 ids 过滤（改库），已在代码注释里标明，另立批。
5. **Admin 三处 `lim: 200`**（AdminContentManager / AdminReviewCenter / AdminSecurityCenter）：同样被服务端截断到 50，但属于后台页，不在本批范围，未动。

## 检查结果

- `npm run typecheck` 通过；`npm run build` 通过（仅既有 >500KB 分块警告）；`npm run test:unit` 138 文件 / 1661 测试全过；`check:styles`、`check:admin-styles` 均通过。
- PR #1160 CI：`build` 检查 completed / success；`mergeable: true`；与 PR #1159 无文件重叠（#1159 只改 `supabase/functions/report-scheduler/index.ts`）；三方合并，推送的树与本地提交树逐字节一致（`b50184f7`）。
- 未改生产库、无迁移、未动其他批范围。

## 未完成验证

- 带版本号的线上内容核对（`?v=1160` 拉新版分块验 `MESSAGE_COLUMNS` 字面量）未做成：browser.open 读 SPA 空壳无可提取文本而失败，按规则未重试。部署成功的 run 是现有证据；线上交互核对（长会话分页、轮询降频后的实时性）留待云浏览器/真机复核。
