# P0 只读复核记录：profiles 自升超管修复（2026-12-20 08:37 CST）

- 范围：只读复核，不改生产库、不写测试数据、不拿成员账号做利用验证。
- 项目：class-youth-archive2（ldypnxxxgscibopgiaso，ap-southeast-1，ACTIVE_HEALTHY）。旧项目 class-youth-archive 已 INACTIVE，未碰。
- 复核人：栀（主代理），按用户 08:37 点选“按这个顺序做，先做① P0 只读复核”。

## 结论：通过（静态 + 权限回读层面），但仍有 3 项未做

修复本身在生产库上真实存在、与 SQL 文件一致，未被回滚或漂移。
未做的 3 项（超出本次只读范围，需用户另外点头）：
1. 普通成员实测：未以成员身份调 PostgREST 试改自己 role（需要一次写尝试，且真人账号攻防测试用户 2026-10-31 已选“先不跑”）。
2. 触发器拦截实测：未做一次会被触发器拦下的 UPDATE 尝试（同上，是一次写尝试）。
3. 回滚演练：未实际演练授回原授权 / 禁用触发器，只核对了回滚路径存在（revoke/grant 可逆、触发器可 drop）。

## 逐项回读证据（2026-12-20 08:37–08:45 实测）

### 1. 列级 UPDATE 授权：通过，正好 9 列
`information_schema.column_privileges`：authenticated 对 profiles 的 UPDATE 只有
age、avatar_path、bio、display_name、hobbies、personality、phone、signature、theme。
role、joined、id、username、created_at、intro_video_path、intro_video_status、profile_title、real_name 均无 authenticated UPDATE。
postgres / service_role 有全部 18 列，属所有者正常权限。

### 2. 表级 UPDATE：已收回
`information_schema.table_privileges`：authenticated 在 profiles 上无 UPDATE（只有 DELETE/INSERT/REFERENCES/SELECT/TRIGGER/TRUNCATE 表级授权，实际受 RLS  gate）。
anon 同样无 UPDATE；且 pg_policies 全表只有 2 条策略，均为 authenticated，无 anon 策略，anon 写操作无策略即拒绝。

### 3. RLS：启用，策略仍是“只限本人”
- profiles 表 RLS 已启用（relrowsecurity=true）。
- p_sel：authenticated SELECT，(id = auth.uid()) OR my_role() in ('admin','super_admin')。
- p_upd：authenticated UPDATE，qual 与 with_check 均为 (id = auth.uid())。
- 策略本身不限列，列级授权是真正的列门控，两者叠加才堵住自升。

### 4. 触发器 guard_profile_role_change：通过
- information_schema.triggers：profiles 上只有这 1 个触发器，BEFORE UPDATE，EXECUTE FUNCTION guard_profile_role_change()。
- pg_get_functiondef：SECURITY INVOKER（prosecdef=false，正确，current_user 才是调用者），owner postgres，SET search_path TO ''。
- 逻辑：old.role 与 new.role 不同且 current_user 不在 ('postgres','service_role') 时 raise 'profiles.role cannot be changed directly'。

### 5. 超管人数与身份：通过，未变
- profiles 共 10 行：member 8，super_admin 2。
- super_admin 只有 qianzhi、千，与修复前核对的已知两人一致，无未知超管。

### 6. 管理员改角色 RPC：通过，改角色路径仍通，且升不到 super_admin
- set_role：SECURITY DEFINER，owner postgres，SET search_path TO ''；要求 my_role()='super_admin'，new_role 只能是 admin/member，不能改自己，不能以 super_admin 为目标，改完写 admin_audit_logs。
- admin_execute_sensitive_action：SECURITY DEFINER，owner postgres，SET search_path TO ''；super_admin 才能调；set_role 分支只允许目标 member/admin，不能把人升成 super_admin，不能改自己，不能以 super_admin 为目标，reason 须 8–300 字。
- admin_update_profile：SECURITY DEFINER，owner postgres，SET search_path TO ''；admin/super_admin 才能调；函数体内根本不改 role，只改 display_name/real_name/signature/bio/personality/hobbies/age/intro_video_status。
- 因此触发器豁免 postgres/service_role 不会堵住 RPC：RPC 以 postgres 身份跑，current_user=postgres，通过触发器检查。

### 7. 生产迁移执行记录：存在，但 SQL 文件里没写
- list_migrations：version 20261219180741，name 20261220_profiles_self_promotion_fix，已在生产迁移表里。
- 这补上了 GPT 第一轮第 3 点里“缺少生产迁移执行记录及版本标识”的一项：记录在库里有，文件正文没写版本号。建议把 version 写进 SQL 文件注释与审计仓库 README 状态表。

### 8. 仓库补档：仍未做
- GitHub API 查 qznb 仓 supabase/migrations/20261220_profiles_self_promotion_fix.sql 回 404，文件仍不在仓库。
- 与第 0 批结论一致（审计 C-10 漂移），留待第 9 批补档，本批不改。

## 残留风险（不是本次复核发现的新漏洞，是已知项）
- profiles 表仍无 updated_at：直接改 role 不留时间戳痕迹；RPC 改角色有 admin_audit_logs，但直接的 postgres/service_role 改动不在应用审计里。这是审计原文就有的缺口，未修。
- p_upd 策略仍只限本人不限列：若将来有人误授 role 列 UPDATE，策略不会二次拦截；当前列授权是唯一防线，触发器是第二道。

## 下一步（按用户定的顺序）
- ② 第 2、3 批安全修复：用同样只读方式复核 PR #1160 / #1162 的生产状态（函数体回读、策略回读、部署 run），不改库。
- ③ 第 4 批性能优化：第 4 批在审计侧聊已用旧基底 f6c1a47 续派，复核前先确认那边进度，避免撞车。
- 统一 README 状态表：把每批的 PR / 合并提交 / 部署 run / 生产迁移 version 写成一张表，报告正文保持 02:04 快照不动。
