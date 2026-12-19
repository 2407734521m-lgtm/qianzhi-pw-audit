# C 线审计报告：安全与数据完整性

- 审计线：C 线（安全与数据完整性）
- 审计时间：2026-12-20 01:46–02:05（Asia/Shanghai）
- 审计方式：只读。仓库静态分析 + 生产库只读查询（`information_schema` / `pg_policies` / `pg_proc` / `pg_tables` / `storage` / 只读计数）。未改代码、未删文件、未跑迁移、未写生产库、未伪造会话、未验证登录绕过、未执行任何漏洞利用。
- 生产库：`class-youth-archive2`（project ref `ldypnxxxgscibopgiaso`）。旧库 `class-youth-archive` 未用作目标。
- 仓库基线：`~/workspace/qznb`（128 个迁移文件，最新 `20261121100000`）、`~/workspace/qznb-admin`、`supabase/functions`（9 个）。
- 已读已知结论：`AUDIT_PHASE_1~4.md`、`scripts/check-admin-security.mjs`、`audit-phase4-work/admin-comms-security-audit.md`（88 项）。本报告不重复已知结论，只在生产实测复核仍存在时标注“复核仍在”。
- 报告不含任何密钥、Token、密码。

## 总览

| 级别 | 数量 | 说明 |
| --- | --- | --- |
| P0 | 1 | 任意注册成员可自升 super_admin（完整利用链已在生产元数据上逐环节证实，未执行利用） |
| P1 | 8 | 时光胶囊未到期内容可读、自我介绍视频自审通过、禁言可经转发绕过、维护订阅邮件可被滥用、定向消息超管限定只在前端、通知管理员视图受限、情侣问答可被匿名覆盖、定向问候全员可读 |
| P2 | 11 | 仓库与生产漂移、删号可能被外键阻塞、游客图片门控缺失、审计缺口等 |
| P3 | 10 | 匿名分析接口可刷量、触发器外小口径问题、已证实关闭的历史疑点 |

**最重要的一句：P0 必须立即修。** 生产库上 `profiles` 表对 `authenticated` 的 UPDATE 授权已漂移出仓库设计（仓库只授 8 列自助列 + `phone`，生产实测 18 列全授，含 `role`），且 `profiles` 表上没有任何触发器、`p_upd` 策略不限制列。任意成员一次直接 API 调用即可把自己改成 `super_admin`，再经 `admin_set_secondary_password` + `admin_verify_secondary_password`（只认原始 `role`，不认 PIN 门控后的 `my_role()`）拿到完整超管身份。此后删号、改角色、发版、群发邮件、改全站设置全部畅通。修复不需要改产品逻辑：生产库收回多余列授权 + 回归断言即可。

---

## P0

### C-01（P0）：任意成员可把自己改成 super_admin，再自设二级密码获得完整超管权

**位置：**

- 生产 `public.profiles` 表授权 + RLS 策略 `p_upd`（`pg_policies` 实测）
- `supabase/migrations/001_init.sql:63-67`（仓库设计原文，与生产现状矛盾）
- `public.admin_login_is_admin()`、`public.admin_set_secondary_password(p_pin)`、`public.admin_verify_secondary_password(p_pin)`（生产 `pg_get_functiondef` 实测）

**证据（全部为生产库只读查询结果，2026-12-20）：**

1. `information_schema.column_privileges`：`authenticated` 对 `profiles` 拥有 UPDATE 权限的列共 18 列，即全表所有列：`id, username, role, joined, display_name, age, personality, signature, bio, hobbies, avatar_path, theme, created_at, real_name, intro_video_path, intro_video_status, phone, profile_title`。其中含 `role`、`joined`、`id`、`created_at`、`intro_video_status`。
2. `information_schema.table_privileges`：`authenticated` 对 `profiles` 表拥有表级 UPDATE 权限。
3. `pg_policies` 的 `p_upd`：`USING (id = auth.uid()) WITH CHECK (id = auth.uid())`，**不限制列**。RLS 不做列级限制，任何列只要在授权内都可改。
4. `information_schema.triggers`：`profiles` 表上**没有任何触发器**，无任何守卫可拦 role 变更。
5. `admin_login_is_admin()` 定义（生产实测）：`select p.role in ('admin','super_admin') from public.profiles p where p.id = auth.uid()`——读的是**原始 `role` 列**，不走 PIN 门控后的 `my_role()`。
6. `admin_set_secondary_password` / `admin_verify_secondary_password` 定义（生产实测）：准入条件只有 `admin_login_is_admin()` 为真 + PIN 格式 + 会话存在；设 PIN 用 `bcrypt(cost 12)`，验 PIN 5 次失败锁 15 分钟、成功后写 8 小时有效期的 `private.admin_secondary_verified_sessions`。攻击者第一次设 PIN 时无冲突行，`on conflict do nothing` 不影响首次写入。
7. `my_role()` 定义（生产实测）：无已验证 PIN 会话时把 `admin/super_admin` 降级读作 `member`；有已验证会话后返回真实 `super_admin`。即攻击者完成第 6 步后，`my_role()` 即为 `super_admin`，全部管理 RPC 与 RLS 管理策略全部放行。
8. 仓库设计原文（`001_init.sql:63-67`，注释写明“role / joined / username 不在可更新列中，普通用户无法自行提权”）：先 `revoke all … from anon, authenticated`，再只授 `grant update (display_name, age, personality, signature, bio, hobbies, avatar_path, theme)`。生产现状与此直接矛盾。
9. 漂移来源线索：生产 `supabase_migrations.schema_migrations` 中存在名为 `20261219_profiles_authenticated_update_grant` 与 `profiles_authenticated_update_grant` 的已应用迁移，仓库 `supabase/migrations/` 中**没有任何 2026-12 月的迁移文件**（最新为 `20261121100000`）。即生产上有人（或某次发布）单独给 `authenticated` 授了 `profiles` 的 UPDATE 权限，且未回仓。
10. 现状快照（只读计数，不含身份信息）：`profiles` 按 `role` 分组共 10 行，其中 `super_admin` 2 行、`member` 8 行、无 `admin` 行。请用户核对 2 个 super_admin 是否为已知两人。`profiles` 表无 `updated_at` 列，直接改 `role` 不留任何审计行，**事后无法从库里判断是否已被利用过**。

**利用链（已逐环节用生产元数据证实，未执行）：**

1. 任意已注册成员直接调 PostgREST：`PATCH /rest/v1/profiles?id=eq.<自己的 id>`，body `{"role":"super_admin"}`。RLS `p_upd` 通过（`id = auth.uid()`），列授权通过，无触发器拦截，成功。
2. 调 `admin_set_secondary_password` 自设一个 6 位 PIN（`admin_login_is_admin()` 读原始 `role` 已为真）。
3. 调 `admin_verify_secondary_password` 验证该 PIN，写入 8 小时已验证会话。
4. 此后 `my_role()` 返回 `super_admin`：删号、改角色、发布 App 版本、群发邮件、读写 `site_settings`、审批、查看全员资料全部畅通。

**影响范围：** 全站最高权限。全部 10 个账号中任何 1 个普通成员账号被盗或恶意使用都可升级为超管；且因无审计行，无法事后排查是否已发生。

**建议处理（按顺序，分两步走，零产品改动）：**

1. 立即（生产库，需用户点头后执行；本线未动手）：
   - 收回表级授权：`revoke update on public.profiles from authenticated;` 再按仓库设计重新只授 9 列：`grant update (display_name, age, personality, signature, bio, hobbies, avatar_path, theme, phone) on public.profiles to authenticated;`
   - 之后用 `information_schema.column_privileges` 回读验证：`role/joined/id/created_at/intro_video_status/username` 不在其中。
   - 把 `20261219_profiles_authenticated_update_grant` 这次生产变更记入仓库（补迁移文件或写入漂移说明），否则下次同步又会丢。
2. 纵深防御（随后做，不改产品行为）：
   - 在 `profiles` 表加 `BEFORE UPDATE` 触发器：非超管会话不得变更 `role/joined`（与 `guard_post_moderation_columns` 同款写法；注意触发器内用 `my_role()` 判管理员时，超管自身的 PIN 未验证态会被读作 `member`，管理员改角色统一走 `set_role` / `admin_execute_sensitive_action` RPC，本就不应直写表，因此触发器可直接拒绝一切直写 `role` 变更）。
   - 在 `scripts/check-admin-security.mjs`（或新增 `scripts/check-profile-grants.mjs`）加回归断言：`authenticated` 对 `profiles.role/joined/id/created_at/intro_video_status` 无 UPDATE 权限；CI 常驻。
   - 不要改 `admin_login_is_admin()` 去调 `my_role()`：PIN 的设/验流程必须在无 PIN 会话时就能判断“是不是管理员账号”，改成 `my_role()` 会造成死锁（验 PIN 需要管理员身份，`my_role()` 无 PIN 时降级为 member）。该函数的原始 `role` 读取是设计使然，风险根源在授权，不在它。
   - 修复后请用户核对 2 个 super_admin 身份；如 PostgREST/网关还保留请求日志，可按 `PATCH /rest/v1/profiles` + `role` 字段检索历史调用。

---

## P1

### C-02（P1）：时光胶囊未到期内容可被任何成员直接读到（第 3 阶段 S1，生产复核仍在）

**位置：** 生产 `time_capsules` 策略 `tc_sel`（`pg_policies` 实测，2026-12-20）。

**证据：** `tc_sel`（roles `public`）：`((is_public = true) OR (auth.uid() = author_id) OR (my_role() in ('admin','super_admin'))) AND (hidden_at IS NULL OR 本人/管理员) AND (deleted_at IS NULL OR 本人/管理员)`。**无任何 `open_at` 门控。** 未开启的公开胶囊，任何成员经直连 API 均可读到完整标题与内容；“未到期绝不露”只靠前端隐藏。注：`anon` 对 `time_capsules` 表无 SELECT 表授权，故匿名访客打不到此口，但全部登录成员都打得到。

**影响：** 私密内容（未到期胶囊）在成员间无保密性。

**建议处理：** 沿用第 3 阶段定好的修法（本次未动手）：新增 RPC，未开启时只返 `id/作者/open_at` 元数据，不返标题内容；RLS 加 `open_at` 门控。注意简单加门控会把未开启胶囊整行藏掉、锁信封 UI 消失，需前后端契约一起改，等用户定夺。

### C-03（P1）：成员可把自己的自我介绍视频状态改成已通过，绕过视频审核

**位置：** 生产 `profiles.intro_video_status` 列授权（与 C-01 同根）+ `public.member_video(uid)` + 存储策略 `videos_sel`。

**证据：** `authenticated` 对 `intro_video_status` 有 UPDATE 权限且 `p_upd` 不限列、无触发器（同 C-01 证据 1–4）。`member_video()` 定义（生产实测）：返回 `intro_video_path/intro_video_status`，条件为本人或（`is_member()` 且 `status='approved'`）。`videos_sel`（生产实测）：本人、管理员、或 `member_video()` 返回 `status='approved'` 的行可读。成员上传视频（待审）后直接把自己行的 `intro_video_status` 改成 `approved`，全部成员即可观看。

**影响：** 自我介绍视频审核形同虚设（内容风险限于该成员自己的视频）。

**建议处理：** 随 C-01 收回列授权即修复（`intro_video_status` 不在 9 列自助列内）；同时建议把视频状态变更收进 `admin_update_profile` RPC 的审计（该 RPC 已写 `admin_audit_logs`，现状如此即可）。

### C-04（P1）：被禁言成员可用“转发消息”继续发言（第 1 阶段已知，生产复核仍在）

**位置：** `public.forward_chat_message(p_source_message_id, p_target_conversation_id, …)`（生产 `pg_get_functiondef` 实测）；迁移 `supabase/migrations/20261117110000_chat_message_forwarding.sql`。

**证据：** 函数体内校验：登录态、`is_member()`、特性开关 `site_feature_enabled('chat')`、源/目标会话成员身份、媒体路径校验，均齐全；**无任何 `member_moderation_allows('chat')` 校验**。而直发消息的 `messages` 表 INSERT 策略有两道门：`m_ins` 与 `md_messages_insert_guard`（`member_moderation_allows('chat')`）。转发是 SECURITY DEFINER 直插表，绕过 RLS，也就绕过了禁言门控。

**影响：** 禁言（`member_moderation`）对转发无效，被禁言成员可经转发持续发消息（含媒体）。

**建议处理：** 在 `forward_chat_message` 开头加 `member_moderation_allows('chat')` 校验（与 `m_ins` 同款），禁言者调转发直接报 42501。另查 `edit_chat_message` 是否同样缺失（本次只读了转发函数体；编辑走 RPC，`md_comments_update_guard` 模式提示编辑侧已有门控，需另核）。

### C-05（P1）：维护订阅邮箱可被匿名批量登记且无需确认，恢复时必收到邮件

**位置：**

- `supabase/migrations/20261031120231_029_maintenance_notify_emails.sql:11`（`mne_ins` 策略原文）
- `src/App.tsx:268`（前端直接插表，未走 RPC）
- `supabase/functions/maintenance-notify/index.ts`（读取名单，未过滤确认态）
- 生产 `maintenance_notify_emails` 表结构（`information_schema.columns` 实测：`token` 列**无默认值**）

**证据：**

1. `mne_ins`：`for insert to anon, authenticated with check (true)`——任何人（含匿名）可插任意行，无任何内容校验（邮箱格式只靠表级 `check` 约束）。
2. 前端 `App.tsx:268` 直接 `supabase.from('maintenance_notify_emails').insert({ email: em })`，未调用 `submit_maintenance_subscription` RPC；全仓检索无任何代码调用 `submit_maintenance_subscription` / `public_confirm_maintenance_subscription`。即带确认令牌的那套 RPC 流程是**死代码**，确认邮件从未发出。
3. 直插行 `token` 为 NULL（列无默认值），`confirmed_at` 为 NULL；`maintenance-notify` 读取名单为 `.select('id, email').order(...).limit(500)`，**无 `confirmed_at is not null` 过滤**，恢复通知会发给所有行，包括未确认行。
4. 唯一节流是 `maintenance_private.enforce_notify_subscription_rate_limit()` 触发器（生产实测）：按 `cf-connecting-ip` 计，15 分钟 20 次；`email` 列有唯一约束，同一邮箱只能登记一次。

**影响：** 攻击者每 15 分钟每 IP 可登记 20 个任意他人邮箱；维护结束时这些邮箱都会收到一封“网站已恢复”邮件（发件人为本站域名）。属借本站发 unsolicited mail，可被用于骚扰与域名信誉损害。

**建议处理：** 三选一或组合：(a) `maintenance-notify` 只发 `confirmed_at is not null` 的行，并把订阅入口改回 `submit_maintenance_subscription` RPC + 真发确认邮件；(b) 收紧 `mne_ins`，撤销 anon 插入，改走 RPC；(c) 至少先给 `maintenance-notify` 加 `confirmed_at` 过滤（单行改动，立即止血，但会让现有直插登记的真实用户也收不到通知，需发版时说明）。

### C-06（P1）：定向成员消息“仅超管”是纯前端限制（第 4 阶段 S3，生产复核仍在）

**位置：** `src/components/AdminCommunicationCenter.tsx:151-152`（前端提示）vs 生产 `admin_send_member_message` 定义。

**证据：** 前端普通管理员只看到“批量定向成员消息仅限超级管理员使用”；服务端函数只验 `my_role() in ('admin','super_admin')`。普通管理员直连 RPC 即可向任意成员发站内消息。`admin_send_notification_campaign` 同样只验 admin，但前端未限超管，前后端一致，无问题。

**影响：** 普通管理员可绕过前端限制定向发消息（权限边界与界面承诺不一致）。

**建议处理：** 等用户定夺是否把服务端收紧到 `super_admin`（第 4 阶段遗留）；若定为仅超管，改函数内校验一行即可。

### C-07（P1）：站内通知管理员视图只能看到自己的通知（第 4 阶段 S2，生产复核仍在）

**位置：** 生产 `notifications` 策略 `nt_sel`（`pg_policies` 实测）+ `src/components/AdminNotificationCenter.tsx:49-82`。

**证据：** `nt_sel`：`auth.uid() = profile_id`。`AdminNotificationCenter` 直读 `notifications` 表前 200 条，管理员在此页只能看到自己的通知，无法查看全站通知。组件内失败文案已预判此情况。

**影响：** 后台“全站通知中心”功能半残（另见第 4 阶段 C63 死链问题，属功能线）。

**建议处理：** 新增 SECURITY DEFINER 聚合 RPC（只返管理员视图所需字段）或为管理员加 SELECT 策略（会放行全员通知内容，需评估隐私影响），等用户定夺。

### C-08（P1）：情侣问答会话可被知道链接的任何人匿名覆盖

**位置：** 生产 `public.couple_quiz_submit(...)`（`pg_get_functiondef` 实测，`anon` 可执行）。

**证据：** 函数无任何身份校验（`auth.uid()` 未出现），以客户端传入的 `p_id`（UUID）为键做 upsert；`on conflict (id) do update … where status <> 'completed' or excluded.status = 'completed'`——进行中会话可被任意覆盖，已完成会话也可被以 `completed` 状态再次覆盖。答案数组上限 30 条、64KB，长度校验齐全，但**无任何归属校验**。问答链接 `https://love.qianzhi.pw/?to=…&from=…` 中会话 id 即为该键，拿到链接即可改答案与进度。

**影响：** 对方（或任何拿到链接的人）可篡改答题进度、答案与契合度结果；后台看到的每题停留与全部回答不可信。

**建议处理：** 给会话加归属凭证（二选一）：(a) 创建会话时服务端生成一次性编辑 token，只持 token 者可写；(b) 至少禁止覆盖已 `completed` 的会话（删 `or excluded.status = 'completed'` 分支），进行中会话被覆盖仍可能但可先止血。涉及 `love.qianzhi.pw` 前后端契约，需另立项。

### C-09（P1）：定向问候（greetings）全员可读，含指名发送的内容

**位置：** 生产 `greetings` 策略 `g_sel`（`pg_policies` 实测）+ `src/pages/Greetings.tsx:23`。

**证据：** `g_sel`：`USING (deleted_at IS NULL)`，角色 `authenticated`——任何登录成员可读全部未删除问候，含 `target_id` 指向他人的问候。表结构（迁移 `20261121093000` 收敛版）：`author_id/target_id/content(≤500字)/deleted_at`。前端 `Greetings.tsx:23` 直读全表渲染。

**影响：** 若问候是公开墙贴则属设计如此；若用户理解为“发给某个人”的私密问候，则内容对全员可见。

**建议处理：** 先与用户确认产品语义：公开墙则留现状并在页面写明“所有人可见”；若指名问候应私密，则把 `g_sel` 改为作者/目标/管理员可见。

---

## P2

### C-10（P2）：仓库与生产严重漂移——2026-12 月全部迁移不在仓库，仓库无法复现生产

**证据：**

- 仓库 `supabase/migrations/` 共 127 个文件，最新 `20261121100000_musicdl_version_seed_correction.sql`。
- 生产 `supabase_migrations.schema_migrations` 共 211 条已应用记录，含 2026-12-19 / 2026-12-20 的 18 个版本（`20261219001251` … `20261219173100`），以及 `20261219_profiles_authenticated_update_grant`、`20261220000000_member_segments`、`20261220013000_approval_flows`、`20261219134500_admin_request_sensitive_action_allow_super_admin`、`native_app_rollback_step_down` 等按名可辨的迁移。
- 生产 `public` schema 下 SECURITY DEFINER 函数 264 个（`pg_proc` 实测，全部带 `proconfig`），仓库静态扫描（去重后）约 183 个。差额主要来自 12 月迁移定义的新函数（分群、审批流、原生版回滚、登录设备事件等）。

**影响：** 仓库不是生产的真实记录；C-01 的授权漂移正是因此漏网；后续审计、回滚、新人接手都以错误基线为准。

**建议处理：** 把 12 月已应用迁移按名补回仓库（函数体可用生产 `pg_get_functiondef` 原文、策略用 `pg_policies` 原文）；或明确改流程：生产应用迁移必须同时落仓，`apply_migration` 后立即补文件。注：版本号比对有噪音（生产记录的版本号是应用时生成的时间戳，与仓库文件名时间戳不完全一致），应以迁移名比对为准。

### C-11（P2）：删号可能被两处无级联外键阻塞

**位置：** 生产 `pg_constraint` 实测。

**证据：** `admin_broadcasts.created_by → profiles(id)` 无 `ON DELETE` 动作（默认 NO ACTION）；`admin_nudges.sent_by → auth.users(id)` 同样无动作。其余 113 个外键均有 `CASCADE` 或 `SET NULL`。删号流程（`delete_member` / `admin_execute_sensitive_action` / `admin_delete_member_account`）走 `delete from auth.users`，会级联删 `profiles` 行；若该成员创建过广播或被记录为 nudges 发送者，删号事务直接失败报错。

**影响：** 特定成员删不掉（删号审批通过但执行失败），且失败发生在已写部分审计之后，状态不一致。

**建议处理：** 两处外键改 `ON DELETE SET NULL`（与同类 `created_by` 外键一致）。

### C-12（P2）：游客可读图片门控未校验帖子是否被隐藏

**位置：** 生产 `guest_api_private.guest_post_image_public_readable(p_path)`（`pg_get_functiondef` 实测）。

**证据：** 函数只校验 `guest_browse_available()` + `posts.image_url = p_path` + `deleted_at is null` + `section in ('feed','daily')`，**未校验 `moderation_status = 'visible'`**。被隐藏/待审帖子的图片，只要路径被知道（路径含作者 UUID，不可猜但可能经旧分享外泄），游客仍可经存储策略 `guest_public_post_image_read` 读到。

**影响：** 低。需已知路径才可利用。

**建议处理：** 函数内加 `moderation_status = 'visible'` 条件。

### C-13（P2）：审计日志存在缺口——管理员直删内容无记录，`alog()` 失败静默

**证据：**

- `src/pages/admin/Moderate.tsx:86,124`：管理员删动态/评论走 `supabase.from('posts'/'comments').delete()` 直删，RLS 允许（`p_del`/`c_del` 含管理员分支），**不写 `admin_audit_logs`**。
- `src/pages/admin/shared.ts:12-26`：`alog()` 调 `log_admin_action` RPC，失败只 `console.warn` 并返回 false，调用方不阻断、不提示。前端直写的设置变更（`Settings.tsx` 的 `save()` 走 `site_settings` upsert + `alog('setting_change')`）若 `alog` 失败，变更已生效但无审计。
- 其余敏感 RPC（改角色、删号、审批、发版、群发、禁言、回滚）经查均写 `admin_audit_logs`，此两处是缺口。

**建议处理：** 删帖/删评论改走带审计的 RPC，或加 `AFTER DELETE` 审计触发器（触发器内 `auth.uid()` 为空时放行 service_role 上下文，参考 `guard_moderation_columns` 的写法）；`alog()` 失败时在界面给一次可见提示。

### C-14（P2）：健康检查探针写死 publishable key，可能恒报正常（第 4 阶段 S4，复核仍在）

**位置：** `src/pages/admin/Settings.tsx:191`：`'apikey': 'sb_publishable_4dNtXkAYz6Q2KE0hZdZyKw_vF7b9T5q'` 调 `notify` 函数并以 401 判正常。

**证据：** 若该 key 不属于生产项目，探针恒为 401、恒报“正常”。与 `src/lib/supabase.ts` 经环境变量取 key 的配置方式不一致。

**建议处理：** 改为从已配置客户端取 key，或改探针为调 `admin_email_campaign_history` 看最近任务状态。

### C-15（P2）：`x-media` 公开桶 225 个对象，无任何存储策略

**证据：** 生产 `storage.buckets`：`x-media` 为 `public=true`，50MB；`storage.objects` 计数 225 个；`pg_policies` 中 `schemaname='storage'` 共 24 条，**无一条涉及 `x-media`**。公开桶读默认开放，写因无策略而仅 service_role 可写。

**影响：** 桶内全部对象可被互联网任意读取。仓库中无任何代码引用 `x-media`（应为 X/Twitter 发帖机器人经 service_role 上传的媒体）。

**建议处理：** 与用户确认桶用途：若确为对外发布的帖子媒体，留现状；否则改为私有桶 + 签名 URL。

### C-16（P2）：`db-backups` 桶 19 个对象，无任何存储策略、无仓库引用

**证据：** 生产 `storage.buckets`：`db-backups` 为私有、无大小与 MIME 限制；对象 19 个；无存储策略（仅 service_role 可读写）；全仓检索 `db-backups` 零引用。

**影响：** 备份文件的读写路径不在仓库内，无法审计谁在写、谁能读；若备份含全库导出，泄露面未知。

**建议处理：** 确认备份写入方（Edge Function/外部脚本）与读取方；补一条仅超管可读的 SELECT 策略或在文档中记明 service_role 专属。

### C-17（P2）：海外视频系列旧表零策略（拒绝全部访问），功能已删但表未清

**证据：** 迁移 `20261118120000_drop_overseas_videos.sql` 已删功能；生产 `overseas_videos / overseas_video_sources / overseas_video_categories / overseas_video_reviews / overseas_harvest_runs` 在 `pg_policies` 中**零策略**（RLS 开启 + 拒绝全部直接访问，仅 SECURITY DEFINER 函数可触）。

**影响：** 低。死表残留，审计噪音；若表内仍有旧数据，等同不可访问的暗数据。

**建议处理：** 确认无依赖后删表，或留现状并记入旧表清单。

### C-18（P2）：自己通知内容可改写、回执可伪造（自限影响）

**证据：** `nt_upd`：`USING (auth.uid() = profile_id) CHECK (auth.uid() = profile_id)`，不限列——用户可改自己通知行的 `title/body/link`（仅自己可见，属自我欺骗）；`br_upd`（`broadcast_receipts`）：`USING (user_id = auth.uid())`，不限列——用户可改自己回执行的状态字段，伪造已读回执。`board_reads br_upd` 同款（仅影响自己的已读标记）。

**影响：** 低。仅影响自己的行与回执统计可信度。

**建议处理：** 给这两处 UPDATE 加列白名单思路的触发器，或接受现状（回执统计本就只作参考）。

### C-19（P2）：私聊媒体桶允许 zip/rar/7z/octet-stream

**证据：** 生产 `chat-media` 桶 `allowed_mime_types` 含 `application/zip`、`application/x-zip-compressed`、`application/vnd.rar`、`application/x-rar-compressed`、`application/x-7z-compressed`、`application/octet-stream`，上限 50MB；存储策略 `chat_media_insert` 只校验路径归属与会话成员身份，不校验内容。

**影响：** 成员可在私聊互发压缩包与任意二进制文件（可含可执行内容），站内成为文件分发通道。

**建议处理：** 若私聊文件功能只需文档图片音视频，收紧 MIME 白名单；若确需传压缩包，留现状并在客户端提示风险。

### C-20（P2）：3 个函数 `search_path` 含 `pg_temp`（已证实无害，属卫生项）

**证据：** 生产 `pg_proc.proconfig`：`admin_resolve_authorized_request`、`my_authorized_request_queue`、`submit_authorized_request` 为 `search_path=public, pg_temp`；其余 261 个 DEFINER 函数为 `search_path=""` 或 `search_path=public`。三函数体已逐行核对：全部表引用均为 `public.` 限定，唯一非限定名是 `pg_catalog` 内置函数（`now()`、`hashtext` 等，`pg_catalog` 恒隐式优先），`pg_temp` 影子表无法拦截。

**建议处理：** 顺手把三处改成 `SET search_path TO ''`，与全库其余 243 个函数一致。

---

## P3

### C-21（P3）：匿名分析类 RPC 无频率限制，可刷量

**证据（生产 `pg_proc`  executors 实测）：** `bump_page_view(p_key)`、`get_page_views(p_key)`、`log_app_click(...)`、`username_available(u)`、`invite_nickname()` 均可由 `anon` 执行且函数体内无任何频率限制。`bump_page_view` 只认 `p_key='qianzhi-site'`，单调递增无上限；`log_app_click` 枚举校验齐全但可无限插行；`username_available` 可用于枚举用户名存在性（低敏）。

**影响：** 访问量/点击统计可被刷高；用户名可被枚举。

**建议处理：** 给 `bump_page_view` / `log_app_click` 加与 `record_auth_login_failure` 同款的分钟桶上限，或接受统计失真（站内小圈子，失真面小）。

### C-22（P3）：`record_auth_login_failure` 可由匿名调用

**证据：** `anon` 可执行；函数体内有防护：分钟桶聚合、单桶上限 500、30 天滚动清理、`pg_advisory_xact_lock` 串行化。匿名调用只能污染登录失败统计（`admin_security_overview` 的指标源），无法读到任何账号信息。

**建议处理：** 留现状（上限已够用）；如需更严，可要求调用方附带已登录会话，但会丢掉未登录态的失败统计。

### C-23（P3）：反馈可匿名无限提交

**证据：** `feedbacks` 策略 `fb_ins`：`to anon, authenticated with check (user_id is not distinct from auth.uid())`；无任何频率限制触发器。

**影响：** 匿名垃圾反馈可刷屏后台反馈列表（需人工处理）。

**建议处理：** 加与 `submit_anonymous_question` 同款的频率限制（3 条/10 分钟）或验证码。

### C-24（P3）：表白墙媒体游客可读分支未校验匿名

**证据：** `guest_api_private.love_wall_media_public_readable()` 第一分支（`love_private.media_objects`）只校验 `status='published'`，未校验 `is_anonymous`；第二分支（ legacy `love_wall_media`）校验了 `not coalesce(lp.is_anonymous, true)`。匿名帖的媒体经第一分支仍可被游客读到（作者身份仍隐藏，媒体本身可见）。

**建议处理：** 若匿名帖的媒体也应仅成员可见，第一分支加 `not coalesce(p.is_anonymous, true)`；若媒体公开是设计如此，留现状。

### C-25（P3）：`bootstrap_super_admin` 已证实不可用

**证据：** 生产 executors 仅 `postgres, supabase_admin`——`authenticated`/`anon` 均不可执行；函数体另有“已有 super_admin 则拒绝”守卫。仓库 `001_init.sql:153-154` 的定义与生产一致。历史疑点关闭。

### C-26（P3）：`resolve_login_email` 已证实不可直调

**证据：** 生产 executors 仅 `postgres, service_role, supabase_admin`；浏览器直调报权限不足（与第 4 阶段 MEMORY 结论一致）。即用户名→邮箱的枚举口**在生产上不存在**，仅 Edge Function `username-login` 经 service_role 在服务端解析。仓库 `004/005` 迁移里残留的 `grant … to anon, authenticated` 是历史文件，未反映生产现状；登录页改走 Edge Function 后，主站 `AdminLogin` 的用户名登录路径仍待用户实测（属功能线）。

### C-27（P3）：17 个函数 `search_path=public`（已证实不可利用）

**证据：** 生产 `has_schema_privilege('anon'/'authenticated','public','CREATE')` 均为 false，`USAGE` 为 true。`search_path=public` 的函数（含 `my_role`、`is_member`、`member_directory`、`resolve_login_email` 等）无法被登录用户经建表/建函数影子化。固定值本身是安全的，只是弱于全库主流的 `search_path=""`。

**建议处理：** 有空时统一改 `''`，不急。

### C-28（P3）：匿名提问通知文案含乱码

**证据：** 生产 `submit_anonymous_question` 定义内通知 body 为 `'有��给你发送了一条匿名问题，打开提问箱查看。'`（`pg_get_functiondef` 原文，两个替换字符）。

**建议处理：** 改为正确文案，一行迁移。

### C-29（P3）：管理分群 ALL 策略已核实为管理员限定

**证据：** 生产 `admin_member_groups` / `admin_member_group_members` 各一条 `ALL` 策略，`USING/CHECK` 均为 `my_role() in ('admin','super_admin')`。无问题。

### C-30（P3）：`videos` 桶已证实非全员可读（纠正旧记录）

**证据：** 生产 `videos_sel`：本人、管理员、或 `member_video()` 返回 `status='approved'` 的行可读；`member_video()` 定义已核对（本人或已批准的成员视频）。MEMORY 中“videos 桶登录用户可读全部视频”已过时。另：`videos` 桶当前对象数为 0。

---

## 已核实无问题（本次抽查通过，不再重复审计）

- **RLS 全覆盖：** 生产 `public` schema 100 张表 `rowsecurity` 全部为 true；`pg_policies` 公共表 187 条 + 存储 24 条。
- **SECURITY DEFINER 函数：** 生产 `public` schema 264 个，**全部**带 `proconfig`（243 个 `search_path=""`、17 个 `search_path=public`、3 个 `search_path=public, pg_temp`、1 个 `search_path=pg_catalog, feedback_private`）；仓库早期“未固定 search_path”的问题在生产已全部收敛。
- **无 service_role 进前端：** 全仓检索 `src/` 无 `service_role` 字样；前端只用 `VITE_SUPABASE_ANON_KEY`（`src/lib/supabase.ts`）；新后台 `qznb-admin/src/utils/supabase.ts` 同样只用 anon key。9 个 Edge Function 的 service key 只存在于服务端环境变量。
- **Edge Functions 全部验身份：** `admin-bulk-email`（JWT + `my_role` admin + 每管理员每小时 5 次）、`maintenance-notify`（JWT + `my_role` admin + 维护态拦截）、`email-dispatch`（仅 service key 可调 + `event_key` 幂等 + CAS 抢占）、`dev-feedback`（JWT + 每账号每小时 3 次 RPC 节流 + 固定收件人）、`friend-request-email`（JWT + 待处理申请校验 + 邮箱已确认校验 + 发/收件人日限额）、`group-call-token`（JWT + 群成员 RPC 校验 + LiveKit 房间级 token 6h）、`location-reverse-geocode`（来源白名单 + JWT + 坐标粗化到 0.1° + HMAC 缓存键 + 频次槽 RPC）、`qq-avatar-import`（JWT + 邮箱 QQ 号一致校验 + 魔数验图 + CDN 主机白名单 + 2MB 上限）、`username-login`（IP/账号双预算、未知用户名也扣费、失败恒定延迟防时序泄露、虚拟登录防枚举）。
- **二级 PIN 门控：** `my_role()` 未验 PIN 时降级为 member；PIN 为 bcrypt(cost 12)、5 次失败锁 15 分钟、会话绑定（`auth.jwt() session_id` 须在 `auth.sessions` 中存在）、8 小时过期、改 PIN 撤销其他设备会话（`scripts/check-admin-security.mjs` 断言 + 生产函数体核对一致）。
- **双人审批：** `admin_request/decide/execute_sensitive_action`——发起与批准分离、自己不能批自己、仅成员可删、改角色禁超管、理由 8–300 字、全部写 `admin_audit_logs`。
- **内容审核触发器：** `guard_moderation_columns`（帖/评/相册/胶囊/时间线/心愿的 `hidden_*/deleted_at` 管理员专属）、`guard_post_moderation_columns`（另含 `moderation_status/pinned_at/is_featured`）、`guard_board_publish_at`、`guard_appeals`、`moderation_before_insert`（屏蔽词拦截 + 隐藏词转 hidden + 5 条/10 分钟限流）。作者直改自己帖子的 `moderation_status` 会被触发器拦下（已核对函数体）。
- **数据完整性：** 外键 115 个，级联策略合理；14 组孤儿数据只读计数全部为 0（消息/评论/点赞/会话成员/通知/资料/表白媒体/相册照片/胶囊/举报，含 `profiles ↔ auth.users` 双向 0 残留）。
- **隐私类 RPC：** `member_directory` / `member_detail` 按隐私开关裁剪字段；`profile_emails` 仅本人/管理员可读；`known_devices` 仅本人/超管可读；`site_settings` 仅管理员可读（匿名仅 `site_title/site_subtitle`）；`app_settings` 仅管理员可读；`admin_audit_logs` 仅管理员可读、无客户端写入口。
- **存储策略：** `media`（表白媒体经 `love_wall_media_object_readable` 门控）、`chat-media`（会话成员限定）、`song-audio`（已发布/作者/管理员 + 15 分钟上传令牌）、`avatars`（隐私开关）均已核对；`site-assets` 仅管理员写。
- **先发后审链路：** `moderation_before_insert` + 5 分钟巡查（见运营记录）完整；`love_wall_posts` / `song_posts` 插入允许 `published` 是“先发后审”设计本身，非漏洞。

## 未验证项（按任务边界明确记录，非“已通过”）

1. 未执行任何漏洞利用验证（含 C-01 的利用链）：只做了生产元数据（授权、策略、函数体）的逐环节证实，未发任何测试请求。
2. 未登录任何账号实测：63 项 PARTIAL 式的前后端调用链仍需管理员登录后真实会话验证（与第 4 阶段结论一致）。
3. 未核对 Edge Function 线上已部署版本是否为仓库源码（`.github/workflows` 无部署步骤，第 4 阶段 S8 已记）。
4. 未读 `x-media` / `db-backups` 桶内对象内容，只计了对象数。
5. 生产 `profiles` 是否曾被利用过无法从库里判断（无 `updated_at` 列、无审计行）；需网关/PostgREST 请求日志协助排查。

## 修复批次建议（供 H 章排期）

| 批次 | 内容 | 涉及 | 风险 | 验收 |
| --- | --- | --- | --- | --- |
| 第 1 批（立即） | C-01 收回 `profiles` 多余列授权 + 回读验证 + 回归断言 + 补漂移迁移记录 | 生产授权 1 条、仓库补 1 个迁移、1 个检查脚本 | 低；9 列自助列不变，前端资料编辑不受影响 | `column_privileges` 中 `role/joined/id/created_at/intro_video_status/username` 无 UPDATE；检查脚本进 CI |
| 第 2 批 | C-04 转发禁言门控、C-03 随 C-01 闭环、C-05 维护订阅确认过滤、C-08 问答覆盖限制 | 3 个函数、1 个 Edge Function、1 个前端订阅入口 | 中；C-05 加确认过滤会让现有未确认登记收不到通知，需公告 | 逐项按函数体重放核对 + 只读策略回读 |
| 第 3 批 | C-02 胶囊 RPC 化、C-06/C-07 定向消息与通知视图定夺、C-09 问候语义确认、C-12 游客图片门控 | 2 个 RPC、2 条策略、1 个函数 | 中；C-02 涉及前后端契约 | 用户定夺后实施；上线后直连 API 复核 |
| 第 4 批 | C-10 仓库补 12 月迁移、C-11 外键级联、C-13 审计缺口、C-20 `pg_temp` 清理、C-28 乱码文案 | 迁移补档、2 个外键、1 个触发器或 RPC | 低 | 仓库与生产迁移名比对一致；删号回归通过 |
| 第 5 批（长期） | C-15/C-16 桶用途确认、C-17 死表清理、C-19 私聊文件白名单、C-21/C-23 匿名接口限流 | 存储策略、死表、频率限制 | 低 | 逐项确认后实施 |
