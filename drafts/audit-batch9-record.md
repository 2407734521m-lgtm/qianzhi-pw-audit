# 审计第 9 批记录（P2 架构/债务）— 2026-12-20

- 任务：报告第 437 行。仓库补 12 月迁移、类型重生成、死代码删除、模板清理。
- 状态：**已完成并上线**。主站 PR #1178（合并 `6d80be1c`，Pages run 50572067441 success）；
  后台 PR #32（合并 `f1f7c1ec`，Pages run 50571999976 success）。
- 工作区：qznb `~/workspace/qznb-audit-b9`（分支 `feat/audit-b9-repo-backfill`，本地提交
  `dad7dce`）；qznb-admin `~/workspace/qznb-admin-audit-b9`（分支
  `feat/audit-b9-template-cleanup`，本地提交 `c37895f`）。
- 备份分支：`backup/audit-b9-pre-backfill`（qznb，基底 `17e27bd9`）、
  `backup/audit-b9-admin-pre-cleanup`（qznb-admin，基底 `eedadef`）。
- 首页 Dock 一字未动。未改生产库（零写操作）；补档迁移只补仓库记录。

## 开工说明：一次 fetch（与任务口径的出入，如实记录）

- 任务要求“基底用本地 origin/main，不要反复 fetch”。开工时执行者先在
  `~/workspace/qznb-audit-b9` 尚不存在时、于 `~/workspace/qznb-audit-b8` 里跑了一次
  `git fetch origin main`（成功，无风险检查拦截），origin/main 由 `181747f`
  更新到 `17e27bd9`（第 8 批合并，含 PR #1174）。此后全程未再 fetch。
- 推送前 live main 已动：qznb 由 `17e27bd9` → `f462ae90`（PR #1175 删旧后台 +
  PR #1176 工单 #55 第 9 批问卷调查后端，5 提交）；qznb-admin 由 `eedadef` →
  `274f39f5`（PR #30 音乐共享 + PR #31 工单 #55 第 8 批 Excel 前端，4 提交）。
  逐文件核对：两边新合内容与本批改动**零重叠**，故推送时以 live main 为基底、
  用 Git Data API 建提交（树 = live main 树 + 本批改动），PR diff 逐项核对无误后合并。
  未动其他并行线的工作区与分支。

## 1. 仓库补 12 月迁移（13 项，全部闭合）

- 比对方法：生产 `list_migrations` 实测 221 条；归一化名比对（反复剥掉开头 8–14 位
  日期/版本前缀）。补档前 12 月缺口 13 项；补档后重跑比对，**生产 12 月已应用名
  全部有仓库文件**（PROD ONLY 只剩 10/11 月旧漂移，不属本批范围）。
  比对脚本存 `goals/qianzhi-pw/hidden_files/mig_compare.py`（持久化，/tmp 丢失后仍在）。
- 生产登记名常与仓库文件名不一致（如生产名 `couple_quiz_sessions` vs 仓库文件
  `20261205213000_couple_quiz.sql`），故 2 项用 `git mv` 改名对齐，其余 11 项新建文件，
  文件名统一带生产 version 前缀以保证执行顺序。
- 逐项：
  1. `admin_insights_and_member_export_fix`（`20261205161306`）— 新建
     `20261205161306_admin_insights_and_member_export_fix.sql`：重述基础文件
     `20261206002000_admin_insights_and_member_export.sql` 的 4 个函数定义（post-fix
     形态，逐字一致；生产函数体与基础文件逐个 diff 仅差 `admin_member_stats` 多一行
     presence 行）。presence 行来自独立迁移 `20261213113000_admin_member_stats_presence.sql`
    （仓库已存在），不属本次修复，本文件不含该行；按序执行终态与生产一致。原始 SQL
     未提交、不可考，文件头已注明。
  2. `couple_quiz_sessions`（`20261205131224`）— `git mv 20261205213000_couple_quiz.sql`
     → `20261205131224_couple_quiz_sessions.sql`（内容即建表，文件头加改名说明）。
  3. `forward_chat_mute_guard`（`20261219185113`，登记名 `20261220_forward_chat_mute_guard`）
     — `git mv 20261220030000_forward_chat_message_mute_guard.sql`
     → `20261219185113_forward_chat_mute_guard.sql`（去掉 `message`，文件头加改名说明）。
  4. `maintenance_subscribers_cachet`（`20261219134759`）— 只留记录文件
     `20261219134759_maintenance_subscribers_cachet.sql`（内含 `select 1;`，不编造 SQL）：
     生产无 `maintenance_subscribers` 表（实际是 `maintenance_notify_emails`）、全库无
     cachet 列、goals/MEMORY 无记录，原始 SQL 未提交、无对应对象可重建。
  5. `maintenance_subscribers_submit_retry`（`20261219141656`）— 新建，按生产现行
     `submit_maintenance_subscription` 函数体完整重建（`pg_get_functiondef` 实测）：
     24h 5 次 / 10 分钟间隔限流 + 再激活路径；执行权限 anon + authenticated（proacl 实测）。
     体内 `v_found := found;` 一行是 2026-12-20 09:57 的直接修复（FOUND 被 COUNT 聚合冲掉），
     当时未走迁移，本文件含该行以与生产现状一致，文件头已注明。
  6. `member_account_deletion_request_fix`（`20261205161638`）— 新建，重述基础文件
     `20261206003000_member_account_deletion_request.sql` 的 2 个函数定义（逐字一致）。
  7. `muse_probe_comment`（`20261219155722`）— 只留记录文件（内含 `select 1;`，不编造 SQL）：
     生产无 probe 函数/表/列，pg_description 无 probe/muse 字样，本地记录无命中。
  8. `musicdl_v36_release`（`20261212130901`）— 新建，按生产发布行实测值重建
     （3.6/code 14、`https://qianzhi.pw/app/qianzhi-musicdl.apk`、force_update false、
     min_code 0、published_by null、published_at 2026-12-12 13:09:01 UTC；site_settings
     三键 3.6/14，旧值 3.5/13 守卫，3.5 notes 原文按生产上一行实测值），模式照旧版
     `20261121104500_musicdl_v122_release.sql`，幂等。
  9. `native_app_releases`（`20261219052446`）— 新建，按生产表结构实测值重建
     （全部列、UNIQUE/FK/8 个 CHECK 约束、RLS 已启用；生产无 policy、无
     authenticated/anon grant，故本文件不加 policy、不授 grant）。
  10. `notification_preferences_update_grant`（应用两次：`20261219092525`、`20261219173100`）
      — 新建 `20261219092525_notification_preferences_update_grant.sql`：
      `grant update (profile_id, preferences, updated_at) on
      public.profile_notification_preferences to authenticated;`
      （生产并无 `notification_preferences` 表）。
  11. `profile_privacy_insert_policy`（应用两次：`20261219092520`、`20261219173000`）
      — 新建：drop policy if exists + create policy pv_ins（INSERT、仅 authenticated、
      with_check `profile_id = auth.uid()`）。
  12. `profiles_authenticated_update_grant`（应用两次：`20261219084305` 登记名
      `20261219_profiles_authenticated_update_grant`、`20261219170000`）— 新建，18 列
      grant 原文，并醒目注明：此即 C-01（P0 自升超管）漂移来源，已被 P0 修复迁移
      （version `20261219180741`）取代；版本序上修复在后，按序执行终态仍为 9 列；
      不要在修复迁移之后单独重跑本文件。
  13. `profiles_self_promotion_fix`（`20261219180741`）— 新建，原样拷入 P0 修复 SQL
      （goals 文件 `20261220_profiles_self_promotion_fix.sql`，revoke + 9 列 grant +
      `guard_profile_role_change` 触发器）。注：该文件头注释称“仓库无 12 月文件”，
      本批补档后此句已过时，留作历史记录未改。
- 仓库独有、从未在生产应用的文件（6 个，本批只补档、不应用，记录单列）：
  `admin_super_only_rls_hardening`（`20261213190000`）、`music_shared_permissions`
  （`20261220093500`）、`native_app_publish_url_code_guard`（`20261219234000`）、
  `native_app_publish_url_code_guard_conditional`（`20261219235700`）、
  `popup_all_styles_app_update`（`20261213170000`）、`site_presence_guest`
  （`20261219103000`）。
- `music_shared_permissions` 澄清（与 MEMORY“20261220093500 已于 2026-12-20 上线”表面冲突）：
  音乐共享权限功能确实已上线，但生产实际应用的迁移是 `20261212151000_music_shared_accounts`
  （version `20261212070527`，2026-12-12 应用，仓库文件已存在）；`20261220093500` 文件是
  后来重写的同功能版本，从未以该名应用。功能上线 ≠ 该文件被应用，特此说明。

## 2. 类型重生成（`src/lib/database.types.ts`）

- 生成方式：无 supabase CLI、无 SUPABASE_ACCESS_TOKEN，`scripts/gen-types.sh` 无法直跑。
  改走只读内省：execute_sql 拉取全部 schema 事实（828 列、228 约束、375 函数、43 identity
  列），用生成器按 CLI v2 格式生成，再跑修复后的 normalize 脚本。
  ⚠️ 生成器与 /tmp 的 schema 事实在 2026-12-20 约 02:2x 的 VM 重启中随 /tmp 被清空而丢失；
  交付物（类型文件本身）在工作区、已提交，不受影响；将来如需复现生成须重新拉取内省数据。
- 结果（HEAD 对照）：81 表 → 97 表（**+16 张**：app_auth_codes、approval_flow_progress、
  approval_flows、excel_import_field_specs、known_devices、login_device_events、
  login_revoke_tokens、maintenance_notification_logs、member_segments、music_provider_links、
  music_shared_accounts、native_app_releases、record_versions、report_send_logs、
  report_subscriptions、segment_send_logs）；238 函数 → 311 函数（**+73 个**；另 19 个差异
  为触发器返回函数，CLI 不输出）；已有表列漂移 4 处（admin_nudges.sent_by 改 nullable、
  conversation_members 加 muted/pinned_at、maintenance_notify_emails 加 token/confirmed_at/
  unsubscribed_at、music_download_logs 加 source）；已有函数无一在生产消失。
- 逐表/逐函数解析比对已验证：无内容丢失（普通 diff 的两处 `d` hunk 是插入导致的对齐假象）。
- `scripts/normalize-database-types.mjs` 修了 **3 处潜 bug**（该脚本此前从未在 CLI v2 输出上
  成功跑过，12 处覆盖与 14 张 IDENTITY 意图均未生效）：
  1. IDENTITY 正则只认数值型 Insert.id，CLI v2 输出 `id?: never` 时抛错 → 改为接受
     `number|never` 仍改写为 `id?: number`；
  2. `directChildBounds` 只认多行条目，CLI 对 ≤80 列条目输出单行（如 my_role、
     public_guest_landing、maintenance_redeem_code）→ 单行条目先展开为多行再修补，
     区界每次重算（中途写死 Functions 区导致 IDENTITY 循环报错，已修正）；
  3. Args/Returns 替换只换首行，多行对象值会残留尾行、损坏文件（member_detail、
     member_directory、member_video、admin_update_profile、create_invite_code 共 5 处
     曾因此损坏，typecheck 连锁报错）→ 改为整段替换（以 `{` 结尾才判多行，标量值不误判）。
  另：`admin_update_profile` 覆盖把 `p_display_name` / `p_age` 等写成必填，但函数声明
  对全部 p_* 参数都有 DEFAULT NULL，AdminMemberModal 传 `|| undefined` 会报 6 处
  TS2322 → 覆盖全部改为可选（`?`），typecheck 通过。脚本对已规范化文件幂等（已验证）。
- 已知遗留（未改，记一笔）：`create_invite_code` 覆盖 `{ new_code; nick: string | null }`
  漏掉了生产后来加的 `p_max_uses` / `p_role` / `p_expires_at` 三个可选参数；现无调用方传
  它们，typecheck 通过；下次重生成时宜按生产签名补齐。

## 3. 死代码删除（主站）

- 删 `src/components/QianzhiIslandNavigationActivity.tsx` + 测试 + 专属 CSS
  （全仓仅自身测试引用，无生产引用）。
- **不删 `src/components/fx/TiltCard.tsx`**：审计假阳性——`src/pages/Member.tsx:23`
  import 并在 `:53` 使用；另有 fx4/fx5 注释与两个 fx 测试引用。任务书称“死代码 2 个
  已确认”与实测冲突，以实测为准，只删 1 个。

## 4. qznb-admin 模板清理（56 个文件，全删）

- 核实结论：`src/router/modules/index.ts` 的 `routeModules` 只注册 dashboard +
  adminWorkbench/adminPending/adminContent/adminMembers/adminMessaging/adminSystem +
  userCenterRoute；`article.ts`、`examples.ts`、`template.ts`、`widgets.ts`、
  `system.ts` 从未被 import，路由不可达（与审计 D-L-10 一致）。
- 删除：5 个路由模块 + 视图 `views/article`、`views/examples`、`views/template`、
  `views/widgets`、`views/system/{user,role,menu,nested}` + `components/business/comment-widget`
  （仅 article/comment 用）+ `src/mock/temp/*`（4 文件）。
- 6 处 mock/temp import 核实结果：**全在被删文件里**，无真实页面用假数据——
  comment-widget 仅 article/comment 用；article/list 有 TODO“替换为真实 API 调用”、
  直接 `articleList.value = ArticleList`；system/user 页把真实用户头像按下标换成 mock
  头像、角色列表取 mock、调 `/api/user/list` 但 vite 配置已注明“演示 mock 已去掉”，
  且该页从未注册路由。user-dialog 仅 system/user 用。故无需逐页换真数据，直接删。
- 保留：`views/system/user-center`（已注册）、`src/mock/json`、`src/mock/upgrade`
  （真实文件在用：art-map-chart、upgrade.ts、change/log）、locale 文件（模板 key 成死 key，
  无害，未动）。
- 验证：基底 `eedadef` 本身 `vue-tsc --noEmit` 已有 115 处既有错误（art-form、
  art-search-bar、storageFiles 等），删除后错误集逐项比对**完全一致（0 新增）**；
  `npm run build` = `vue-tsc && vite build`，基底在 vue-tsc 步已失败、vite 步未达，
  非本批引入。仓库用 pnpm-lock，`npm install` 临时生成的 package-lock.json 已删除。

## 5. 检查结果

- 主站（基底 `17e27bd9`，删死代码后重跑）：typecheck 通过；build 通过（8.90s→28.71s，
  两次均过）；test:unit **138 文件 / 1659 测试全过**（原 139/1663，少 4 个是被删的
  QianzhiIslandNavigationActivity 测试）；check:styles、check:admin-styles 全过。
- CI 插曲：PR #1178 首版 build 检查在 `scripts/gen-types.test.sh` 失败——测试断言
  `p_display_name: string | null` 与修正后的覆盖值 `p_display_name?: string | null`
  不符（断言本身过期）。已修测试断言（`scripts/gen-types.test.sh` 一行），本地
  gen-types 测试 6/6 通过，补推提交 `72c7af20` 后 CI build **success**。
- 后台：vue-tsc 错误集与基底一致（115 处既有，0 新增）；无 PR CI 工作流（该仓只有
  Pages 部署工作流）。

## 6. PR 与部署

- qznb PR #1178：`https://github.com/2407734521m-lgtm/qznb/pull/1178`，18 文件
  （2 改、3 删、2 改名、11 增），API 提交 `6eb01205` + 补提交 `72c7af20`，
  合并 `6d80be1c`；Pages run **50572067441 success**（以合并提交为准）。
  其后另合入 PR #1179（工单 #55 第 9 批问卷调查主站），其部署 run 50572179896 /
  50572179840 在核对时仍 in_progress，不属本批。
- qznb-admin PR #32：`https://github.com/2407734521m-lgtm/qznb-admin/pull/32`，56 文件
  全删，API 提交 `c42bf728`，合并 `f1f7c1ec`；Pages run **50571999976 success**。
- 推送方式：Git Data API（逐文件建 blob → 建树 → 建提交 → 建分支 → 开 PR → API 合并）；
  推送脚本存 `goals/qianzhi-pw/hidden_files/push_qznb_b9.py`、
  `push_qznb_admin_b9.py`，gh 全量输出包装 `gh_call.py`（gh.py 截断 2000 字符）。

## 7. 未完成 / 待后续

- 线上交互核对需云浏览器/真机（本批为仓库记录 + 类型 + 删代码，无面向用户的行为变化，
  常规核对即可；类型文件只影响编译期）。
- 10/11 月旧漂移（生产已应用、仓库无文件，约 19 项，如 `010_admin_role_null_guard`、
  `admin_delete_member_account` 等）不在本批范围，未补。
- 6 个仓库独有未应用迁移未在生产执行（见第 1 节末尾），以后如需应用须另立项评估。
- `split/` 目录在迁移目录内（part1–5.sql），未处理、未定性，留待后续核查。
- `gen-types.sh` 仍需 supabase CLI v2 + Project B 关联才能真正跑通；本次类型文件是
  只读内省生成 + normalize 的结果，下次官方生成时应以本文件为基准比对。

## 8. 回滚

- 主站：`git revert` 合并提交 `6d80be1c`，或从备份分支 `backup/audit-b9-pre-backfill`
  恢复；删除的 QianzhiIslandNavigationActivity 文件在该分支可找回。
- 后台：`git revert` 合并提交 `f1f7c1ec`，或从备份分支 `backup/audit-b9-admin-pre-cleanup`
  恢复 56 个文件。
- 补档迁移只动仓库，未动生产库，无需数据库回滚；类型文件回滚即恢复旧版
  `src/lib/database.types.ts`。
