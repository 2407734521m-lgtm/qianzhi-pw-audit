# C-08-A 实施方案草案（审查用，未执行）

- 决定：2026-12-20 用户选 A——首次提交由服务端铸造答题人 token。
- 状态：草案待审查。**生产迁移暂不执行**，前端也不改，等审查通过再交给开发者实施。
- 配套 SQL 草案：同目录 `c08-a-draft.sql`（未执行）。
- P0-1 不在本文范围内：一致性整改 2026-12-20 11:35 已全部落地（主站 PR #1180、新后台 PR #35），只跟踪其仓库对齐成果，不再重复修生产函数。

## 1. 调用链实查（2026-12-20 只读核对）

- 写入口只有一个：`couple_quiz_submit`（SECURITY DEFINER，EXECUTE 授 anon + authenticated，体内无任何归属校验）。
- 读入口只有一个：`couple_quiz_admin_list`（函数内校验 super_admin，纯只读，30 秒轮询）。
- 没有创建会话、没有获取会话的 RPC。会话 id 是答题人浏览器 `crypto.randomUUID()` 生成，存 localStorage `couple-quiz-session-id`（love 站 `src/utils/submitQuiz.ts`）。
- 答题站每答一题 `saveProgress`（700ms 防抖）发 `in_progress`，进契合度页 `submitQuiz` 发 `completed`；两次提交全是 fire-and-forget，失败静默吞掉。
- 双通道：先 POST `api.qianzhi.pw` 代理，失败再 POST Supabase 直连，同一 anon key、同一 body。anon key 是公开的 publishable key，绝不能当凭证；token 校验必须放在 RPC 函数体内，两通道才同时生效。
- 表直连已死：`couple_quiz_sessions` RLS 开、无策略、表权限已收回，直连一律被拒。缺口只在 submit 这一条 RPC。
- 旧数据（聚合只读）：全表 7 行，全部 `in_progress`，0 行 completed，最早 2026-12-05，最晚 2026-12-06。7 行全部冻结，不补发 token，不删，管理端仍可见。
- 出题人密钥没有挂载点：出题人侧现在没有任何 per-session 写操作，创建会话的是答题人浏览器，唯一读口已有超管门控。本方案只做答题人 token；出题人密钥只在将来新增管理动作（吊销/删除会话）时才需要，不在 C-08-A 范围内。

## 2. 数据库迁移草案（见 c08-a-draft.sql）

- 加两列：`responder_token_hash bytea`（只存 SHA-256 哈希）、`responder_token_created_at timestamptz`；旧行两列为 NULL。
- 新签名：`couple_quiz_submit(..., p_token text default null)`，返回 `jsonb`。**旧的 9 参数 void 版必须先 DROP**，否则它仍可被调用、绕过 token 校验（PostgREST 按参数匹配，旧签名留着就是一条旁路）。
- 铸造（行不存在）：服务端 `gen_random_bytes(32)`（256 bit）取 hex，`digest(token,'sha256')` 存库，明文只在本次返回里给一次。调用方自带 token 来建行的一律拒绝（`unexpected_token`），token 只能由服务端铸造。
- 原子性：`pg_advisory_xact_lock(hashtext(p_id::text))` 把同一会话 id 的并发首次创建串行化；再加 `INSERT ... ON CONFLICT DO NOTHING` 兜底；FOUND 用完立刻存进布尔变量（P0-1 的教训）。
- 行已存在：hash 为 NULL → `session_frozen`（旧 7 行）；缺 token、错 token、跨会话 token → `invalid_token`；`completed` → `already_completed`，也不许回退成 `in_progress`。
- 更新时 `to_name` / `from_name` 冻结不再改写；其余校验口径与生产现版一致（status 白名单、answers 数组 ≤30 条且 <64KB、名字 ≤50、current_index 0..30、total_seconds 0..86400）。
- 认证类失败一律返回 jsonb `{ok:false, error:...}`，不 raise，使两通道响应协议完全一致；输入格式校验仍沿用现版的 raise。
- `couple_quiz_admin_list` 不改：显式列清单不含新加的两列，管理端拿不到 token 明文也拿不到哈希，回归断言须覆盖这一点。
- 权限：新函数显式 `revoke ... from public` 再 `grant execute to anon, authenticated`。

## 3. 前端改造方案（love 站 xiaochen-quiz，`src/utils/submitQuiz.ts` + `src/App.tsx`）

- 新增 `TOKEN_KEY = 'couple-quiz-session-token'`，与 session id 配对存 localStorage；`getSessionToken / setSessionToken / clearSessionToken` 与 `getSessionId` 同款写法；`resetSessionId()` 必须同时清 token。
- 请求体加 `p_token`；响应改为读 JSON：
  - `{ok:true, minted:true, token}` → 立即存 token，再继续；
  - `{ok:false, error}` → 应用层错误，**不触发通道 fallback**（换通道也一样错），直接走错误提示；
  - 只有网络错误/超时/非 2xx 才走现有双通道 fallback。
- 错误不再静默：`postToBackend` 改为可返回错误，`App.tsx` 接一个保存失败提示（例如“保存失败，请刷新重试；答案仍在本地”），并给“重新开始”入口（新 session id + 清 token，用本地备份重提）。
- 铸造响应丢失的边界：主通道超时时服务端可能已铸造、前端没拿到 token，该 session id 即作废——前端应丢弃旧 id、换新 id 重提（答案在本地 state 里，可重建）。极少数情况下管理端会多一条孤儿会话，接受此代价，不做跨通道 token 找回。
- 部署顺序：后端迁移与前端必须同批上线。先上后端，旧前端无 token 会被拦；先上前端，旧函数不认 `p_token` 参数会报函数不存在。两边不能分开发。
- 部署期间正在答题的会话：旧前端 + 新后端组合下进行中会话会保存失败并提示重开，属于一次性迁移成本；维护模式现正开着，答题流量极低，窗口内影响可控。

## 4. 安全验收清单（回归测试，全部要在测试环境先跑）

1. 无 token 提交新 id → 铸造成功，一次返回明文 token；再调管理端列表，输出里无 token 字段。
2. 无 token 提交已存在的新会话 id → `invalid_token`；错 token、跨会话 token 同理。
3. 并发两次首次创建（同一 id）→ 恰好一个拿到 token，另一个被拒绝，不出现双 token。
4. 旧 7 行会话任意写入 → `session_frozen`；管理端仍可见。
5. 已完成会话覆盖、completed → in_progress 回退 → `already_completed`。
6. 建行后改 `to_name` / `from_name` → 更新后值不变。
7. 匿名直连表 SELECT / INSERT → 仍被拒绝（不变）。
8. 双通道：代理与直连同一 body、同一响应协议；应用层错误不触发 fallback。
9. 重复提交同一进度 → 无副作用（现版 upsert 语义保留）。
10. Token 丢失（清 localStorage）→ 该会话不可恢复，界面提示重开，不静默丢答案。

## 5. 待审查确认的四点

1. 错误形状：认证失败用 jsonb `{ok:false}` 返回（草案写法），还是沿用现版 raise 异常？草案选 jsonb，理由是两通道协议一致。
2. 迁移落点：放哪一仓？qznb / qznb-admin 两仓 migrations 里现无 couple_quiz 文件，原文件在旧 qznb-couple-quiz-admin 工作区；第 3 批迁移文件的落点也待核对。
3. 铸造响应丢失导致孤儿会话：接受“丢弃旧 id、换新 id 重提”的处理，不做找回，是否接受？
4. 出题人密钥与吊销能力：本次不做，留待以后有吊销/删除需求时再立项，是否同意？
