# 维护模式维修清单 — 2026-12-20

> 来源：只读代码审计 `hidden_files/maintenance-audit-20261220-code.md`（§7 原文照录）+ 线上只读核对 2026-12-20 10:24–10:28。
> 审计基线：qznb `origin/main` @ `17e27bd`（2026-12-20 09:53，PR #1173 点）、qznb-admin `origin/main` @ `needadef`。
> 局限：基线不含 PR #1175（删旧后台）；生产函数体、触发器、已部署 Edge Function 版本未直接核实，P0-1、P1-5 要求先读生产再动手。
> 按用户 2026-12-20 10:32 定：维修清单放审计仓库，本地 `goals/qianzhi-pw/files/` 只留底稿。

## 线上核对对照（与代码审计互相印证）

- 维护页本身：只有邮箱登记表单 + “退出登录”，无其他可点入口；/login、/register、/admin、/jobs 直接访均落站内 404、5 秒回维护首页。——与代码门禁一致。
- `/signature/` 线上实测可直接打开、完整可用；代码审计确认 `public/signature/index.html` 与 `public/realworld/index.html` 均绕过 SPA 门禁。——见 P1-2。
- `/maintenance/confirm`、`/maintenance/unsubscribe` 按**路径形式**访问是站内 404；代码审计确认它们是 hash 路由（`App.tsx:719` `isMaintenanceLinkPage`），邮件里的确认链接应为 `#/maintenance/confirm?token=...` 形式。路径形式 404 不是漏洞，但需另用 hash 形式实测一次确认链接真能打开——见下方“待补验”。
- `admin.qianzhi.pw` 维护期间可直接进总览（浏览器已有管理端会话）；代码审计确认新后台无维护门禁、只凭登录态 + `my_role()` 放行超管/管理员，这是正确的（否则无人能关维护）。
- 旧后台：10:15 线上核对 `qianzhi.pw/admin` 已是 404 回维护页，与 MEMORY 称 PR #1175 已合并一致；但代码审计基线（09:53）里旧后台仍在，P2-7 仍需重新 fetch 核对后才能把“已删干净”写成已证实。

## 待补验（代码审计 + 线上都还没盖章）

1. 邮件确认链接用 hash 形式实测：`https://qianzhi.pw/#/maintenance/confirm?token=...` 应打开确认页而不是 404。
2. P0-1：先读生产 `submit_maintenance_subscription` 函数体（`pg_get_functiondef`），确认生产版是否已是修复版。
3. P1-5：订阅限流 IP 转发疑点——读生产触发器定义 + 真实新邮箱登记裁决。
4. P2-7：重新 fetch 后核对 PR #1175 旧后台删除是否已上线。

## 7. 修复清单（按优先级）

> “验证方法”一栏给的是具体可执行步骤；凡标“需 SQL”的都要先在备份/测试环境验证，
> 生产写操作按用户长期规矩先检查、备份、经确认再动手（但工单 #55 范围内常规迁移
> 按既有授权可直接执行，见 MEMORY）。“部署”指需要重新部署前端 / Edge Function /
> 应用迁移（Supabase migrations 需 apply 到生产库）。

### P0

**P0-1 — 修仓库版 `submit_maintenance_subscription` 的 FOUND bug，并收敛生产漂移**

- 改哪里：qznb-admin 仓，新建迁移（不要改已应用的 `20261219221700` 文件），
  `supabase/migrations/20261220xxxx_fix_submit_maintenance_subscription_found.sql`，
  用 `create or replace function public.submit_maintenance_subscription(p_email text)`
  重写函数体；只改一处语义：在第一条 `select * into v_row ...` 之后立刻
  `v_exists := found;`，后续 `if found` 两处（`already` 判断与 UPDATE/INSERT 分支）
  全部改用 `v_exists`。其余（正则、限流、reactivate 语义）一字不动。
- 怎么改：参考 MEMORY 记载的生产直接修复做法（FOUND 第一时间存布尔变量）。
  另加一条回归断言：新邮箱调用后行存在且 `confirmed_at is null`；重复调用返回
  `already:true`；退订后调用返回 `reactivated:true` 且 token 已换。
- 验证方法（需 SQL + 生产只读核对）：
  1. `select pg_get_functiondef('public.submit_maintenance_subscription(text)'::regprocedure);`
     先读生产函数体，确认生产版是否已是修复版、与新迁移是否一致；
  2. 测试库执行：全新邮箱调一次 → 表里有行；再调一次 → `already:true`；
     退订后调一次 → `reactivated:true` 且 token 变化；三步缺一不可；
  3. 上线后用测试邮箱走一遍维护页登记 → 收到确认邮件 → 点确认 → 新后台订阅列表
     显示“已确认”。
- 需要 SQL：是（新迁移）。需要部署：迁移 apply 到生产库；Edge Function 不用改。

**P0-2 — 配置拉取失败时不许 fail-open；`maintenance_schedule` 加服务端校验**

- 改哪里：
  - 前端：qznb `src/App.tsx` `refreshSiteConfig`（`:1505-1524`）与各门禁分支。
    首屏首次拉取失败时不进入登录页：保留骨架并指数退避重试（例如 3 次），
    重试仍失败则显示维护页文案的通用版（“服务暂时不可用，请稍后再来”，不暴露细节），
    而不是放行到登录页。已拿到过配置的，后续刷新失败继续用旧配置（现状已是如此，保留）。
  - 数据库：新增迁移，给 `site_settings` 加触发器或 CHECK 约束，校验
    `maintenance_schedule` 必须是合法 JSON 且 `enabled` 为布尔、`start_at`/`end_at`
    可解析为 timestamptz、`end_at > start_at`；非法值拒绝写入并报可读错误。
- 验证方法：
  1. 测试环境把 `maintenance_schedule` 写成非法 JSON 再调 `public_guest_landing` →
     应正常返回（旧值或拒绝写入），且前端不放行；
  2. 断网/拦截 `public_guest_landing` 首屏请求 → 页面停在“服务暂时不可用”，
     不出现登录表单；
  3. 正常关闭维护后 60 秒内页面自动恢复（回归）。
- 需要 SQL：是（校验触发器/约束迁移）。需要部署：前端部署 + 迁移 apply。

### P1

**P1-1 — 维护隔离不能只靠前端：先给登录与高危写路径加服务端门禁（分阶段）**

- 背景：见 §2.6。完整服务端隔离是大工程，本项先做最小可用闭环，后续再扩。
- 改哪里：
  - 新增 `public.maintenance_active()`（复用 `public_guest_landing_data()` 的
    计划优先规则，`SECURITY DEFINER`、`set search_path=''`）；
  - 阶段一（登录面）：`username-login` Edge Function 与 `admin-account` 的
    `admin_login` 在维护生效时拒绝**非管理员**登录（管理员仍放行，否则无人能关维护；
    匿名游客不受影响因为游客不走登录）。`supabase.auth` 原生注册/登录无法在 SQL 层拦截，
    需在文档中明示这一边界。
  - 阶段二（写路径）：在用户写操作集中的公开 RPC 入口加 `maintenance_active()` 检查
    （先排优先级：发帖/动态、私信、评论、点赞等；管理类 RPC 本就只允许管理员，可豁免）。
- 验证方法：维护开启后，用浏览器控制台直接 `supabase.rpc(...)` 调一个已加门禁的写 RPC →
  应报维护中错误；管理员同操作应成功；原生 App 内同操作应被拦（发版后）。
- 需要 SQL：是（新函数 + 各 RPC 加检查）。需要部署：迁移 + Edge Function 部署 + 原生 App 发版。
  注：本项工作量大，需用户单独点选分阶段范围，不宜塞进一次小批。

**P1-2 — 堵静态页面旁路 `/signature/`、`/realworld/`**

- 改哪里：`public/signature/index.html` 与 `public/realworld/index.html` 各加一段
  首屏小脚本：fetch 同源 Supabase 的 `public_guest_landing`（用公开 anon key，
  与主站 `src/lib/supabase.ts` 同款配置），`maintenance === 'true'` 时整页替换为
  维护提示 + 回首页链接；失败时默认放行并打点（静态页做不到 fail-closed，
  需在注释里写明该取舍）。备选（更彻底但工作量大）：把签名页迁成 React 路由。
- 验证方法：维护开启后直接访问 `https://qianzhi.pw/signature/` 与 `/realworld/` →
  应只见维护提示；关闭后刷新 → 正常可用。另在恢复清单里写明 `/app/*.apk` 直通是有意的。
- 需要 SQL：否。需要部署：前端部署（静态文件随主站发布）。

**P1-3 — Shell 层 effect 加维护守卫（在线数失真 + 无谓订阅）**

- 改哪里：qznb `src/App.tsx`，在以下 effect 的守卫里加
  `siteConfig?.maintenance === 'true'` 时直接 return 并清理已有订阅/定时器：
  通知/私信 Realtime 订阅（`:840` 起）、登录弹窗公告拉取（`:~1272`）、
  登录态 Presence（`:1566`）、游客 Presence（`:1575`）、在线心跳（`:~1593`）、
  App 更新检查（`:618`）。注意依赖数组要加上 `siteConfig?.maintenance`，
  使开关切换时 effect 能重建/清理。
- 验证方法（线上点按，维护开启、已登录态）：
  1. 浏览器 Network/WS 面板：不应再有 `member_presence` upsert 与
     `notification-badge-*` 频道订阅；`board_messages` 弹窗查询不应发出；
  2. 新后台在线人数：维护页访客不再计入游客在线，挂机登录用户不再计入在线；
  3. 关闭维护后刷新，订阅与心跳恢复正常，私信实时提醒可用（回归）。
- 需要 SQL：否。需要部署：前端部署。

**P1-4 — 设置页开关显示生效值，而非原始手动值**

- 改哪里：旧后台 `src/pages/admin/Settings.tsx:374-387` 与新后台
  `src/views/admin/settings/index.vue:140-150` 的开关文案/状态，改为显示
  `AdminSystemCenter.parseMaintenance()`（旧）/ `system/index.vue:590` 同款逻辑
  （新）算出的生效态；手动开关旁加提示文案：计划启用时注明“定时计划优先于手动开关，
  计划结束后以手动为准/直接关闭（以 SQL 规则为准）”。
  另：`023` 注释“取消计划后恢复手动开关”与 SQL“窗口外恒 false”的措辞差异应在
  设置页用一句话写清，避免管理员误判。
- 验证方法：手动关 + 计划窗口内 → 开关区显示“计划维护进行中”；手动开 + 计划已过窗口
  未取消 → 显示“正常开放（计划已结束，手动开关被计划覆盖）”或等效文案。
- 需要 SQL：否。需要部署：前端部署（两仓各一处）。

**P1-5 — 裁决订阅限流的 IP 转发疑点（生产只读核对 + 可能的 Edge Function 改动）**

- 改哪里（先核对，再决定改不改）：
  1. 生产只读：查 `maintenance_notify_email_rate_limit` 触发器与
     `maintenance_private.notify_subscription_attempts` 近期行，确认触发器是否还在、
     近 24 小时是否有写入；
  2. 用两个不同出口 IP 的测试邮箱各连续登记 21 次（新邮箱每次换地址，或退订后重登），
     看第 21 次是否被限、另一 IP 是否受影响；
  3. 若证实是 Edge 出口 IP 共享限额：在 `maintenance-subscribe` Edge Function 里把
     入站请求的 `cf-connecting-ip` 读出来，以请求头方式转发给 PostgREST 客户端
     （`createClient` 的 `global.headers`），使触发器按访客 IP 分组；
     若证实触发器在生产已被移除/改写，则以生产定义为准、同步仓库。
- 验证方法：见上（2）；另回归一次正常登记全流程（登记 → 确认邮件 → 点确认 → 已确认）。
- 需要 SQL：视核对结果而定（可能不需要）。需要部署：若改 Edge Function 需重新部署
  `maintenance-subscribe`（并补仓库记录）。

**P1-6 — `pwReset` 旁路定性并补注释**

- 改哪里：qznb `src/App.tsx` `pwReset` 分支（`:~1770`）补注释，说明密码重置在维护期间
  有意放行（找回密码不应被维护挡住），并把该决定记入 DESIGN.md 维护章节（P2-5）
  与恢复清单。若用户决定改为拦截，则把该分支移到维护检查之后。
- 验证方法：维护开启时点密码重置邮件链接 → 按定性结果应显示改密页（放行）或维护页（拦截），
  与注释一致。
- 需要 SQL：否。需要部署：前端部署（仅注释/文案时可随下一批带上）。

### P2

**P2-1 — 去掉 `already` 枚举（或明确接受）**

- 改哪里：qznb-admin `maintenance-subscribe/index.ts` 对 `already:true` 与新登记返回
  同文案（“已登记，请去邮箱点确认链接”）；前端 `App.tsx:401` 起的 `subscribe()` 相应
  合并两种成功文案。注意：`already` 路径本来就不重发确认邮件，改文案不影响投递。
- 验证方法：对已登记邮箱重复提交 → 文案与新登记一致，无法区分。
- 需要 SQL：否。需要部署：Edge Function + 前端部署。

**P2-2 — 并发重复登记竞态：23505 转 `already`**

- 改哪里：qznb-admin `maintenance-subscribe/index.ts`：`submitError` 为唯一冲突
  （code `23505`）时，按邮箱重读一行，读到即返回 `{ok:true, already:true}`；
  或在 `submit_maintenance_subscription` 内用 `INSERT ... ON CONFLICT (email) DO NOTHING`
  + 重读。任选其一。
- 验证方法：同一邮箱并发提交两次 → 一次 `ok`、一次 `already`，无 500。
- 需要 SQL：视方案而定。需要部署：Edge Function 或迁移。

**P2-3 — 确认 token 加有效期**

- 改哪里：qznb-admin 仓新迁移：`maintenance_notify_emails` 加 `token_expires_at`
  （新登记/重新激活时写 `now() + interval '7 days'`），`public_confirm_maintenance_subscription`
  校验过期（过期返回“链接已过期，请重新登记”）；前端确认页文案不变。
  注意：旧行（已回填确认的）不受影响；`maintenance-notify` 的退订链接 token 同列，
  退订是否设过期需一并决定（建议退订链接不过期，或与确认同有效期——由用户定）。
- 验证方法：手工把测试行的 `token_expires_at` 改成过去 → 点确认链接 → 应报过期。
- 需要 SQL：是。需要部署：迁移 apply + 前端（文案如有变）。

**P2-4 — 成文的恢复清单（关维护 → 发通知 → 核对）**

- 改哪里：写进新后台“维护订阅”页签旁的提示文案 + DESIGN.md 维护章节（P2-5）：
  关开关 → 等 60 秒/刷新 → 游客态核对维护页消失 → 点“发送恢复通知”并核对 sent/failed →
  核对在线人数 → 确认通行码开关去留。另注明：恢复通知发完即删行，重开维护再关不会重发。
- 验证方法：按清单走一遍真实恢复演练（可用测试邮箱登记并确认后演练）。
- 需要 SQL：否。需要部署：前端部署（文案）。

**P2-5 — DESIGN.md 补“维护模式”一节**

- 改哪里：qznb `DESIGN.md` 新增一节，写清：开关四键与计划优先规则、生效值计算位置、
  前端门禁位置与豁免路由（确认/退订、一键下线、`/admin`、密码重置的定性）、
  通行码流程、订阅确认流程、恢复清单、已知边界（纯前端、原生 App 与 API 直调不受约束、
  静态页旁路现状）。
- 验证方法：文档评审通过即可。
- 需要 SQL：否。需要部署：否。

**P2-6 — 订正 `20261220030100` 迁移头的错误注释**

- 改哪里：该迁移已应用，**不要改文件本身**；在后续任一维护相关迁移或审计记录里写明：
  “自选 token 直插”的说法已被第 2/3 批复核证伪（token 列无 INSERT 授权且 NOT NULL 无默认值），
  该迁移是纵深防御而非漏洞修复。
- 验证方法：记录可查即可。需要 SQL：否。需要部署：否。

**P2-7 — 重新核对 PR #1175 旧后台删除是否已上线**

- 改哪里：先 `git fetch` 后核对 `origin/main` 是否还有 `src/pages/Admin.tsx` /
  `src/pages/admin/*` 与 `/admin` 的 `AdminLogin` 分支；若已删，验证维护期间访问
  `https://qianzhi.pw/#/admin` → 应显示维护页（未登录）而非旧登录表单；
  若未删，立项执行删除。
- 验证方法：线上点按 + 仓库文件清单。需要 SQL：否。需要部署：视核对结果而定。

**P2-8 — Edge Function 源码与部署收敛（审计 E 的延续）**

- 改哪里：`maintenance-subscribe` / `maintenance-notify-single` 源码只在 qznb-admin 仓，
  在 qznb 仓 `supabase/functions/` 下留 README 指针或在审计仓库记一笔；
  给 Edge Function 加 CI 部署步骤，使仓库版本与线上版本可核对。
- 验证方法：CI 跑通一次 + 线上函数版本与仓库一致。需要 SQL：否。需要部署：CI 配置。

**P2-9 — 防漂移回归断言（两条，成本低）**

- 改哪里：
  1. `scripts/check-admin-security.mjs`（目前 0 处提到 maintenance）加断言：
     `public_guest_landing` 返回含 `maintenance_access_codes_enabled` 布尔键；
     `submit_maintenance_subscription` 函数体内不存在“聚合 SELECT 后直接用 FOUND”
     的模式（或直接跑 §P0-1 的三步行为断言）；
  2. `maintenance_msg` 若将来在任何地方用 innerHTML 渲染，加一条 grep 断言拦截。
- 验证方法：`npm run` 对应检查脚本通过；故意改坏一处应能拦截。
- 需要 SQL：否。需要部署：否（检查脚本随仓库走）。
