# 审计修复第 3 批记录：转发禁言门控、维护订阅确认过滤、问答覆盖限制

> **更正（2026-12-20 09:05，GPT 第一轮独立复核 + 栀只读再核）：**
> C-05 原描述“攻击者可自选 token 直插 + 调公开确认 RPC 自行确认，全程不用收确认邮件”**未证实，撤销**。生产核实：anon/authenticated 对 maintenance_notify_emails 的 INSERT 只有 email 一列，token 列无 INSERT 权限且 NOT NULL 无默认值，表上唯一触发器只做限速不生成 token；token 由 submit_maintenance_subscription 服务端 gen_random_uuid() 生成。本批收紧 mne_ins 仍是有效的纵深防御，但不是已证实的漏洞修复。详见 audit-batch2-3-rereview-20261220.md。
> 新增待核查：maintenance-subscribe Edge Function 是否把访客 cf-connecting-ip 转发给 PostgREST（限速触发器按该头分组；过去 24 小时限速记录 0 条）；maintenance-subscribe 源码不在 qznb/main（main HEAD 925e1dc9 全树 0 命中），列入第 9 批漂移清单。
> C-08 补充：couple_quiz_submit 无归属检查，anon/authenticated 均可调，知道 UUID 可改写 in_progress 会话；本批只保证已完成不可覆盖，不等于防篡改，完整归属保护需另立项。

- 执行日期：2026-12-20 02:36–02:52 CST
- 基底：`f6c1a47`（第 0 批基线）；合并时 live main 为 `cb2f6eed`（PR #1160）
- 工作区：`~/workspace/qznb-audit-b3`，分支 `feat/audit-b3-security`
- PR：qznb #1162，合并提交 `f61c2289`
- Pages 部署：run 50526047371（Deploy to GitHub Pages）completed / success
- 生产迁移（class-youth-archive2，`apply_migration`）：`20261220_forward_chat_mute_guard`、`20261220_maintenance_notify_insert_admin_only`、`20261220_couple_quiz_completed_immutable`（迁移记录 213 → 216 条）

## 动手前只读复核的结果（与审计底稿的出入）

1. **C-04 仍成立**：生产 `forward_chat_message` 函数体内无 `member_moderation_allows`（position 0）；`edit_chat_message` 已有同款校验（position 437），不用改。
2. **C-05 在 main 上已大半修好，不是底稿写的旧状**：wo55 第 1 批（qznb PR #1134，2026-12-19 22:40）已落地——`maintenance-notify` 仓库代码已是只发已确认未退订行（wo55-411，`.not('confirmed_at','is',null).is('unsubscribed_at',null)`），前端订阅入口已改走 `maintenance-subscribe` Edge Function（调 `submit_maintenance_subscription` RPC，服务端生成 token 并经 email-dispatch 发确认邮件），确认/退订落地页与 RPC 俱全。两个 Edge Function 均实测在线（`maintenance-subscribe` GET 回 405，`maintenance-notify` GET 回 401 网关验签）。`maintenance_notify_emails` 表当前 **0 行**，没有任何未确认登记受影响。
   - **残留口子（本批补上，纵深防御）**：`mne_ins` 仍是 `for insert to anon, authenticated with check (true)`。本批把直插收紧为仅管理员。~~原记录此处称“攻击者可自选 token 直插 + 调公开确认 RPC 自行确认”——2026-12-20 复核已证伪该路径（见文件头更正）：anon/authenticated 只有 email 列 INSERT 权，token 列 NOT NULL 无默认值、无生成触发器，直接插无法完成。~~
3. **C-08 仍成立**：生产 `couple_quiz_submit` 的 upsert 条件是 `where status <> 'completed' or excluded.status = 'completed'`。另发现一处漂移：仓库 `20261205213000_couple_quiz.sql` 里的函数体根本没有 where 子句，生产的 where 子句是生产专属迁移 `couple_quiz_no_downgrade`（20261205131841，不在仓库）加的；本批新迁移以生产函数体为准，只改这一行。

## 改了什么

| 位置 | 改动 |
|---|---|
| `supabase/migrations/20261220030000_forward_chat_message_mute_guard.sql`（新） | `forward_chat_message` 鉴权后加禁言校验，与 `edit_chat_message` 同款文案与 42501；函数体其余部分与 `20261117110000_chat_message_forwarding.sql` 一字不差 |
| `supabase/migrations/20261220030100_maintenance_notify_insert_admin_only.sql`（新） | `mne_ins` 改为 `for insert to authenticated with check (my_role() = any (array['admin','super_admin']))`，收回 anon 插入 |
| `supabase/migrations/20261220030200_couple_quiz_completed_immutable.sql`（新） | `couple_quiz_submit` 的 upsert 条件删掉 `or excluded.status = 'completed'`，只剩 `where status <> 'completed'` |
| `src/App.tsx`（1 行文案） | 维护页订阅提示写清确认语义：“登记后请去邮箱点确认链接，确认后网站恢复时我们会发邮件通知你。” |
| `maintenance-notify` | 未改：已是过滤版（wo55-411），无需重部署 |
| love 站（xiaochen-quiz） | 未改代码，见下条分析 |

## 未改 love 站代码的原因（已核查契约）

- love 站提交是 fire-and-forget：`saveProgress` 每题发 `in_progress`，`submitQuiz` 进契合度页发一次 `completed`，由 `state.submitted` 守卫只发一次；重复提交本就无副作用，改后重复提交变静默 no-op，前端不受影响。
- 同一浏览器内重答（走完情书页后 `journeyNav` 回到题目重答）现在只在本地重放，后台保留第一次的完成记录——这正是“已完成不可覆盖”的语义；重新加载页面后点开始本来就会换新会话 id（`resetSessionId` + `START_QUIZ`），新尝试仍可正常记录。
- 因此按底稿选项 (b) 只改数据库，不动 love 站。

## 验证结果（只读回读，未做利用/实发验证）

- `forward_chat_message`：生产函数体内 `member_moderation_allows` position 1138，报错文案 position 1197，均为新增；其余校验未动。
- `mne_ins`：回读为 `roles={authenticated}`，`with_check=(my_role() = ANY (ARRAY['admin'::text, 'super_admin'::text]))`，anon 已无插入权。
- `couple_quiz_submit`：`or excluded.status` position 0（已删），where 子句回读为 `where public.couple_quiz_sessions.status <> 'completed';`。
- 前端流程不受影响的核查：qznb 全仓已无直接插 `maintenance_notify_emails` 的代码（只剩 select/count）；`submit_maintenance_subscription` 是 SECURITY DEFINER，`maintenance-subscribe` / `maintenance-notify-single` 用 service_role，均不受 RLS 收紧影响。
- 检查：`typecheck` 通过；`build` 通过（仅既有 >500KB 分块警告）；`test:unit` 138 文件 / 1661 测试全过；PR #1162 CI `build` success，`mergeable: true`。
- 合并方式：App.tsx 经 `git merge-file` 三方合并（基底 f6c1a47、live main cb2f6eed），0 冲突，同时保留第 2 批轮询降频（validate 30s、refreshSiteConfig 60s）与本批文案；推送走 Git Data API，4 个文件 blob SHA 与本地逐字节一致。
- 未做的验证（按任务要求只用只读方式验证，未伪造会话）：未拿真实被禁言账号调转发验证 42501；未发测试恢复邮件（表是空的，也无收件人可发）；未在生产库建测试问答会话验证覆盖被拒。

## 公告文案（未发出，请用户定夺后自行发）

> **关于维护恢复通知：请确认你的邮箱**
>
> 从今天起，网站维护结束后的恢复通知，只会发给已确认邮箱的订阅者。登记邮箱后，请去邮箱里点确认链接，确认后恢复时才会收到通知；没点确认的登记不会收到邮件。
>
> 这次改动不影响任何已有订阅——登记表目前是空的，还没有人因此收不到通知。以后在维护页登记时，页面上也会写明要先点确认链接。

## 回滚方案

- `forward_chat_message` / `couple_quiz_submit`：用上一版函数体 `CREATE OR REPLACE` 回滚（原函数体分别见 `20261117110000_chat_message_forwarding.sql` 与生产 `couple_quiz_no_downgrade` 的版本）。
- `mne_ins`：恢复 `for insert to anon, authenticated with check (true)`。
- Edge Function 未动，无需回滚部署；App.tsx 文案随常规回滚。

## 遗留与注意

- `couple_quiz_no_downgrade` 仍是生产专属迁移、仓库无记录（C-10 漂移的又一例，留待第 9 批补档）。
- C-08 残余风险（2026-12-20 复核新增）：couple_quiz_submit 无归属检查，知道 UUID 可改写 in_progress 会话甚至抢先提交 completed；完整归属保护需用户定夺后另立项，不是第 3 批范围。
- C-05 限速 IP 转发疑点与 maintenance-subscribe 源码缺失（2026-12-20 复核新增）：见文件头更正，列入第 9 批漂移清单核查。
- C-05 的“现有未确认登记收不到通知”风险本次实际为零（表 0 行）；公告文案仍按任务要求备好。
- 推送时 live main 的 music 部署也在跑（run 50526047341 in_progress），与本批无关。
