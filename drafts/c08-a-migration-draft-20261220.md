# C-08-A 实施方案草案 v3（审查用，未执行）

- 决定：2026-12-20 用户选 A——首次提交由服务端铸造答题人 token。
- 状态：v3 草案待第三轮审查。**生产迁移暂不执行**，前端也不改，等审查通过再交给开发者实施。
- 配套 SQL 草案 v3：同目录 `c08-a-draft.sql`（未执行）。
- P0-1 不在本文范围内：一致性整改 2026-12-20 11:35 已全部落地（主站 PR #1180、新后台 PR #35），只跟踪其仓库对齐成果，不再重复修生产函数。

## 0. v2 → v3 修改差异（第二轮审查逐项落实）

- **P0-1（旧前端仍能调用）**：`p_token` 去掉 `DEFAULT NULL`，改为必填参数。新前端首次铸造必须明确发送 `p_token: null`；旧前端 9 参数调用无法匹配新函数。新增回归：旧版 9 参数请求必须失败、不建行。
- **P0-2（铸造响应丢失与 fallback 冲突）**：补充 `mint_outcome_unknown` 判定（服务端不新增状态，见 §3）：仅当“本次是新会话首次铸造 + 本地无 token + 主通道传输失败无响应 + 备用通道同请求返回 `invalid_token`”四条件齐时，才废弃旧 id、生成新 id、保留答案重试；普通 `invalid_token`（无前置传输失败）绝不自动换 id。
- **P0-3（完成请求响应丢失）**：有效 token + 已 completed + 本次 `p_status='completed'` → 返回成功确认 `{ok:true, already_completed:true}`，不写任何字段；已 completed 且本次 `in_progress` → 仍返回错误。更新竞态（检查通过后被另一请求完成）重读一行再定性，completed 重试同样按幂等确认处理。
- **Token 与 session id 真正绑定**：单 localStorage 对象 `{sessionId, token}`（见 §3），每次读取校验 sessionId 一致；队列任务捕获入队时的 session id 与会话代次，旧队列晚返回不得覆盖新会话 token。
- **咨询锁 64 位**：`pg_catalog.hashtextextended(p_id::text, 0)`（生产实查存在，签名 `(text, bigint) → bigint`）。
- **ACL 最终核对**：列入测试计划（见 §4），测试库执行后实查 owner 与完整 ACL，不得只按旧函数推断。
- **answers 校验拆分**：null / 非数组 / 超长 / 超体积四步独立判断，避免 `jsonb_array_length` 在非数组输入上抛错。
- **迁移来源纠正**：三份原始迁移在 qznb/main 上都找到了（见 §1），但生产记录只登记了其中 1 条——“文件存在”不等于“已按该版本应用”，v2 的“文件不存在”与审查意见的“已逐一对应”都不成立，收敛方式见 §1。
- **qznb-admin 有独立 migrations 目录**（2 份维护订阅迁移），v2 的“没有 migrations 目录”说法作废；C-08 仍只放 qznb 主仓，不重复维护。
- **新迁移时间戳**：必须大于 origin/main 当前最新 `20261220150000_wo55_big10_chat_rooms.sql`，实施时重新 fetch 再编号。

## 1. 调用链与生产实查（2026-12-20 只读核对）

- 写入口只有一个：`couple_quiz_submit`（SECURITY DEFINER，EXECUTE 授 anon + authenticated，体内无任何归属校验）。
- 读入口只有一个：`couple_quiz_admin_list`（函数内校验 super_admin，纯只读，30 秒轮询）。
- 没有创建会话、没有获取会话的 RPC。会话 id 是答题人浏览器 `crypto.randomUUID()` 生成，存 localStorage（love 站 `src/utils/submitQuiz.ts`）。
- 答题站每答一题 `saveProgress`（700ms 防抖）发 `in_progress`，进契合度页 `submitQuiz` 发 `completed`；两次提交全是 fire-and-forget，失败静默吞掉。
- 双通道：先 POST `api.qianzhi.pw` 代理，失败再 POST Supabase 直连，同一 anon key、同一 body。anon key 是公开的 publishable key，绝不能当凭证；token 校验必须放在 RPC 函数体内，两通道才同时生效。
- 表直连已死：`couple_quiz_sessions` RLS 开、无策略、表权限已收回，直连一律被拒。缺口只在 submit 这一条 RPC。
- 旧数据（聚合只读）：全表 7 行，全部 `in_progress`，0 行 completed，最早 2026-12-05，最晚 2026-12-06。7 行全部冻结，不补发 token，不删，管理端仍可见。
- 出题人密钥没有挂载点：出题人侧现在没有任何 per-session 写操作，创建会话的是答题人浏览器，唯一读口已有超管门控。本方案只做答题人 token；出题人密钥只在将来新增管理动作（吊销/删除会话）时才需要，不在 C-08-A 范围内。
- 函数 owner 与残留核查（生产只读）：`couple_quiz_submit` 现仅 1 个重载（9 参数 void 版），owner `postgres`，SECURITY DEFINER，无旧签名残留——残留风险在迁移后产生（若忘删旧版），草案用先 DROP 堵住。`pgcrypto` 在 `extensions` schema。`hashtextextended` 在 `pg_catalog`，签名 `(text, bigint) → bigint`，调用形式为 `hashtextextended(p_id::text, 0)`（值在前、种子在后）。
- 迁移来源核查（已纠正 v2）：
  - qznb/main（HEAD 942d2080，230 个迁移文件）上有三份原始迁移：`20261205131224_couple_quiz_sessions.sql`（原始建表，原 20261205213000 补档改名，内容未改）、`20261205214500_couple_quiz_no_downgrade.sql`（防降级，upsert 加 `where status <> 'completed' or excluded.status = 'completed'`）、`20261220030200_couple_quiz_completed_immutable.sql`（第 3 批，删掉 or 分支）。三份文件内容已从 main 拉取核对，与生产函数体最终形态一致。
  - 但生产 `schema_migrations` 只登记了 `20261205131224`；`20261205214500` 与 `20261220030200` 不在生产记录里（已全量核对 ≥20261205 的版本清单）。文件存在 ≠ 已按该版本应用，生产函数体与最终文件一致只能说明语义已落地，应用记录缺失本身就是漂移。
  - 收敛方式：实施前逐文件比对函数体（或在审计记录里显式写明“语义已落地、登记缺失”这一漂移口径），再接本迁移；新迁移时间戳大于 `20261220150000`（origin/main 当前最新，2026-12-20 实查）。
  - qznb-admin/main 另有独立 migrations 目录，共 2 份（`20261219214500_maintenance_subscribers_cachet.sql`、`20261219221700_maintenance_subscribers_submit_retry.sql`），C-08 不放那边。

## 2. 数据库迁移草案（见 c08-a-draft.sql）

- 加两列：`responder_token_hash bytea`（只存 SHA-256 哈希）、`responder_token_created_at timestamptz`；旧行两列为 NULL。
- 新签名：`couple_quiz_submit(..., p_token text)`，**p_token 必填、无默认值**，返回 `jsonb`。**旧的 9 参数 void 版必须先 DROP**，否则它仍可被调用、绕过 token 校验。
- 铸造（行不存在）：仅当 `p_status = 'in_progress'` 才铸造；服务端 `extensions.gen_random_bytes(32)`（256 bit）取 hex，`extensions.digest(token,'sha256')` 存库，明文只在本次返回里给一次。调用方自带 token 来建行的一律拒绝（`unexpected_token`），token 只能由服务端铸造。
- 原子性：`pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_id::text, 0))` 把同一会话 id 的并发首次创建串行化；再加 `INSERT ... ON CONFLICT DO NOTHING` 兜底；FOUND 用完立刻存进布尔变量（P0-1 的教训）。
- 行已存在：hash 为 NULL → `session_frozen`（旧 7 行）；token 格式不合规（非 64 位小写十六进制，含超长）或哈希不匹配 → `invalid_token`；已 completed 且本次 `completed` → 成功确认 `{ok:true, already_completed:true}`，不写字段；已 completed 且本次 `in_progress` → 错误 `already_completed`。
- 更新时 `to_name` / `from_name` 冻结不再改写；校验拆步：null → 非数组 → 超长 → 超体积，各自独立判断。
- 认证类失败一律返回 jsonb `{ok:false, error:...}`，不 raise，使两通道响应协议完全一致；输入格式校验仍沿用现版的 raise。
- `couple_quiz_admin_list` 不改：显式列清单不含新加的两列，管理端拿不到 token 明文也拿不到哈希，回归断言须覆盖这一点。
- 权限：新函数显式 `revoke ... from public` 再 `grant execute to anon, authenticated`；测试库执行后实查最终 ACL（见 §4），不得只按旧函数推断。
- 结尾 `notify pgrst, 'reload schema'`。

## 3. 前端改造方案（love 站 xiaochen-quiz，`src/utils/submitQuiz.ts` + `src/App.tsx`）

- **Token 与 session id 原子绑定**：改用单个 localStorage 对象 `couple-quiz-session = {sessionId, token}`，取代分开的两个 key；每次读取校验 `sessionId` 一致，不一致视为无 token。旧版两个 key 如存在，首次加载时一次性迁移进配对对象后删除旧 key。
- **按 session id 串行化的请求队列**：模块内维护一条 promise 链与它归属的 session id 及会话代次（`resetSessionId()` 时代次 +1）；每次提交先入队，任务执行时才读当前配对 token（铸造任务存 token 后再放行下一条）；任务捕获入队时的 session id 与代次，旧队列的晚返回（例如铸造响应姗姗来迟）在代次已变时不得写入新会话的 token，不得覆盖。
- **completed 前等待防抖保存**：新增 `flushPendingSave()`——清掉 700ms 定时器，把待执行的最后一次进度保存立即执行并返回其 promise；`App.tsx` 的 score 步骤 effect 先 `await flushPendingSave()` 再调 `submitQuiz` 发 completed；completed 本身也进队列排在保存之后。
- 请求体加 `p_token`（**必填，首次铸造明确传 `p_token: null`**）；响应改为读 JSON：
  - `{ok:true, minted:true, token}` → 立即以配对对象存 token，再继续；
  - `{ok:true, already_completed:true}` → 视为已成功提交，不重试、不报错；
  - `{ok:false, error}` → 应用层错误，直接走错误提示，不触发通道 fallback（mint_outcome_unknown 例外，见下）；
  - 只有网络错误/超时/非 2xx 才走现有双通道 fallback。
- **铸造响应丢失（`mint_outcome_unknown`）**：仅当四条件同时满足才废弃旧 id、生成新 id、保留答案重试——（a）本次是新会话首次铸造、（b）本地无 token、（c）主通道发生无有效响应的传输失败、（d）备用通道对同一请求返回 `invalid_token`。每轮答题最多自动重试 2 次铸造，超限即显示错误停下。普通 `invalid_token`（无前置传输失败）绝不自动换 id。token 已知后的传输失败只重试同一 session id，不换 id。
- 错误不再静默：`postToBackend` 改为可返回错误，`App.tsx` 接一个保存失败提示（例如“保存失败，请刷新重试；答案仍在本地”），并给“重新开始”入口（新 session id + 清 token，用本地备份重提）。
- Token 发送前格式校验：不符合 `^[0-9a-f]{64}$` 视为 token 丢失，走重开流程，不发请求。
- 部署顺序：后端迁移与前端必须同批上线。先上后端，旧前端无 token 会被拦（且旧前端 9 参数调用无法匹配新函数，建不了无人持有的会话）；先上前端，旧函数不认 `p_token` 参数会报函数不存在。两边不能分开发。
- 部署期间正在答题的会话：旧前端 + 新后端组合下进行中会话会保存失败并提示重开，属于一次性迁移成本；维护模式现正开着，答题流量极低，窗口内影响可控。

## 4. 安全验收清单（回归测试，全部要在测试环境先跑）

1. 无 token 提交新 id 且 `in_progress`、明确传 `p_token: null` → 铸造成功，一次返回明文 token；再调管理端列表，输出里无 token 字段。
2. 旧版 9 参数请求（缺 `p_token`）→ 无法匹配新函数、失败，不建行。
3. 无 token 首次提交 `completed` → `mint_requires_in_progress`，不建行。
4. 无 token 提交已存在的新会话 id → `invalid_token`；错 token、跨会话 token、token 与 session id 错配同理。
5. 超长 token（如 10,000 字符）、大写十六进制、非十六进制 → `invalid_token`，不报 500、不进 digest。
6. 非数组 `p_answers`（对象 / 字符串 / 数字 / null）→ 干净的 `invalid answers`，不抛非预期异常。
7. 并发两次首次创建（同一 id）→ 恰好一个拿到 token，另一个被拒绝，不出现双 token。
8. 保存与完成并发：防抖保存未完成时进 score 页 → completed 等待保存完成后再发，顺序无乱序、无丢答案。
9. 代理首次铸造响应丢失：主通道超时无响应 → 备用通道同请求返回 `invalid_token` → 进入 `mint_outcome_unknown`，换新 id、答案保留、最多重试 2 次；第 3 次失败显示错误停下；无前置传输失败的普通 `invalid_token` 不触发换 id。
10. 完成请求响应丢失：completed 已落库、响应丢失，前端重试 completed → 成功确认 `{ok:true, already_completed:true}`，字段无变化；重试 `in_progress` → 仍拒绝。
11. 旧 7 行会话任意写入 → `session_frozen`；管理端仍可见。
12. 已完成会话覆盖、completed → in_progress 回退 → `already_completed`。
13. 建行后改 `to_name` / `from_name` → 更新后值不变。
14. 匿名直连表 SELECT / INSERT → 仍被拒绝（不变）。
15. 双通道：代理与直连同一 body、同一响应协议；应用层错误不触发 fallback（mint_outcome_unknown 判定除外）。
16. 重复提交同一进度 → 无副作用（现版 upsert 语义保留）。
17. Token 丢失（清 localStorage）→ 该会话不可恢复，界面提示重开，不静默丢答案。
18. 旧队列晚返回：重开新会话后旧铸造响应才到 → 不得写入新会话的 token。
19. **ACL 最终核对（测试库执行后实查）**：`proowner` 为 `postgres`；`proacl` / `routine_privileges` 中 PUBLIC 无 EXECUTE；`anon`、`authenticated` 有 EXECUTE；`service_role` 是否需要 EXECUTE 按实际调用链决定（本链路无 service_role 调用，预期不授）；无意外默认授予。

## 5. 回滚方案（绝不恢复旧 9 参数函数）

- 前置快照（apply 前）：记录 `couple_quiz_sessions` 行数与最新 `updated_at`；需要时用 pg_dump 单表备份。
- 回滚不删列、不删哈希：删了就毁掉已铸造的 token，堵死向前修复的路。
- 回滚迁移（单独的新迁移文件，绝不编辑已应用的迁移）：把 `couple_quiz_submit`（10 参数 jsonb 版，`p_token` 必填）函数体替换为桩，一律返回 `{ok:false, error:'quiz_disabled'}`，不写表。
- 前端保持 C-08-A 版（它会把 `{ok:false}` 显示给用户），不要把前端回滚到旧的静默吞错版。
- 验证：submit 返回 `quiz_disabled`；`admin_list` 仍可读；维护模式状态不动。
- 之后只向前修复，不重开无归属校验的写入入口。

## 6. 本轮测试结果（只读核对，未动生产库）

- 三份原始迁移已从 qznb/main 拉取核对：`20261205131224`（5,205 字节）、`20261205214500`（2,471 字节）、`20261220030200`（2,752 字节），内容与生产函数体最终形态一致；qznb/main 共 230 个迁移文件，最新为 `20261220150000_wo55_big10_chat_rooms.sql`。
- 生产 `schema_migrations` 全量核对（≥20261205）：仅登记 `20261205131224`；`20261205214500` 与 `20261220030200` 不在记录里。审查意见“已逐一对应”不成立，见 §1 收敛方式。
- qznb-admin/main migrations 目录存在，共 2 份维护订阅迁移，与 C-08 无关。
- `hashtextextended` 生产实查存在：`pg_catalog`，签名 `(text, bigint) → bigint`。
- `couple_quiz_submit` 现仅 1 个重载，owner `postgres`，SECURITY DEFINER。
- SQL 未在本机验证：本机无 psql / pglast / sqlparse / pgsql-parser，无法做解析级检查；人工结构核对：括号配对、`begin` / `commit` 配对、`$function$` 开闭配对、`extensions.` / `pg_catalog.` 限定无遗漏（代码中无限定 pgcrypto 调用已清零，剩余提及均为注释）。**后续必须先在独立测试库实际解析并执行迁移，跑完 §4 全部回归，再提交生产实施审查。**

## 7. 剩余风险

1. **迁移登记漂移未闭环**：2 份文件的版本未登记在生产 `schema_migrations` 里，须在实施前逐文件比对函数体或显式记录漂移口径；否则新迁移的时间戳链仍有断档。
2. **SQL 未跑过测试库**：语法与行为（含 64 位咨询锁、ON CONFLICT 兜底、NOTIFY、幂等确认）均未经真实 Postgres 验证。
3. **PostgREST 默认参数行为**：P0-1 的修法基于“PostgREST 不会补必填参数”这一前提，须在测试环境实测旧版 9 参数调用确实失败。
4. **铸造响应丢失的孤儿会话**：换 id 重提后旧 id 的行可能已存在（in_progress 孤儿行），管理端会多一条未完成记录，需接受或后续清理；用户中途刷新会丢 mint 状态机，同样走新 id。
5. **部署窗口**：后端与前端必须同批上线，窗口内旧前端 + 新后端组合会保存失败（有提示重开）；维护模式开着，答题流量极低，影响可控但不为零。
6. **Token 丢失即会话作废**：清 localStorage / 换设备后旧会话不可恢复，是设计取舍，不是 bug，需在界面文案里说清。
