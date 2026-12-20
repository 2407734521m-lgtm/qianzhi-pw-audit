# 第 2、3 批独立复核记录（GPT 第一轮 + 栀只读再核，2026-12-20 08:45–09:05 CST）

- 范围：只读复核。未改生产库、未改 GitHub 文件、未改 Edge Function、未发邮件、未建测试问答会话、未做利用验证。
- GPT 第一轮结论：① P0 通过（只读），② 静态通过、线上交互未验，③ 生产回读通过，但 C-05 攻击路径需更正、C-08 归属残余风险需单列。
- 栀再核：下述每项均用生产库只读 SQL / GitHub API 重新核对过，不是只信 GPT 的说法。

## ② 第 2 批：静态复核通过（当前 main HEAD 925e1dc9）

- Chat.tsx（4610 行）：MESSAGE_COLUMNS 出现 5 次，select('*') 0 次；首屏与向上分页仍每页 50 条，增量与单条刷新同走显式列。
- App.tsx：维护校验 30 * 1000（:1486），站点配置刷新 60_000（:1515）。
- Friends.tsx：断线兜底 60_000，无 15000 残留，有 visibility 检查。
- Home.tsx：member_directory lim: 50。
- types/message.ts：MESSAGE_COLUMNS 定义存在，与 ChatMessage 12 列一致。
- 注意：GPT 称“当前 main 是 618f891a、比 cb2f6eed 多 11 提交”，那是它核对时的快照；栀再核时 main 已到 925e1dc9，结论仍成立，未被后续提交覆盖。
- 未验：长会话真机分页、降频后实时性、用户体验。部署成功不能替代交互验收。

## ③ 第 3 批：生产回读通过，三条迁移均在

- list_migrations：20261219185113 20261220_forward_chat_mute_guard、20261219185120 20261220_maintenance_notify_insert_admin_only、20261219185125 20261220_couple_quiz_completed_immutable。
- PR #1162 合并提交 f61c2289（GPT 核对；栀未在本轮重查 PR 页）。

### C-04 转发禁言门控：有效（静态）
- forward_chat_message：SECURITY DEFINER，owner postgres，SET search_path TO ''，函数体内有 `if not public.member_moderation_allows('chat') then raise ... 42501`。
- member_moderation_allows：SECURITY DEFINER；未登录 / scope 不合法返回 false；存在未撤销、未到期的 chat_mute 或 interaction_suspend 时返回 false。
- EXECUTE 只给 authenticated（+ postgres/service_role），无 anon。
- 未做：未拿一次性禁言测试账号实调验证 42501，不能称运行时实测通过。

### C-05 维护订阅收紧：有效，但原攻击路径描述错误，现更正
**更正（GPT 提出，栀已用生产库逐项核实）：原记录称“攻击者可自选 token 直插 + 调公开确认 RPC 自行确认，全程不用收确认邮件”——该路径没有权限证据支持，改为“未证实”。**
核实证据：
- maintenance_notify_emails 列授权：anon / authenticated 的 INSERT 只有 email 一列；token 列无 INSERT 权限。
- token 列 NOT NULL、无默认值；表上唯一的 BEFORE INSERT 触发器是 maintenance_notify_email_rate_limit（限速），不生成 token。
- submit_maintenance_subscription（SECURITY DEFINER）：token 由服务端 gen_random_uuid() 生成，insert (email, token)；直接插只给 email 会因 token NOT NULL 失败，直接插带 token 会因无 token 列 INSERT 权限失败。
- 20261220030100 新迁移只改了 RLS 策略 mne_ins（改为仅 authenticated 管理员直插），未改列授权；列授权的收紧早在 2026-10-31 的 034_harden_maintenance_notify_subscriptions（撤销整表 INSERT、只授 email 列 INSERT）。
- 因此第 3 批的收紧仍是有效的纵深防御（堵住了 RLS 层面的 anon 直插口子），但不应描述为“已证实的漏洞修复”。
- mne_ins 现状回读：roles={authenticated}，with_check=(my_role() = ANY (ARRAY['admin','super_admin']))，与第 3 批记录一致。

**新增疑点：限速 IP 转发（待核查，未证实）**
- 限速触发器 maintenance_private.enforce_notify_subscription_rate_limit()（SECURITY DEFINER）读 request.headers 的 cf-connecting-ip；缺失或非法时报 42501；按 IP 统计 15 分钟内 ≥20 次拦截，写 maintenance_private.notify_subscription_attempts。
- submit_maintenance_subscription 本身不读 IP；限速只在 INSERT 触发时按当时请求的 headers 分组。
- 正常订阅走 maintenance-subscribe Edge Function 调该 RPC；Edge Function 是否把访客原始 cf-connecting-ip 转发给 PostgREST，仓库里无源码可查（见下条），数据库侧无法证实。两种可能：转发了则按访客 IP 限速，正常；没转发则按 Edge Function 出口 IP 分组（共享限额），或缺失时直接 42501。
- 过去 24 小时 notify_subscription_attempts 为 0 条：无成功登记可佐证，未发现共享限额的实际损害，也未证明转发正常。
- 核查方式（需用户点头再做）：读已部署 Edge Function 的代码，或用一次性邮箱做一次真实订阅看是否成功 / 限速记录是否按访客 IP 写。不要在无授权时发测试邮件。

**新增确认：maintenance-subscribe 源码不在 qznb/main（栀已核实）**
- GitHub git tree（main HEAD 925e1dc9，1567 个路径）：含 "maintenance-subscri" 的路径为 0 条；supabase/functions/ 下只有 15 个目录，无 maintenance-subscribe，也无 maintenance-notify-single；maintenance-notify 只有 index.ts。
- GPT 称生产存在 maintenance-subscribe version 1、maintenance-notify ACTIVE version 13：栀手头无 Edge Function 版本查询工具，未独立核实版本，只确认源码缺失这一项。版本核对与源码找回列入第 9 批漂移清单。

### C-08 已完成问答不可覆盖：有效，但不是会话所有权保护
- couple_quiz_submit：SECURITY DEFINER，owner postgres，SET search_path TO ''；upsert 条件已是 `where public.couple_quiz_sessions.status <> 'completed'`，旧 `or excluded.status='completed'` 分支不存在。
- 残余风险（GPT 提出，栀已核实函数体）：函数全程无 auth.uid() / 归属检查，EXECUTE 开给 anon + authenticated；知道会话 UUID 的调用者可改写 in_progress 会话的答案、进度，甚至抢先提交 completed，导致真正参与者无法继续更新。UUID 是客户端生成的随机值，不可猜，但一旦泄露（分享链接、后台可见）即无第二道防线。
- 这符合第 3 批“已完成不可覆盖”的范围，不能描述为“问答会话已防他人篡改”。完整归属保护（编辑凭证 / 所有权绑定）需独立设计、用户定夺后另立项。
- 未做：未建测试问答会话，未执行覆盖测试。

## 总验收状态（①–③第一轮独立复核完成）

| 批次 | 判定 | 尚缺内容 |
| ---- | ---- | ---- |
| ① P0 | 只读复核通过 | 成员实测、触发器主动拦截、回滚演练待授权；迁移补档留第 9 批 |
| ② 性能 | 静态复核通过 | 长会话真机、轮询实时性实测 |
| ③ 安全 | 生产回读通过，C-05 描述已更正 | C-04 拦截实测；C-05 限速 IP 转发核实；C-08 会话归属风险另行定夺；maintenance-subscribe 源码漂移列入第 9 批 |

- 第 4 批仍按用户要求留给另一边（审计侧聊）处理，本轮不介入。
- 本记录文件：goals/qianzhi-pw/hidden_files/audit-batch2-3-rereview-20261220.md
- 第 3 批记录已同步更正：goals/qianzhi-pw/hidden_files/audit-batch3-record.md（C-05 改为未证实 + 限速疑点 + C-08 归属风险）。
