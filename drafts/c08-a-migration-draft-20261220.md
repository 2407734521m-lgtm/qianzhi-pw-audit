# C-08-A 实施方案草案 v2（审查用，未执行）

- 决定：2026-12-20 用户选 A——首次提交由服务端铸造答题人 token。
- 状态：v2 草案待第二轮审查。**生产迁移暂不执行**，前端也不改，等审查通过再交给开发者实施。
- 配套 SQL 草案 v2：同目录 `c08-a-draft.sql`（未执行）。
- P0-1 不在本文范围内：一致性整改 2026-12-20 11:35 已全部落地（主站 PR #1180、新后台 PR #35），只跟踪其仓库对齐成果，不再重复修生产函数。

## 0. v1 → v2 修改差异（第一轮审查 10 项逐项落实）

1. **pgcrypto schema 已核实并修正**：生产实查 `pgcrypto` 在 `extensions` schema，`gen_random_bytes` / `digest` 均在 `extensions` 下。v1 草案无限定调用在 `search_path=''` 下会在运行时报 function does not exist——这是 v1 的实质 bug，已改成 `extensions.gen_random_bytes` / `extensions.digest`，其余函数一律 `pg_catalog.` 限定。
2. **首次铸造只允许 in_progress**：无 token 首建 `completed` 返回 `mint_requires_in_progress`，不许绕过进度阶段一步到位完成。
3. **前端按 session id 串行化请求队列**：见 §3，token 在队列任务内读取、铸造完成后再放行下一条。
4. **completed 提交前等待防抖保存**：见 §3，`flushPendingSave()` 先清 700ms 定时器、立即执行并 await 最后一次保存，再发 completed。
5. **token 长度与十六进制格式验证**：服务端先验 `char_length = 64` 且 `~ '^[0-9a-f]{64}$'`，不合规直接 `invalid_token`，不进 digest；前端发送前同款校验，不合规视为 token 丢失走重开流程。
6. **代理首次铸造响应丢失**：只在“无 token + 本次是铸造请求 + 传输失败（无响应）”三条件同时满足时自动换新 session id；本地答案保留（payload 由 state 重建）；每轮答题最多自动重试 2 次铸造，超限即显示错误停下。明确的 `{ok:false}` 响应绝不触发换 id；token 已知后的传输失败只重试同一 session id。
7. **NOTIFY**：迁移末尾 `notify pgrst, 'reload schema'`，PostgREST 刷新 schema 缓存。
8. **函数 owner / 权限 / 旧签名残留已核查**：见 §1，生产现只有一个 9 参数版，无残留多载；owner 为 postgres，SECURITY DEFINER，EXECUTE 授 anon / authenticated / postgres / service_role。
9. **回归测试扩充**：见 §4，新增首次 completed、保存与完成并发、代理响应丢失、错误 token、超长 token 等。
10. **回滚方案**：见 §5，回滚绝不恢复旧的 9 参数无归属校验函数，改为写入口桩化 + 保留 token 列。

## 1. 调用链与生产实查（2026-12-20 只读核对）

- 写入口只有一个：`couple_quiz_submit`（SECURITY DEFINER，EXECUTE 授 anon + authenticated，体内无任何归属校验）。
- 读入口只有一个：`couple_quiz_admin_list`（函数内校验 super_admin，纯只读，30 秒轮询）。
- 没有创建会话、没有获取会话的 RPC。会话 id 是答题人浏览器 `crypto.randomUUID()` 生成，存 localStorage `couple-quiz-session-id`（love 站 `src/utils/submitQuiz.ts`）。
- 答题站每答一题 `saveProgress`（700ms 防抖）发 `in_progress`，进契合度页 `submitQuiz` 发 `completed`；两次提交全是 fire-and-forget，失败静默吞掉。
- 双通道：先 POST `api.qianzhi.pw` 代理，失败再 POST Supabase 直连，同一 anon key、同一 body。anon key 是公开的 publishable key，绝不能当凭证；token 校验必须放在 RPC 函数体内，两通道才同时生效。
- 表直连已死：`couple_quiz_sessions` RLS 开、无策略、表权限已收回，直连一律被拒。缺口只在 submit 这一条 RPC。
- 旧数据（聚合只读）：全表 7 行，全部 `in_progress`，0 行 completed，最早 2026-12-05，最晚 2026-12-06。7 行全部冻结，不补发 token，不删，管理端仍可见。
- 出题人密钥没有挂载点：出题人侧现在没有任何 per-session 写操作，创建会话的是答题人浏览器，唯一读口已有超管门控。本方案只做答题人 token；出题人密钥只在将来新增管理动作（吊销/删除会话）时才需要，不在 C-08-A 范围内。
- 函数 owner 与残留核查（生产只读）：
  - `couple_quiz_submit` 现仅 1 个重载（9 参数 void 版），owner `postgres`，`SECURITY DEFINER`，无旧签名残留——残留风险在迁移后产生（若忘删旧版），草案用先 DROP 堵住。
  - `pgcrypto` 在 `extensions` schema；`gen_random_bytes(integer)` 与 `digest(text,text)` / `digest(bytea,text)` 均在 `extensions` 下。
  - `submit_maintenance_subscription` 的生产修复版是另一条线已确认的事实，与本草案无关。
- 迁移归属核查（用户建议放 qznb 主仓）：
  - qznb 主仓本地工作区已过期（HEAD e895dff，behind origin/main 18 提交，最新迁移文件停在 20261121），本地 127 个迁移文件里 0 个 couple_quiz，不能以本地为准。
  - qznb-admin 仓无 migrations 目录；第 3 批迁移文件（`couple_quiz_completed_immutable`）在 qznb、qznb-admin、qznb-couple-quiz-admin 三处工作区均不存在；生产 `schema_migrations` 只有时间戳版本号，无法按名映射。
  - 结论：单权威源目前未闭环。实施前须先在 origin/main 上定位第 3 批文件；若 origin/main 上也没有，须先把第 3 批（及原始 20261205213000）补档进 qznb 主仓，再接本迁移；新迁移文件名时间戳须先 fetch origin/main 核对最新迁移再编号。qznb-admin 不重复维护同一份迁移。

## 2. 数据库迁移草案（见 c08-a-draft.sql）

- 加两列：`responder_token_hash bytea`（只存 SHA-256 哈希）、`responder_token_created_at timestamptz`；旧行两列为 NULL。
- 新签名：`couple_quiz_submit(..., p_token text default null)`，返回 `jsonb`。**旧的 9 参数 void 版必须先 DROP**，否则它仍可被调用、绕过 token 校验（PostgREST 按参数匹配，旧签名留着就是一条旁路）。
- 铸造（行不存在）：仅当 `p_status = 'in_progress'` 才铸造；服务端 `extensions.gen_random_bytes(32)`（256 bit）取 hex，`extensions.digest(token,'sha256')` 存库，明文只在本次返回里给一次。调用方自带 token 来建行的一律拒绝（`unexpected_token`），token 只能由服务端铸造。
- 原子性：`pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtext(p_id::text))` 把同一会话 id 的并发首次创建串行化；再加 `INSERT ... ON CONFLICT DO NOTHING` 兜底；FOUND 用完立刻存进布尔变量（P0-1 的教训）。
- 行已存在：hash 为 NULL → `session_frozen`（旧 7 行）；token 格式不合规（非 64 位小写十六进制，含超长）或哈希不匹配 → `invalid_token`；`completed` → `already_completed`，也不许回退成 `in_progress`。
- 更新时 `to_name` / `from_name` 冻结不再改写；其余校验口径与生产现版一致（status 白名单、answers 数组 ≤30 条且 <64KB、名字 ≤50、current_index 0..30、total_seconds 0..86400）。
- 认证类失败一律返回 jsonb `{ok:false, error:...}`，不 raise，使两通道响应协议完全一致；输入格式校验仍沿用现版的 raise。
- `couple_quiz_admin_list` 不改：显式列清单不含新加的两列，管理端拿不到 token 明文也拿不到哈希，回归断言须覆盖这一点。
- 权限：新函数显式 `revoke ... from public` 再 `grant execute to anon, authenticated`。
- 结尾 `notify pgrst, 'reload schema'`。

## 3. 前端改造方案（love 站 xiaochen-quiz，`src/utils/submitQuiz.ts` + `src/App.tsx`）

- 新增 `TOKEN_KEY = 'couple-quiz-session-token'`，与 session id 配对存 localStorage；`getSessionToken / setSessionToken / clearSessionToken` 与 `getSessionId` 同款写法；`resetSessionId()` 必须同时清 token。
- **按 session id 串行化的请求队列**：模块内维护一条 promise 链与它归属的 session id；每次提交先入队，任务执行时才读当前 token（铸造任务存 token 后再放行下一条），session id 变化（重开）时旧链作废、建新链。规则：铸造、保存、完成三类请求对同一 session id 严格有序，绝不并发；不同 session id 不共链。
- **completed 前等待防抖保存**：新增 `flushPendingSave()`——清掉 700ms 定时器，把待执行的最后一次进度保存立即执行并返回其 promise；`App.tsx` 的 score 步骤 effect 先 `await flushPendingSave()` 再调 `submitQuiz` 发 completed；completed 本身也进队列排在保存之后。
- 请求体加 `p_token`；响应改为读 JSON：
  - `{ok:true, minted:true, token}` → 立即存 token，再继续；
  - `{ok:false, error}` → 应用层错误，**不触发通道 fallback**（换通道也一样错），直接走错误提示；
  - 只有网络错误/超时/非 2xx 才走现有双通道 fallback。
- **铸造响应丢失处理**：同时满足三条件才自动换新 session id——（a）本地无 token、（b）本次请求是铸造请求（`p_token` 为 null）、（c）传输失败且无响应体；换 id 后用本地 state 重建 payload 重提，本地答案保留；每轮答题最多自动重试 2 次铸造，超限即显示错误停下，不再自动换。明确的 `{ok:false}`（`invalid_token` / `session_frozen` / `already_completed` / `mint_requires_in_progress`）绝不触发换 id；token 已知后的传输失败只重试同一 session id，不换 id。
- 错误不再静默：`postToBackend` 改为可返回错误，`App.tsx` 接一个保存失败提示（例如“保存失败，请刷新重试；答案仍在本地”），并给“重新开始”入口（新 session id + 清 token，用本地备份重提）。
- Token 发送前格式校验：不符合 `^[0-9a-f]{64}$` 视为 token 丢失，走重开流程，不发请求。
- 部署顺序：后端迁移与前端必须同批上线。先上后端，旧前端无 token 会被拦；先上前端，旧函数不认 `p_token` 参数会报函数不存在。两边不能分开发。
- 部署期间正在答题的会话：旧前端 + 新后端组合下进行中会话会保存失败并提示重开，属于一次性迁移成本；维护模式现正开着，答题流量极低，窗口内影响可控。

## 4. 安全验收清单（回归测试，全部要在测试环境先跑）

1. 无 token 提交新 id 且 `in_progress` → 铸造成功，一次返回明文 token；再调管理端列表，输出里无 token 字段。
2. 无 token 首次提交 `completed` → `mint_requires_in_progress`，不建行。
3. 无 token 提交已存在的新会话 id → `invalid_token`；错 token、跨会话 token 同理。
4. 超长 token（如 10,000 字符）、大写十六进制、非十六进制 → `invalid_token`，不报 500、不进 digest。
5. 并发两次首次创建（同一 id）→ 恰好一个拿到 token，另一个被拒绝，不出现双 token。
6. 保存与完成并发：防抖保存未完成时进 score 页 → completed 等待保存完成后再发，顺序无乱序、无丢答案。
7. 代理首次铸造响应丢失（模拟超时无响应）→ 自动换新 session id、答案保留、最多重试 2 次；第 3 次失败显示错误停下；明确 `{ok:false}` 不触发换 id。
8. 旧 7 行会话任意写入 → `session_frozen`；管理端仍可见。
9. 已完成会话覆盖、completed → in_progress 回退 → `already_completed`。
10. 建行后改 `to_name` / `from_name` → 更新后值不变。
11. 匿名直连表 SELECT / INSERT → 仍被拒绝（不变）。
12. 双通道：代理与直连同一 body、同一响应协议；应用层错误不触发 fallback。
13. 重复提交同一进度 → 无副作用（现版 upsert 语义保留）。
14. Token 丢失（清 localStorage）→ 该会话不可恢复，界面提示重开，不静默丢答案。

## 5. 回滚方案（绝不恢复旧 9 参数函数）

- 前置快照（apply 前）：记录 `couple_quiz_sessions` 行数与最新 `updated_at`；需要时用 pg_dump 单表备份。
- 回滚不删列、不删哈希：删了就毁掉已铸造的 token，堵死向前修复的路。
- 回滚迁移（单独的新迁移文件，绝不编辑已应用的迁移）：把 `couple_quiz_submit`（10 参数 jsonb 版）函数体替换为桩，一律返回 `{ok:false, error:'quiz_disabled'}`，不写表。
- 前端保持 C-08-A 版（它会把 `{ok:false}` 显示给用户），不要把前端回滚到旧的静默吞错版。
- 验证：submit 返回 `quiz_disabled`；`admin_list` 仍可读；维护模式状态不动。
- 之后只向前修复，不重开无归属校验的写入入口。

## 6. 本轮测试结果（只读核对，未动生产库）

- 生产只读查询通过：`pgcrypto` 在 `extensions` schema；`gen_random_bytes` / `digest` 均在 `extensions` 下；`couple_quiz_submit` 现仅 1 个重载，owner `postgres`，SECURITY DEFINER，EXECUTE 授 anon / authenticated / postgres / service_role；生产 `schema_migrations` 含 8 个 20261220* 版本号。
- 迁移来源核查：qznb 本地工作区过期（HEAD e895dff，behind origin/main 18 提交），其 127 个迁移文件里 0 个 couple_quiz；qznb-admin 无 migrations 目录；第 3 批文件三处工作区均不存在——单权威源未闭环（见 §1），这是本次最大待办。
- SQL 语法未在本机验证：本机无 psql / pglast / sqlparse / pgsql-parser，无法做解析级检查；草案只做了人工结构核对（括号与 dollar-quoting 配对、无限定 pgcrypto 引用已清零，见下）。实施前必须在测试库跑一遍迁移 + §4 回归，跑通才可提生产。
- 人工核对：代码中的无限定 `gen_random_bytes` / `digest(` 调用已清零（grep 剩余 2 处均为注释提及）；`extensions.` 限定 4 处；`begin` / `commit` 配对；`$function$` 开闭配对；括号 40/40 配对。

## 7. 剩余风险

1. **单权威源未闭环**：第 3 批文件在 origin/main 上是否存在还没查（本地工作区过期，不能代查）；若不存在，须先补档，否则新迁移无 repo 祖先。
2. **SQL 未跑过测试库**：语法与行为（含咨询锁、ON CONFLICT 兜底、NOTIFY）均未经真实 Postgres 验证；实施前必须在测试库全跑 §4。
3. **铸造响应丢失的孤儿会话**：换 id 重提后旧 id 的行可能已存在（in_progress 孤儿行），管理端会多一条未完成记录，需接受或后续清理。
4. **部署窗口**：后端与前端必须同批上线，窗口内旧前端 + 新后端组合会保存失败（有提示重开）；维护模式开着，答题流量极低，影响可控但不为零。
5. **Token 丢失即会话作废**：清 localStorage / 换设备后旧会话不可恢复，是设计取舍，不是 bug，需在界面文案里说清。
