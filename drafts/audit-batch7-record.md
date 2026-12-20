# 审计修复第 7 批记录：P2 安全/数据（C-02 / C-06 / C-07 / C-09 / C-11 / C-12 / C-13）

- 执行日期：2026-12-20 09:13–09:35 CST
- 用户定夺：2026-12-20 09:12 点选“按建议全部修”（C-02 未到期只返元数据、C-06 定向消息仅超管、
  C-07 管理员全站通知聚合 RPC、C-09 问候按公开墙留现状并标注）。
- 工作区：`~/workspace/qznb-audit-b7`，分支 `feat/audit-b7-security-data`，本地提交 `fe4ba46`，
  基底本地 `origin/main` `f61c228`（未 fetch）。
- PR：qznb #1172，API 提交 `f3534039`，CI build success，合并提交 `181747f7`；
  Pages 部署 run 50564992168（head 即合并提交，见下）。
- 迁移：`20261220_audit_batch7_security_data`（文件
  `supabase/migrations/20261220120000_audit_batch7_security_data.sql`），已执行生产库
  class-youth-archive2（`ldypnxxxgscibopgiaso`），生产 schema_migrations 登记
  version `20261220011841`。执行前备份见 `audit-batch7-pre-backup.sql`（策略/函数体/外键原文，
  本批不改动任何数据行）。
- 未动 App.tsx（另一条核查线正在处理第 6 批 PR #1169 站点配置日志的修正 PR #1170，与本批无关）；
  未改 Dock；未拿真同学账号做利用验证；未在生产库建测试数据、发测试消息。

## 动手前只读复核（每项先核实，假阳性不改）

| 项 | 生产实测 | 结论 |
|---|---|---|
| C-02 tc_sel | `tc_sel` 确无 `open_at` 门控；但 `list_time_capsules` / `read_time_capsule` RPC 生产已有（标题未到期返 null、content 只经 read RPC 在 open_at/author/admin 门控下返）；`authenticated` 对 `time_capsules` 的 content/title 列无 SELECT 授权 | 残留口子只有 RLS 策略本身：补 `open_at` 门控；RPC 与列级收紧不重复做 |
| C-06 定向消息 | `admin_send_member_message` 生产已有 `my_role() <> 'super_admin'` 校验（仓库迁移 20261121021500 已应用） | 该函数已修复，不改；残留口子是 `admin_send_notification_campaign`（仍验 admin+super_admin），而“批量给已选成员发通知：仅超管”走的就是它 |
| C-07 nt_sel | `nt_sel` 只限本人；`AdminNotificationCenter` 直查只能看到自己的通知 | 仍成立，新增聚合 RPC |
| C-09 g_sel | `g_sel` 为 `(deleted_at IS NULL)`，全员可读 | 按用户定夺留现状，仅前端标注 |
| C-11 外键 | `admin_broadcasts_created_by_fkey`、`admin_nudges_sent_by_fkey` 均无 ON DELETE 动作；`sent_by` 列 NOT NULL | 仍成立；`sent_by` 需先放开 NOT NULL 才能 SET NULL |
| C-12 游客图片门控 | **假阳性，未改**。`love_wall_posts` 没有 `moderation_status` 列，用 `status` 列，隐藏态为 `status='hidden'`；生产 `guest_api_private.love_wall_media_public_readable` 两分支都已要求 `status='published'`；当时库里仅 2 条 published 帖子，0 条 published 帖子带 love_wall_media | 审计写错列名，实际门控已在 |
| C-13 直删无审计 | `Moderate.tsx` 的 delPost / purgeBoard / purgeCmt 直删后补 `alog()`；`alog()` 失败只 `console.warn` | 仍成立，改走带服务端审计的 RPC + alog 失败可见提示 |

## 改了什么

### 数据库（迁移 `20261220_audit_batch7_security_data`）
- C-02：`tc_sel` 重建，加 `((open_at <= current_date) OR (auth.uid() = author_id) OR (my_role() IN ('admin','super_admin')))` 一组条件；其余三组原文不动。前端已走 RPC（SECURITY DEFINER，不受 RLS 影响），`MeContent` 的本人计数只查本人行，不受影响。
- C-06：`admin_send_notification_campaign` 重建，角色校验后加一段：`p_recipient_ids is not null` 时要求 `super_admin`，否则报 42501；`p_recipient_ids is null` 的全体广播仍允许 admin+super_admin。其余函数体与生产原文一致（仅 `left()` 改为 `pg_catalog.left`）。**行为变化**：普通管理员此后不能再定向发通知，只能全体广播；定向失败会在通知中心页面报错。
- C-07：新增 `admin_list_notifications(p_limit default 200, p_offset default 0)`（SECURITY DEFINER，admin/super_admin，`limit least(p_limit,500)`，按 created_at 倒序）与 `admin_set_notification_read(p_id)`（管理员标记任意通知已读，返回是否命中）；均 `revoke all ... from public` + `grant execute ... to authenticated`。
- C-11：两处外键重建为 `ON DELETE SET NULL`；`admin_nudges.sent_by` 先 `drop not null`（代码中无处依赖其非空，grep 零命中）。
- C-13：新增 `admin_purge_post / admin_purge_comment / admin_purge_board_message`（SECURITY DEFINER，admin/super_admin；先取快照作者/标题，再删行，再写 `admin_audit_logs`，同一事务；不存在返回 false）。帖子删除级联 comments / post_likes / post_impression_polls（均为 ON DELETE CASCADE，生产实测）。

### 前端（5 个文件，+370 / -35）
- `src/components/AdminNotificationCenter.tsx`：`load()` 改走 `admin_list_notifications`；`markAllRead()` 改走 `admin_set_notification_read`；删掉 nt_upd 只限本人的旧注释与“失败的可能是他人名下通知”的旧提示。
- `src/pages/admin/Moderate.tsx`：delPost / purgeBoard / purgeCmt 改走三个 purge RPC；新增 `logAudit()` 包装（`alog()` 返回 false 时 `setMsg` 可见提示），其余 7 处 `alog()` 调用改走它。
- `src/pages/Greetings.tsx`：标题下加一行“公开墙：这里的祝福所有人可见，包括指名发送给某位同学的内容。”（C-09）。
- `src/lib/database.types.ts`：补 5 个新 RPC 的类型条目（按字母序）。
- `supabase/migrations/20261220120000_audit_batch7_security_data.sql`：新增。

## 生产回读验证（迁移执行后）
- `tc_sel` qual 含 `open_at <= CURRENT_DATE` 门控，作者/管理员豁免在。
- `admin_send_notification_campaign` 函数体含 `targeted notification requires super administrator`（position 746）；5 个新函数全部存在。
- 两处外键均为 `ON DELETE SET NULL`；`admin_nudges.sent_by` 已为 nullable。
- 迁移登记：version `20261220011841`，name `20261220_audit_batch7_security_data`。

## 检查与上线
- `typecheck` 通过；`build` 通过（20.69s，仅既有分块过大警告）；`check:styles`、`check:admin-styles` 通过；`test:unit` 139 文件 / 1662 测试全过。
- 推送走 Git Data API：4 个改动文件的 live blob 与基底 `f61c228` 逐字节一致、无重叠（PR #1170 只改 App.tsx，本批未碰）；新迁移文件在 live main 上不存在；5 个文件 blob SHA 与本地 `git hash-object` 一致；提交父提交即合并时 live main HEAD `2599438b`。
- PR #1172 CI build success，`mergeable: true`，已合并（`181747f7`）。
- Pages 部署 run 50564992168 completed / success（head 即合并提交 `181747f7`）；音乐站部署 run 50564992181 同样 success。

## 未改与未完成验证
- 未改：C-12（假阳性）、`admin_send_member_message`（已是仅超管）、`admin_send_notification_to_segment`
  （无前端调用、审计未点名，未动；其 admin+super_admin 口径留现状）。
- 线上交互核对（管理员通知中心是否看到全站通知、普通管理员定向发送是否报 42501、彻底删除后审计日志是否有记录、问候页标注是否显示、胶囊未到期直查是否被拦）需云浏览器/真机复核；部署成功的 run 是现有证据。`browser.open` 读 SPA 空壳无可提取文本（第 2 批已试过），未重试。
- 上线后直连 API 复核：迁移回读已做（上文）；前端上线后的只读复核待部署 success 后补。

## 回滚
- 策略/函数/外键：按 `audit-batch7-pre-backup.sql` 重建原文；新函数 `drop function if exists`。
- 前端：恢复本批 4 个文件的上一版本（PR #1172 的父提交即 live main `2599438b`）。
