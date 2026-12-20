# C-08-A 实施方案草案 v5.2（审查用，未执行）

- 决定：2026-12-20 用户选 A——首次提交由服务端铸造答题人 token。
- 状态：**v5.2 草案，第五轮独立审查建议改 R-10、R-11 已落实（见 §0.4），生产迁移仍不批准；v5.2 为纯文字修订两处，执行体不变。**数据库核心设计条件通过、待测试库验证；前端可靠性设计见 §3.1–§3.6；测试清单 25 项全部未跑。
- **本轮只改草案，不操作生产数据库，不执行生产 migration repair，不执行 db push，不关闭维护模式。**
- 配套 SQL 草案 v5.2：同目录 `c08-a-draft.sql`（未执行；执行体与 v5.1 一字未改，SHA-256 对比见 §9，本轮仅更新头部注释与第一行版本标记）。
- v5.1 → v5.2 差异见 §0.4；v5 → v5.1 差异见 §0.3；v4 → v5 差异见 §0.2；v3 → v4 差异见 §0；迁移版本号对齐计划见 §1.4；测试库执行记录与 25 项测试结果见 §4 末尾（待填）；未解决风险清单见 §7；独立审查意见留档见 §9。
- P0-1 不在本文范围内：一致性整改 2026-12-20 11:35 已全部落地（主站 PR #1180、新后台 PR #35），只跟踪其仓库对齐成果，不再重复修生产函数。

## 0. v3 → v4 修改差异（第三轮审查逐项落实，2026-12-20 12:23）

- **迁移历史调查纠正（§1、§1.4、§6）**：v3 称“生产只登记了 20261205131224，后两份不在记录里”，**该结论已作废**。用户 2026-12-20 12:23 用 Supabase 只读迁移列表核实，生产实际存在三个相关版本（version + name 已核实；statements 待 §1.4 前置核对时逐行比对并留档，见 R-7）：`20261205131224 / couple_quiz_sessions`、`20261205131841 / couple_quiz_no_downgrade`、`20261219185125 / 20261220_couple_quiz_completed_immutable`。后两项的 version 与仓库文件版本前缀不同（仓库文件分别为 `20261205214500` 与 `20261220030200`），名称能对应上。“缺失迁移登记”问题缩小为“版本号与仓库文件名不一致”。v4 已从 qznb/main 重新拉取三份文件全文核对（5,767 / 2,635 / 3,100 字节，v5 订正，见 R-8），内容确为同一函数的三代演进（无 where → `or excluded.status='completed'` → 删掉 or 分支），与生产登记名称对应。
- **新增 migration repair 版本号收敛方案（§1.4，只写方案，不执行）**：先核对生产 statements 与 GitHub 文件内容是否一致，再 metadata-only 对齐：旧 version 标 reverted、仓库规范 version 标 applied；四个操作作为一个受控步骤连续完成，中间禁止 `db push`。明确说明该做法避免重新执行较早的 `couple_quiz_no_downgrade`、短暂恢复已完成记录可被覆盖的旧行为。引用 Supabase migration repair 官方文档。
- **前端新增独立 submissionStatus 状态机（§3.1）**：`idle → submitting → confirmed`，失败 → `retryable / failed`；只有收到 `{ok:true}` 或 `{ok:true, already_completed:true}` 才能标记 confirmed。纠正 main 现状：`App.tsx:301` 先 `dispatch({type:'MARK_SUBMITTED'})` 再 `submitQuiz(...)`，且 `useQuizPersistence` 把整个状态（含 `submitted:true`）写入 sessionStorage；请求失败后刷新，恢复出的 `submitted` 仍为 true，score effect 的 `state.submitted` 守卫直接返回、永不再提交——正常答题者完成了答题、后台却没有完成记录。v4 要求 `submitted: boolean` 废弃，改由 submissionStatus 驱动；且 `postToBackend` 现为 fire-and-forget void（响应体直接丢弃），必须改为返回解析后的服务端响应，否则 confirmed 永远无法达成。
- **重构 flushPendingSave（§3.2）**：v3 只写了“新增 flushPendingSave()”，未规定其生命周期。main 现状：该函数在 `App.tsx` 与 `submitQuiz.ts` 里根本不存在；进度 effect 的清理（进入 score 时先执行）会 `clearTimeout(progressTimerRef)`。v4 规定 pending payload 与对应 Promise 必须保存在 effect 清理之外的 ref / 独立队列中，清理只清定时器句柄、不丢任务；score effect 先 `await flushPendingSave()` 再发 completed。
- **新增持久化 mintPending 标记（§3.3）**：首次铸造请求发送前就持久化；刷新恢复时若标记存在且 Token 仍为空，安全废弃旧 id、用本地答案创建新会话。覆盖“服务器已建会话、Token 响应丢失、刷新后重提旧 id 得 `invalid_token`”的场景。
- **Token 写入 localStorage 必须确认持久化成功（§3.4）**：写后读回校验；写入失败时队列不得继续执行下一条请求，不得静默忽略存储异常。main 现状 `getSessionId` / `resetSessionId` / `saveProgress` / `submitQuiz` 的 catch 块一律静默忽略，v4 要求逐一收紧。
- **测试清单扩展（§4，19 项 → 24 项）**：新增跨标签页并发、localStorage 写入失败、刷新恢复、完成请求失败后重试、flushPendingSave 生命周期 5 项；并附测试库执行记录空表待填。（v5 新增测试 25，总数 25 项，见 §0.2。）
- **SQL 执行体零改动**：`c08-a-draft.sql` 的函数体、校验、锁、回滚桩与 v3 完全一致，仅头部注释更新（迁移历史纠正 + 收敛方案引用）。

## 0.1 v2 → v3 修改差异（第二轮审查逐项落实）

- **P0-1（旧前端仍能调用）**：`p_token` 去掉 `DEFAULT NULL`，改为必填参数。新前端首次铸造必须明确发送 `p_token: null`；旧前端 9 参数调用无法匹配新函数。新增回归：旧版 9 参数请求必须失败、不建行。
- **P0-2（铸造响应丢失与 fallback 冲突）**：补充 `mint_outcome_unknown` 判定（服务端不新增状态，见 §3）：仅当“本次是新会话首次铸造 + 本地无 token + 主通道传输失败无响应 + 备用通道同请求返回 `invalid_token`”四条件齐时，才废弃旧 id、生成新 id、保留答案重试；普通 `invalid_token`（无前置传输失败）绝不自动换 id。
- **P0-3（完成请求响应丢失）**：有效 token + 已 completed + 本次 `p_status='completed'` → 返回成功确认 `{ok:true, already_completed:true}`，不写任何字段；已 completed 且本次 `in_progress` → 仍返回错误。更新竞态（检查通过后被另一请求完成）重读一行再定性，completed 重试同样按幂等确认处理。
- **Token 与 session id 真正绑定**：单 localStorage 对象 `{sessionId, token}`（见 §3），每次读取校验 sessionId 一致；队列任务捕获入队时的 session id 与会话代次，旧队列晚返回不得覆盖新会话 token。
- **咨询锁 64 位**：`pg_catalog.hashtextextended(p_id::text, 0)`（生产实查存在，签名 `(text, bigint) → bigint`）。
- **ACL 最终核对**：列入测试计划（见 §4），测试库执行后实查 owner 与完整 ACL，不得只按旧函数推断。
- **answers 校验拆分**：null / 非数组 / 超长 / 超体积四步独立判断，避免 `jsonb_array_length` 在非数组输入上抛错。
- **迁移来源纠正**：三份原始迁移在 qznb/main 上都找到了（见 §1），但生产记录只登记了其中 1 条——“文件存在”不等于“已按该版本应用”，v2 的“文件不存在”与审查意见的“已逐一对应”都不成立，收敛方式见 §1。**【v4 订正：该结论已作废。第三轮审查用只读迁移列表核实生产实际登记了 3 条，后两条只是 version 与仓库文件不一致，见 §1 与 §1.4。】**
- **qznb-admin 有独立 migrations 目录**（2 份维护订阅迁移），v2 的“没有 migrations 目录”说法作废；C-08 仍只放 qznb 主仓，不重复维护。
- **新迁移时间戳**：必须大于 origin/main 当前最新 `20261220150000_wo55_big10_chat_rooms.sql`，实施时重新 fetch 再编号。【v5 订正：该基准已过期，最新迁移现为 `20261220170000`，见 §1 与 R-9；本条为 v3 历史记录原文，保留不改。】

## 0.2 v4 → v5 修改差异（第四轮独立审查 R-1–R-9 逐项落实，2026-12-20 15:33）

- **审查结论**：v4 独立审查（2026-12-20 15:24）结论为“没有进测试库的阻断项”，SQL 执行体静态检查通过，24 项回归覆盖了第三轮要求的全部场景；但有 3 项高优先级设计歧义须在前端实现前定下来（R-1、R-2、R-3），另有 4 项证据/表述错误须订正（R-7、R-8、R-9 与测试断言补齐 R-5）。本轮按审查意见逐项落实，**只改草案，不执行生产 SQL、不执行 db push、不执行 repair、不改生产库、不关维护模式**。
- **R-1（§3、§3.5、测试 25）**：`mint_outcome_unknown` 条件 (c) 明确为**累计口径**——同一次铸造流程内曾发生过无有效响应的传输失败即满足，不要求当次尝试的主通道刚好传输失败。新增测试 25：双通道首次尝试均传输失败、重试时主通道返回 `invalid_token` → 应进入 `mint_outcome_unknown`、换新 id、答案保留；对照组：全程无传输失败、直接得 `invalid_token` → 不换 id。
- **R-2（§3.5、测试 20）**：补充跨标签页输家在**当前页面内**恢复的完整流程：得 `invalid_token` 且本地 `mintPending` 为 true 时，先重读配对对象、再监听 `storage` 事件等待赢家写 token，拿到后直接继续，不得换 id、不得要求用户刷新或重新开局；测试 20 增加“输家最终用赢家 token 完成提交、后台只有一条会话记录”的断言。
- **R-3（§3.2）**：防抖定时器与保存队列的所有权统一归 `submitQuiz.ts` 模块，`App.tsx` 不再持有 `progressTimerRef`；写明队列平时出队触发条件（入队启动/重置 700ms 定时器，到时串行出队），确保 flush 能可靠取消定时器并排空队列。
- **R-4（§3.1）**：确定性输入错误（SQL `raise exception` 的 6 类输入校验错误，PostgREST 以 5xx + 确定性文案返回）直接进 `failed`，不得进 `retryable` 无限重试；写明按错误文案识别的规则。
- **R-5（测试 20、测试 22(a)）**：测试 22(a) 增加断言“废弃旧 id 对应的孤儿行仍为 `in_progress`、管理端可见”；测试 20 增加断言见 R-2。
- **R-6（§3.6）**：刷新恢复顺序写死：先跑 `mintPending` 恢复（可能换新 id、重铸造），再以最终 session id / token 恢复 `submissionStatus` 重试；`retryable` 的 completed 重试不得拿已废弃的旧 id 发送。
- **R-7（§0、§1、§1.4、§6、SQL 头部注释）**：删除“生产 statements 已核实”的说法，改为“version + name 已核实；statements 待 §1.4 前置核对时逐行比对并留档”。
- **R-8（§0、§1、§6）**：三份原始迁移字节数订正为 GitHub 实测的 **5,767 / 2,635 / 3,100**。
- **R-9（§1、§6、SQL 头部注释）**：最新迁移基准由 `20261220150000` 修正为 `20261220170000_wo55_big12_credit.sql`；新迁移时间戳必须大于该版本，实施时仍须重新 fetch 最新 main 后确定。
- **测试清单 24 项 → 25 项**：新增测试 25（R-1），其余编号不变；执行记录表同步新增第 25 行，全部仍为“未跑”，不得写成通过。
- **SQL 执行体零改动**：`c08-a-draft.sql` 从 `begin;` 到 `commit;` 的执行体与 v4 逐字节一致（SHA-256 对比见 §9），仅头部注释更新（R-7、R-9 订正 + R-1 累计口径引用）。
- **审查意见留档**：v4 独立审查的 N-1–N-6（仅记录）与测试库验证清单全文留档于 §9，v5 未删除。

## 0.3 v5 → v5.1 修改差异（纯文字修订三处，用户 2026-12-20 15:40 独立验证 v5 后提出）

- **R-1 口径统一（§3）**：§3 的 `mint_outcome_unknown` 四条件概述里条件 (d) 原写“备用通道对同一请求返回 `invalid_token`”，与 §3.5 的累计口径、测试 25 的场景（主、备通道首次均传输失败，第二轮由主通道返回 `invalid_token` 后换 id）不一致。本轮改为“同一首次铸造流程内，任意通道、任一次后续尝试返回有效的 `invalid_token` 都满足条件”。改后 §3、§3.5、测试 25 三处口径已通读统一。
- **SQL 第一行版本标记**：`c08-a-draft.sql` 第一行由“迁移草案 v4”改为“迁移草案 v5.1”（任务书字面写改为 v5，边界要求版本号标记统一为 v5.1，故定为 v5.1）；头部另加 v5.1 说明行。SQL 执行体与 v5 逐字节一致（SHA-256 对比见 §9）。
- **测试记录标题**：§4 末尾测试库执行记录标题由“待填：v3 SQL”改为“待填：v5 SQL”（全文唯一一处）。
- **版本标记**：两份草案统一标记为 v5.1；25 项测试全部仍为“未跑”，未写成通过；N-1–N-6 与测试库验证清单全文保留（见 §9）。未改动处说明：§0 中 P0-2 的历史概述（v3 时的旧四条件写法）、测试 9 的单场景描述、SQL 头部“v3 修改”块里的 P0-2 旧文案均为历史原文/具体实例，有意保留不改；与 §3 的现行规则不冲突。

## 0.4 v5.1 → v5.2 修改差异（纯文字修订两处，第五轮独立审查 R-10、R-11）

- **R-10（§8）**：§8“本轮约束遵守情况”里的“SQL 执行体与 v4 逐字节一致”滞后一代，改为“与 v5 逐字节一致”。
- **R-11（§9）**：§9“SQL 执行体 SHA-256 对比”小节的轮次引用滞后一代（标题与结论仍写 v4 原稿 vs v5 新稿），订正到当前轮次：标题改为“v5.1 原稿 vs v5.2 新稿”，对比行改为 v5.1 / v5.2 执行体 SHA-256，结论改为“v5.2 执行体与 v5.1 原稿逐字节相同”；v4/v5、v5/v5.1 两轮历史对比压缩为一行历史注记保留，不删除。
- **版本标记**：两份草案统一标记为 v5.2；SQL 执行体与 v5.1 逐字节一致（SHA-256 对比见 §9）；25 项测试的通过/阻塞总账以第 2 层验证报告与审查意见为准，不在本轮改动。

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
- 迁移来源核查（**v4 已纠正 v3**，2026-12-20 第三轮审查）：
  - qznb/main 上有三份原始迁移（本次 v4 从 main 重新拉取全文核对，字节数 5,767 / 2,635 / 3,100，v5 订正，见 R-8）：`20261205131224_couple_quiz_sessions.sql`（原始建表，原 20261205213000 补档改名，内容未改；建表 + 无 where 子句的 9 参数 void 版 `couple_quiz_submit` + `couple_quiz_admin_list`）、`20261205214500_couple_quiz_no_downgrade.sql`（防降级，upsert 加 `where status <> 'completed' or excluded.status = 'completed'`）、`20261220030200_couple_quiz_completed_immutable.sql`（第 3 批，删掉 or 分支，只剩 `where status <> 'completed'`）。三份文件是同一函数的三代演进，内容与生产函数体最终形态一致。
  - 生产 `schema_migrations` 实际登记（用户 2026-12-20 12:23 只读迁移列表核实：**version + name 已核实；statements 未留档核实**，待 §1.4 前置核对时逐行比对并留档，见 R-7）：

| 生产 version | 生产 name | 仓库文件 version | 对应关系 |
| --- | --- | --- | --- |
| 20261205131224 | couple_quiz_sessions | 20261205131224 | version 与名称完全一致 |
| 20261205131841 | couple_quiz_no_downgrade | 20261205214500 | 名称一致，version 不同 |
| 20261219185125 | 20261220_couple_quiz_completed_immutable | 20261220030200 | 名称一致（生产 name 含 `20261220_` 日期前缀），version 不同 |

  - **结论更新**：v3 的“生产只登记 1 条、后两份不在记录里”作废。**三份原始迁移在生产都有登记，“缺失迁移登记”问题已缩小为“版本号与仓库文件名不一致”。**不能再写成“生产完全没有登记”。但“文件存在 ≠ 已按该版本应用”的提醒仍然成立：version 不一致本身就是漂移，实施前必须先按 §1.4 做版本号收敛；新迁移时间戳仍须大于 origin/main 当前最新 `20261220170000_wo55_big12_credit.sql`（2026-12-20 独立审查实查，实施时重新 fetch 再编号，见 R-9）。
  - qznb-admin/main 另有独立 migrations 目录，共 2 份（`20261219214500_maintenance_subscribers_cachet.sql`、`20261219221700_maintenance_subscribers_submit_retry.sql`），C-08 不放那边。

## 1.4 迁移版本号收敛方案（migration repair，metadata-only；只写方案，不执行）

- **前提（执行前必须逐项核对，缺一不可）**：
  1. 重新拉取 qznb/main，确认两份仓库文件仍为 `20261205214500_couple_quiz_no_downgrade.sql` 与 `20261220030200_couple_quiz_completed_immutable.sql`，内容与 v4 核对的版本一致（函数体逐行比对生产 statements：前者含 `or excluded.status = 'completed'` 分支，后者不含；**比对结果必须留档**——记录查询语句与返回摘要，写入执行记录，未留档前不得声称 statements 已核实，见 R-7）。
  2. 只读核对生产 `schema_migrations` 三条记录仍为 §1 表格所列的 version / name。
  3. 确认生产 `couple_quiz_submit` 当前函数体与 `20261220030200` 文件一致（`where status <> 'completed'`，无 or 分支）——即三份迁移的语义已全部落地，只差登记版本号。
  4. 确认无任何待执行的 `db push` / 新迁移在排队。收敛期间禁止任何人执行 `db push`。
- **收敛对应表**：

  | 当前生产 version | 仓库规范 version | 文件 |
  | --- | --- | --- |
  | 20261205131841 | 20261205214500 | `20261205214500_couple_quiz_no_downgrade.sql` |
  | 20261219185125 | 20261220030200 | `20261220030200_couple_quiz_completed_immutable.sql` |
  | 20261205131224 | 20261205131224（不变） | `20261205131224_couple_quiz_sessions.sql` |

- **操作（四个步骤，作为一个受控步骤连续完成，中间禁止 `db push`）**：
  1. `supabase migration repair --status reverted 20261205131841`（只改迁移历史，不执行 SQL）。
  2. `supabase migration repair --status applied 20261205214500`（只改迁移历史，不执行 SQL）。
  3. `supabase migration repair --status reverted 20261219185125`（只改迁移历史，不执行 SQL）。
  4. `supabase migration repair --status applied 20261220030200`（只改迁移历史，不执行 SQL）。
  5. 收尾核对：只读查生产 `schema_migrations`，三条记录应为 `20261205131224`、`20261205214500`、`20261220030200`；再查 `couple_quiz_submit` 函数体，确认与操作前一字未变（repair 不应改动任何函数、表或数据）。
- **为什么必须用 repair、不能直接 `db push`**：`db push` 会把“本地有、远端登记缺失”的迁移当作待执行并重新跑 SQL。`20261205214500_couple_quiz_no_downgrade.sql` 若被重新执行，会把 `couple_quiz_submit` 短暂恢复成含 `or excluded.status = 'completed'` 的旧版函数——已完成记录在窗口内又可被 completed 提交覆盖，等于短暂恢复了第 3 批已修掉的旧行为。metadata-only 的 repair 只调整 `schema_migrations` 历史，不重新执行任何历史 SQL，函数体全程不变。
- **依据**：Supabase 官方文档 `supabase migration repair`（migration repair 只调整迁移历史，不重新执行 SQL）：https://supabase.com/docs/reference/cli/supabase-migration-repair
- **本轮状态**：方案已写好，**未执行**。生产 migration repair 仍须单独批准；执行时须另开受控窗口，操作人与核对人分开，执行前后各做一次只读核对并留档。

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
- **completed 前等待防抖保存**：新增 `flushPendingSave()`——清掉 700ms 定时器，把待执行的最后一次进度保存立即执行并返回其 promise；`App.tsx` 的 score 步骤 effect 先 `await flushPendingSave()` 再调 `submitQuiz` 发 completed；completed 本身也进队列排在保存之后。（定时器与队列的所有权见 §3.2，统一归 `submitQuiz.ts` 模块，见 R-3。）
- 请求体加 `p_token`（**必填，首次铸造明确传 `p_token: null`**）；响应改为读 JSON：
  - `{ok:true, minted:true, token}` → 立即以配对对象存 token，再继续；
  - `{ok:true, already_completed:true}` → 视为已成功提交，不重试、不报错；
  - `{ok:false, error}` → 应用层错误，直接走错误提示，不触发通道 fallback（mint_outcome_unknown 例外，见下）；
  - 只有网络错误/超时/非 2xx 才走现有双通道 fallback。
- **铸造响应丢失（`mint_outcome_unknown`）**：仅当四条件同时满足才废弃旧 id、生成新 id、保留答案重试——（a）本次是新会话首次铸造、（b）本地无 token、（c）**同一次铸造流程内曾发生过无有效响应的传输失败（累计口径，见 §3.5）**、（d）同一首次铸造流程内，任意通道、任一次后续尝试返回有效的 `invalid_token`（见 §3.5）。每轮答题最多自动重试 2 次铸造，超限即显示错误停下。普通 `invalid_token`（本次铸造流程内无任何传输失败）绝不自动换 id。token 已知后的传输失败只重试同一 session id，不换 id。
- 错误不再静默：`postToBackend` 改为可返回错误，`App.tsx` 接一个保存失败提示（例如“保存失败，请刷新重试；答案仍在本地”），并给“重新开始”入口（新 session id + 清 token，用本地备份重提）。
- Token 发送前格式校验：不符合 `^[0-9a-f]{64}$` 视为 token 丢失，走重开流程，不发请求。
- 部署顺序：后端迁移与前端必须同批上线。先上后端，旧前端无 token 会被拦（且旧前端 9 参数调用无法匹配新函数，建不了无人持有的会话）；先上前端，旧函数不认 `p_token` 参数会报函数不存在。两边不能分开发。
- 部署期间正在答题的会话：旧前端 + 新后端组合下进行中会话会保存失败并提示重开，属于一次性迁移成本；维护模式现正开着，答题流量极低，窗口内影响可控。

### 3.1 v4 新增：独立 submissionStatus 状态机（纠正 `submitted` 提前置 true）

- **main 现状核实（xiaochen-quiz/main，2026-12-20 拉取）**：
  - `src/App.tsx:299-313`（score 步骤 effect）：`if (state.step !== 'score' || state.submitted) return;` → `dispatch({ type: 'MARK_SUBMITTED' });` → `submitQuiz(payload, questions.length);`。**先置 true、后发请求，且 `submitQuiz` 是 fire-and-forget void，不读服务端响应。**
  - `src/hooks/useQuizPersistence.ts`：每次 state 变化都把整个状态（含 `submitted: true`）写入 sessionStorage；刷新后 `RESTORE_STATE` 原样恢复（`submitted: action.state.submitted ?? false`，`src/App.tsx:151`）；只有 step 为 `valentine` / `game` 时才清 sessionStorage，score 步刷新不清。
  - `src/utils/submitQuiz.ts`：`postOnce` 返回 `Promise<void>`，响应体直接丢弃；`postToBackend`、`saveProgress`、`submitQuiz` 全是 void；失败时 `.then(() => undefined, () => undefined)` 静默吞掉。
  - **后果链（真实风险，不是理论）**：进入 score → `submitted` 已是 true → 请求失败（网络、超时、服务端 500）→ 用户刷新页面 → 恢复出的 `submitted` 仍为 true → score effect 的守卫直接返回、**永不再提交**。正常答题者完成了答题、看到了契合度页，后台却没有完成记录；且因 `submitted` 已置 true，界面也不会再提示重试。
- **修法（v4 强制要求）**：
  - 废弃 `submitted: boolean`（`QuizState` / `MARK_SUBMITTED` / `RESTORE_STATE` 里的 `submitted` 字段一并移除或改造成派生值，不得再作为“是否提交过”的依据）。
  - 新增独立状态机 `submissionStatus: 'idle' | 'submitting' | 'confirmed' | 'retryable' | 'failed'`，只用于**最终 completed 提交**（进度保存 `saveProgress` 不进此状态机，仍走防抖队列，失败只记本地、可下次带上）：
    - `idle` → 进入 score 时 → `submitting`（先发请求，后改状态）。
    - 收到 `{ok:true}` 或 `{ok:true, already_completed:true}` → `confirmed`。**只有这两者能进 confirmed。**
    - 网络错误 / 超时 / 非 2xx / `{ok:false, error}`（除 `already_completed` 幂等确认外）→ `retryable`（可安全重试：completed 提交是幂等的，重试不会多写）；重试耗尽（例如 3 次，间隔指数退避）→ `failed`，界面明确提示“提交失败，请重试；答案仍在本地”，并给重试按钮与“重新开始”入口。
    - **确定性输入错误直接进 `failed`（R-4）**：SQL 输入校验用 `raise exception` 抛错（`invalid session id` / `invalid status` / `name too long` / `invalid current index` / `invalid total seconds` / `invalid answers` 共 6 类），PostgREST 以 5xx 返回，响应 message 中带有上述确定性文案。前端识别规则：**收到 5xx 且响应 message 包含上述 6 类文案之一 → 确定性失败，直接进 `failed`，不重试、不进 `retryable`**，界面提示输入有误（例如“会话无效，请重新开始”）；**5xx 但 message 不在该列表、网络错误、超时、非 2xx 无明确文案 → 按瞬时故障处理进 `retryable`**（重试 3 次耗尽后进 `failed`）。若 5xx 响应体不可解析（message 拿不到），一律按瞬时故障处理，但同样只重试 3 次，不得无限重试。重试次数与退避间隔与 `retryable` 同规则，不得为确定性错误单独放宽。
    - `confirmed` 后刷新不再重发（服务端已有记录）；`submitting` 状态下刷新恢复时一律降级为 `retryable`（结果未知，按“可能已落库”处理，重试走幂等确认分支，不得当作失败丢弃、也不得当作成功）。
    - 持久化规则：`submissionStatus` 可随状态进 sessionStorage，但恢复时 `confirmed` 保持、`submitting` → `retryable`；**绝不允许把未经服务端确认的“已提交”持久化成 confirmed**。
  - **响应链路必须打通**：`postOnce` 改为返回解析后的服务端响应 `Promise<{ok:boolean; ...}>`（非 2xx / 超时仍 throw，走双通道 fallback）；`postToBackend` / `submitQuiz` 改为返回该 Promise；score effect `await` 它再按返回值置状态。没有这一步，状态机永远拿不到 `{ok:true}`，confirmed 无从谈起。
  - `mint_outcome_unknown`（§3 既有四条件）与本状态机并存：铸造阶段的换 id 重试只发生在 `submitting` 内、token 尚未拿到时；token 已知后的 completed 失败只重试同一 session id，不换 id。

### 3.2 v4 新增：重构 flushPendingSave（effect 清理不得丢失最后一份保存）

- **main 现状核实**：`flushPendingSave` 在 `App.tsx` 与 `submitQuiz.ts` 里**根本不存在**——v3 §3 写的“新增 flushPendingSave()”是待实现的设计，不是已落地的函数。进度 effect（`App.tsx:269-296`）的清理是 `return () => { if (progressTimerRef.current) clearTimeout(progressTimerRef.current); };`。进入 score 时 React 先执行上一个 effect 的清理（清掉 700ms 定时器），再执行新的 effect；若只在 score effect 里调用一个当场新建的 flush，定时器里那份尚未执行的最后一次进度保存会被清理丢掉，completed 可能先于最后一份进度落库。
- **修法（v4 强制要求）**：
  - **所有权统一归 `submitQuiz.ts` 模块（R-3）**：防抖定时器与保存队列**全部迁入 `submitQuiz.ts` 模块内**，不得两头分家——`App.tsx` 不再持有 `progressTimerRef`，`saveProgress` 只调用模块暴露的 `queueProgressSave(payload)`；定时器句柄、保存队列、会话代次全部由模块持有。模块内维护一个独立的保存队列，队列项 = `{ payload, currentIndex, sessionId, promise }`；`saveProgress` 入队时把**本次快照 payload 与本次调用返回的 promise 一起登记**，定时器只负责触发出队执行，不持有 payload 的唯一副本。
  - **队列平时出队触发条件（R-3）**：(a) 入队时若无定时器在跑，启动 700ms 防抖定时器；每次新入队重置该定时器（700ms 内无新入队才触发）；(b) 定时器触发时，按入队顺序逐条串行执行队列任务（前一条 settle 后再执行下一条）；(c) 队列空闲时入队的新任务同样走 (a) 的定时器流程，不得绕过定时器直接执行（保证防抖语义）；(d) `flushPendingSave()` 是唯一的立即出队入口，见下条。
  - effect 清理只允许做一件事：`clearTimeout` 取消尚未触发的定时器句柄；**清理函数不得取消、丢弃或覆盖队列里已登记的任务**。
  - `flushPendingSave(): Promise<void>` 的语义写死：取消当前定时器（定时器与队列同在 `submitQuiz.ts` 模块内，取消可靠，不存在跨模块够不到句柄的问题）→ 取出队列里全部待执行项立即执行 → 返回一个在全部待执行项 settle 后才 resolve 的 promise；队列为空时立即 resolve。
  - score effect 顺序写死：`await flushPendingSave()` → 再 `submitQuiz` 发 completed；completed 本身也进同一串行队列、排在保存之后（与 §3 既有“completed 前等待防抖保存”一致，本条补的是任务生命周期的归属）。
  - 边界：flush 期间新入队的保存（用户在 score 页回退改答案）不得被本次 flush 吞掉，也不得插到 completed 之前；实现上以 flush 调用瞬间快照的队列项集合为准。

### 3.3 v4 新增：持久化 mintPending 标记（铸造结果不确定时刷新可恢复）

- **场景**：服务器已创建会话并铸造 token，但 token 响应在回程丢失；用户刷新页面。此时内存中的铸造状态机消失，答题状态可从 sessionStorage 恢复，但 token 未知；若重提旧 session id，服务端按无 token / 错 token 判 `invalid_token`，又不能按普通错误自动换 id（§3 既有规则：普通 `invalid_token` 绝不自动换 id）。
- **修法（v4 强制要求）**：
  - 首次铸造请求**发送前**，先持久化 `mintPending: true`，与 `{sessionId, token}` 放在**同一个 localStorage 对象**里（§3 既有原子绑定对象，键名不变，对象内新增 `mintPending` 字段）；写 mintPending 与写 sessionId 必须是同一对象的一次写入，不得分两个 key 写。
  - 铸造成功、token 写入确认成功后（见 §3.4），才把 `mintPending` 清为 false（与 token 写入同一对象的一次更新）。
  - 启动恢复逻辑（加载时、token 为空时执行）：若 `mintPending === true` 且 `token` 仍为空 → **安全废弃旧 session id**（旧 id 对应的服务端行如已存在即成为 in_progress 孤儿行，接受并计入 §7 风险 4，不静默删行），用 `crypto.randomUUID()` 生成新 session id，本地答案（`rawAnswers` / `dwellSeconds`，以 sessionStorage / `couple-quiz-progress` 本地备份为准）不变，重新走首次铸造流程；新 id 生成后立即持久化新的 `{sessionId, mintPending:true}`。
  - 若 `mintPending === true` 但 token 已存在（另一标签页完成了铸造并写入同一对象），则清掉 `mintPending`，直接用已有的 token，不换 id。
  - `mintPending` 不得与 v3 的 `mint_outcome_unknown` 四条件混用：四条件是“双通道返回判定换 id”的运行时判定；`mintPending` 是“刷新后结果不确定”的持久化判定。两者可叠加，不可互相替代。
  - 恢复顺序见 §3.6（R-6）：加载时先跑 `mintPending` 恢复，再恢复 `submissionStatus`。

### 3.4 v4 新增：Token 写入 localStorage 必须确认持久化成功

- **main 现状核实**：`getSessionId`（`submitQuiz.ts`）在 catch 里 `return crypto.randomUUID()`——localStorage 写入失败时静默返回一个未持久化的 id；`resetSessionId`、`saveProgress`、`submitQuiz` 的 catch 块一律注释“localStorage 不可用时静默忽略”。v3 的 token 存储设计沿用了同一风格，未规定写入失败怎么办。
- **修法（v4 强制要求）**：
  - Token 写入函数（与 `{sessionId, token}` 配对对象写入同一处）必须是“写后读回校验”：`setItem` 后立即 `getItem` 解析，比对 `sessionId` 与 `token` 两字段都与写入值一致，才算持久化成功；读回不一致或抛异常（QuotaExceededError、隐私模式禁用、写入被拦截）一律按**写入失败**处理。
  - 写入失败时：**队列不得继续执行下一条请求**（铸造任务完成后、下一条进度/完成任务执行前，必须先确认 token 已落盘；未落盘就停下，内存里保留 token 副本供重试）；界面明确提示存储失败（例如“浏览器存储不可用，答案仍在本地，请更换浏览器或关闭隐私模式后重试”），并给“重试保存”入口；**不得静默忽略、不得用内存 token 继续提交**（内存 token 一刷新就丢，会制造“提交成功、刷新后会话不可恢复”的假象）。
  - 同一要求适用于 `mintPending` 标记与 session id 的写入：`resetSessionId` 写入失败时不得返回一个未持久化的新 id 继续答题，应先报存储失败。
  - 测试覆盖见 §4 新增测试 21（写入失败）与 22（刷新恢复）。

### 3.5 v5 新增：mint_outcome_unknown 累计口径与跨标签页输家页内恢复（R-1、R-2）

- **条件 (c) 累计口径（R-1）**：`mint_outcome_unknown` 的条件 (c)“主通道发生无有效响应的传输失败”采用**同一次铸造流程内累计**的口径——“一次铸造流程”指从首次铸造发起、到拿到 token 或最终失败为止的整个重试序列（含主通道与备用通道的全部尝试）。流程内**任一通道、任一次尝试**发生过无有效响应的传输失败（超时、断网、连接被重置、无响应体），即记为条件 (c) 已满足；后续同流程内任一通道返回有效响应 `invalid_token` 时，不再要求“当次尝试的主通道刚好传输失败”。换 id 后开启新流程，累计计数清零；每轮答题最多自动重试 2 次铸造的上限不变。
  - 覆盖场景（测试 25）：主、备通道首次尝试**均**传输失败（无有效响应）→ 重试时主通道返回 `invalid_token`（有效响应）→ 条件 (c) 已满足（累计口径）→ 进入 `mint_outcome_unknown`、换新 id、答案保留。按当次口径解释会误判为不满足、卡死用户，这正是本条要堵的死角。
  - 对照场景（不触发）：本次铸造流程内**全程无任何传输失败**、直接收到有效响应 `invalid_token` → 条件 (c) 不满足，绝不自动换 id（例如跨标签页输家得 `invalid_token`，见下条）。
- **跨标签页输家页内恢复（R-2）**：两标签页同时用同一 session id 首次铸造时，服务端咨询锁保证恰好一个拿到 token（赢家），另一个得有效响应 `invalid_token`（输家）。输家页面的恢复流程写死如下，**全程在当前页面内完成，不得要求用户刷新页面或重新开局**：
  1. 输家收到 `{ok:false, error:'invalid_token'}` 且本地 `mintPending === true`、token 为空时，**立即重读** localStorage 配对对象 `couple-quiz-session`（赢家铸造成功后会把 token 写进同一对象）。
  2. 重读到 token 且 `sessionId` 与本页一致 → 清掉本页 `mintPending`，直接采用赢家的 token 继续当前流程（后续进度保存 / completed 提交照常），不得换 id、不得报错停下、不得提示用户刷新。
  3. 重读仍无 token → 注册一次性 `storage` 事件监听，等待赢家写入配对对象（监听键 `couple-quiz-session`，等待上限 5 秒；该上限为实现参数，测试 20 以 5 秒为准）。监听到写入且 `sessionId` 一致 → 按第 2 步继续。
  4. 等待超时仍无 token → 视为“赢家也未完成铸造”（例如赢家页已关闭或其 token 写盘失败）：界面提示“另一标签页正在创建会话，请稍候”，并给“重试”按钮；点重试时重新执行第 1 步（重读配对对象）。**仍无 token 时，只允许用户主动选择“重新开始”（新 session id，本地答案保留）；前端不得自动换 id、不得静默丢答案。**
  5. 全程禁令：输家**绝不**自行发起第二次铸造（服务端咨询锁 + `mintPending` 恢复只在加载时触发，页内恢复路径不铸造新 token）；输家页面的 `submissionStatus` 在恢复完成前保持 `submitting`，不得提前进 `failed`。

### 3.6 v5 新增：刷新恢复顺序（R-6）

- 加载时恢复分两步，**顺序写死，不得并行、不得颠倒**：
  1. **先跑 `mintPending` 恢复**（§3.3）：若标记存在且 token 为空，安全废弃旧 id、生成新 id、重新铸造，更新配对对象；若 token 已存在则清标记、不换 id。**这一步完成后，session id 与 token 才算最终确定。**
  2. **再恢复 `submissionStatus` 重试**：以第 1 步确定的最终 session id / token 为准——`submitting` → 降级为 `retryable` 后重试 completed（走幂等确认分支）；`confirmed` 保持、不重发；`failed` 保持、等用户点重试。
- 禁止的反模式：`retryable` 的 completed 重试**不得**拿第 1 步已废弃的旧 id / 旧 token 发送；实现上两步必须顺序 `await`（或 promise 链），不得用两个独立的加载 effect 各自恢复。
- 与 §3.5 的关系：页内输家恢复（§3.5）与加载时恢复（本条）共用同一条“先定 id/token、再恢复提交状态”的顺序原则。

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
20. **跨标签页并发**：同一会话 id 在两个标签页同时首次铸造 → 恰好一个拿到 token，另一个不得拿到第二个 token、不得覆盖第一个标签页的 token；两页读取同一 localStorage 配对对象时不得互相丢 token；一页重开新会话后，另一页的旧队列晚返回不得写入新会话的 token（与测试 18 同根，本项专测多标签页下的 storage 事件与代次校验）。**输家恢复断言（R-2）**：输家标签页在当前页面内重读配对对象拿到赢家 token 后直接继续，**最终用赢家的 token 完成提交，后台只有一条会话记录**；全程不得要求用户刷新页面或重新开局；输家页面在恢复完成前保持 `submitting`、不得提前进 `failed`。注明实测浏览器（`storage` 事件时序因浏览器而异）。
21. **localStorage 写入失败**：用配额写满 / 禁用 localStorage 的环境跑一次完整答题：铸造成功但 token 写盘失败时，队列必须停下、不发下一条请求，界面有明确存储失败提示；恢复写盘能力后点“重试保存”，token 能重新落盘、后续提交正常；全程不得静默继续、不得出现“提交成功、刷新后会话不可恢复”的假象。
22. **刷新恢复**：三档分别测——(a) `mintPending=true` 且 token 为空时刷新 → 旧 id 被安全废弃、新 id 铸造成功、本地答案完整；**断言（R-5）：废弃的旧 id 对应行仍为 `in_progress` 孤儿行，管理端列表可见**（与 §7 风险 4 的“接受口径”对应，不静默删行）；(b) `submissionStatus='submitting'` 时刷新 → 恢复为 `retryable`，重试 completed 得 `{ok:true, already_completed:true}`（若已落库）或正常完成（若未落库），字段无变化；(c) `submissionStatus='confirmed'` 时刷新 → 不再重发 completed，后台只有一条完成记录。
23. **完成请求失败后重试**：completed 请求响应丢失（服务端已落库、客户端无响应）→ 状态机进 `retryable` → 点重试 → 返回 `{ok:true, already_completed:true}`，答案、停留时间、完成时间无变化；重试 `in_progress` 仍拒绝；连续重试 3 次耗尽后进 `failed` 并有明确提示，不无限重试。
24. **flushPendingSave 生命周期**：在 700ms 防抖窗口内（最后一次答题后不足 700ms）进入 score 页 → 最后一份进度保存不得丢失，completed 必须排在它之后落库；用后端行的时间戳 / `current_index` / 答案完整性核对顺序；另测 flush 期间回退改答案不被本次 flush 吞掉、不插到 completed 之前。
25. **双通道首次均传输失败后重试（R-1 新增）**：主、备通道首次尝试**均**传输失败（无有效响应）→ 重试时主通道返回 `invalid_token` → 应进入 `mint_outcome_unknown`、换新 id、答案保留、最多重试 2 次；对照组：本次铸造流程内全程无传输失败、直接收到 `invalid_token` → 不换 id、不进 `mint_outcome_unknown`。

### 测试库执行记录（待填：v5 SQL 在独立测试库执行后逐项登记）

| # | 测试 | 结果（通过 / 未通过 / 未跑） | 证据（测试库返回 / 截图 / 日志） | 执行日期 |
| --- | --- | --- | --- | --- |
| 1 | 无 token 首建 in_progress 铸造 | 未跑 |  |  |
| 2 | 旧版 9 参数调用失败 | 未跑 |  |  |
| 3 | 无 token 首建 completed 拒绝 | 未跑 |  |  |
| 4 | 无 token / 错 token 提交已存在会话 | 未跑 |  |  |
| 5 | 超长 / 大写 / 非十六进制 token | 未跑 |  |  |
| 6 | 非数组 p_answers | 未跑 |  |  |
| 7 | 并发两次首次创建 | 未跑 |  |  |
| 8 | 保存与完成并发顺序 | 未跑 |  |  |
| 9 | 铸造响应丢失 mint_outcome_unknown | 未跑 |  |  |
| 10 | 完成请求响应丢失幂等确认 | 未跑 |  |  |
| 11 | 旧 7 行冻结 | 未跑 |  |  |
| 12 | 已完成覆盖 / 回退拒绝 | 未跑 |  |  |
| 13 | 建行后 to/from 冻结 | 未跑 |  |  |
| 14 | 匿名直连表仍拒绝 | 未跑 |  |  |
| 15 | 双通道同一协议 | 未跑 |  |  |
| 16 | 重复提交无副作用 | 未跑 |  |  |
| 17 | Token 丢失提示重开 | 未跑 |  |  |
| 18 | 旧队列晚返回不覆盖新 token | 未跑 |  |  |
| 19 | ACL 最终核对 | 未跑 |  |  |
| 20 | 跨标签页并发 | 未跑 |  |  |
| 21 | localStorage 写入失败 | 未跑 |  |  |
| 22 | 刷新恢复（三档） | 未跑 |  |  |
| 23 | 完成请求失败后重试 | 未跑 |  |  |
| 24 | flushPendingSave 生命周期 | 未跑 |  | |
| 25 | 双通道首次均传输失败后重试 | 未跑 |  | |

- 另须在测试库核验：PostgREST 旧版 9 参数调用失败、新版 10 参数调用成功、最终 ACL（与测试 19 同表登记）。
- **注意**：测试库执行是计划 / 清单，不是已执行的结果。本草案作者无权动任何数据库，上述表格全部留空，待测试环境执行后逐项填写。

## 5. 回滚方案（绝不恢复旧 9 参数函数）

- 前置快照（apply 前）：记录 `couple_quiz_sessions` 行数与最新 `updated_at`；需要时用 pg_dump 单表备份。
- 回滚不删列、不删哈希：删了就毁掉已铸造的 token，堵死向前修复的路。
- 回滚迁移（单独的新迁移文件，绝不编辑已应用的迁移）：把 `couple_quiz_submit`（10 参数 jsonb 版，`p_token` 必填）函数体替换为桩，一律返回 `{ok:false, error:'quiz_disabled'}`，不写表。
- 前端保持 C-08-A 版（它会把 `{ok:false}` 显示给用户），不要把前端回滚到旧的静默吞错版。
- 验证：submit 返回 `quiz_disabled`；`admin_list` 仍可读；维护模式状态不动。
- 之后只向前修复，不重开无归属校验的写入入口。

## 6. 本轮测试结果（只读核对，未动生产库）

- **迁移历史（v4 纠正 v3）**：用户 2026-12-20 12:23 用 Supabase 只读迁移列表核实，生产实际登记三条：`20261205131224 / couple_quiz_sessions`、`20261205131841 / couple_quiz_no_downgrade`、`20261219185125 / 20261220_couple_quiz_completed_immutable`，**version + name 已核实；statements 未留档核实，待 §1.4 前置核对时逐行比对并留档**（v5 订正，见 R-7）。v3 的“仅登记 1 条”结论作废，问题缩小为版本号与仓库文件名不一致，收敛方案见 §1.4（未执行）。
- 三份原始迁移已从 qznb/main 重新拉取全文核对（v4）：`20261205131224`（5,767 字节，建表 + 无 where 子句的 9 参数 void 版 + admin_list）、`20261205214500`（2,635 字节，含 `or excluded.status = 'completed'` 分支）、`20261220030200`（3,100 字节，删掉 or 分支）；内容是同一函数的三代演进，与生产登记名称对应；qznb/main 最新迁移为 `20261220170000_wo55_big12_credit.sql`（v5 订正，见 R-8、R-9）。
- 前端现状已从 xiaochen-quiz/main 拉取核对（v4）：`src/App.tsx:301` 先 `MARK_SUBMITTED` 后 `submitQuiz`（`src/App.tsx:299-313`）；`src/hooks/useQuizPersistence.ts` 全状态写 sessionStorage、score 步刷新不清；`src/utils/submitQuiz.ts` 的 `postOnce` 返回 `Promise<void>`、响应体丢弃，`saveProgress` / `submitQuiz` / `postToBackend` 全是 fire-and-forget void；`flushPendingSave` 在 main 里不存在；无 `mintPending`、无 token 存储逻辑（token 设计是 v3 草案，未落地）。
- qznb-admin/main migrations 目录存在，共 2 份维护订阅迁移，与 C-08 无关。
- `hashtextextended` 生产实查存在：`pg_catalog`，签名 `(text, bigint) → bigint`。
- `couple_quiz_submit` 现仅 1 个重载，owner `postgres`，SECURITY DEFINER。
- SQL 未在本机验证：本机无 psql / pglast / sqlparse / pgsql-parser，无法做解析级检查；人工结构核对：括号配对、`begin` / `commit` 配对、`$function$` 开闭配对、`extensions.` / `pg_catalog.` 限定无遗漏（代码中无限定 pgcrypto 调用已清零，剩余提及均为注释）。**后续必须先在独立测试库实际解析并执行迁移，跑完 §4 全部 25 项回归，再提交生产实施审查。**

## 7. 剩余风险（未解决清单）

1. **迁移版本号收敛未执行**：生产登记 version 与仓库文件 version 不一致（§1 表格），收敛方案已写好（§1.4），但 repair 未执行、生产迁移仍未批准。执行前须重新核对 statements 与文件内容一致，四个操作连续完成、中间禁 `db push`；执行人与核对人分开，执行前后各做一次只读核对并留档。
2. **SQL 未跑过测试库**：语法与行为（含 64 位咨询锁、ON CONFLICT 兜底、NOTIFY、幂等确认）均未经真实 Postgres 验证；§4 的 25 项回归全部未跑，执行记录表为空。
3. **PostgREST 默认参数行为**：P0-1 的修法基于“PostgREST 不会补必填参数”这一前提，须在测试环境实测旧版 9 参数调用确实失败（测试 2）。
4. **铸造响应丢失的孤儿会话**：换 id 重提后旧 id 的行可能已存在（in_progress 孤儿行），管理端会多一条未完成记录，需接受或后续清理；`mintPending` 刷新恢复路径同样会产生孤儿行（§3.3 已写明接受口径，不静默删行）。
5. **部署窗口**：后端与前端必须同批上线，窗口内旧前端 + 新后端组合会保存失败（有提示重开）；维护模式开着，答题流量极低，影响可控但不为零。
6. **Token 丢失即会话作废**：清 localStorage / 换设备后旧会话不可恢复，是设计取舍，不是 bug，需在界面文案里说清。
7. **`submitted` 提前置 true（v4 设计已修、实现与测试未做）**：main 现状仍是先置 true 后发请求、响应丢弃；§3.1 的状态机与响应链路打通都还只是草案，未经实现与测试 22、23 验证。这是本轮审查点名的、真正可能让正常答题者完成了答题、后台却没有完成记录的风险，**在测试 22、23 通过前不得视为已解决**。
8. **flushPendingSave 生命周期（v4 设计已修、实现与测试未做）**：该函数在 main 里不存在；§3.2 的队列归属与 flush 语义未经实现与测试 24 验证。
9. **跨标签页铸造竞态**：多标签页同时首次铸造的串行化依赖服务端咨询锁 + 前端代次校验，未经测试 20 验证；localStorage `storage` 事件的时序在不同浏览器下有差异，需实测。
10. **Token 存储失败的兜底有限**：§3.4 要求写盘失败即停队列、给重试入口；但若用户设备长期写盘失败（如隐私模式 + 配额满），该会话事实上无法完成，需界面文案兜底说明，暂无自动降级方案。

## 8. 交付物（v5.2）

- [x] 两份更新后的草案：本文档（v5.1）+ 同目录 `c08-a-draft.sql`（v5.1，执行体与 v5 一致，SHA-256 对比见 §9）。
- [x] v5 → v5.1 差异：见 §0.3；v4 → v5 差异：见 §0.2；v3 → v4 差异：见 §0。
- [x] 迁移版本号对齐计划：见 §1.4（方案已写，**未执行**；执行须另行批准）。
- [ ] 测试库执行记录与 25 项测试结果：见 §4 末尾空表，**全部待填**（测试库执行尚未进行）。
- [x] 未解决风险清单：见 §7（共 10 项）。
- [x] v4 独立审查意见留档：R-1–R-9 已逐项落实（见 §0.2），N-1–N-6 与测试库验证清单全文留档于 §9。
- 本轮约束遵守情况：只改了审计仓库里的两份草案；未操作生产数据库，未执行生产 migration repair，未执行 db push，未关闭维护模式，未动其他文件；SQL 执行体与 v5 逐字节一致（SHA-256 见 §9）。

## 9. v5.2 附录：v4 独立审查意见留档（R-1–R-9 与 N-1–N-6）与 SQL 执行体 SHA-256 对比

- **来源**：v4 独立审查意见（2026-12-20 15:24，只读审查线；审查意见全文在本地 `goals/qianzhi-pw/hidden_files/c08-a-v4-review-20261220.md`，未改草案、未提交）。审查结论：没有进测试库的阻断项。R-1–R-9 已在本轮 v5 逐项落实（见 §0.2）；以下 N-1–N-6 与测试库验证清单**全文保留**，v5 未删除。
- **R-1–R-9 处理结果**：见 §0.2 逐项说明。

### N-1 至 N-6（仅记录，不须改草案，执行与实现时注意）

- N-1：`jsonb_build_object` 等 12 处无限定调用不是 bug（`pg_catalog` 隐式优先搜索），后人审查时勿误判。
- N-2：MD 行数差异自称 +163/−20、实测 +162/−19，属计数口径差异，无实质出入。
- N-3：`hashtextextended` 生产实查无法独立复核，但与 PostgreSQL 文档一致，且测试库执行即能验证（不存在会直接报错），风险低。
- N-4：测试 15 的“应用层错误不触发 fallback”需故障注入 harness，执行时补测试手段；测试 20 的 `storage` 事件时序因浏览器而异，执行时注明实测浏览器。
- N-5：`submissionStatus` 随 sessionStorage 持久化：刷新可恢复，关标签页后消失；本地 `couple-quiz-progress` 备份存在但 App 不从它恢复答案（既有行为，非 v4/v5 范围）。
- N-6：§3.1 的 score effect 改异步需重构成 IIFE 或 promise 链，草案未提，实现时注意。

### 测试库执行时才能验证的清单（不在草案阶段下结论，全部未跑）

1. SQL 在真实 Postgres 上的解析与执行（含 64 位咨询锁、`ON CONFLICT` 兜底、`NOTIFY`、幂等确认）——§4 全部 25 项回归未跑。
2. PostgREST“不补必填参数”前提：旧版 9 参数调用确实失败（测试 2）。
3. 新函数最终 ACL 实查：owner、`PUBLIC` 无 EXECUTE、`anon`/`authenticated` 有 EXECUTE、`service_role` 按调用链决定（测试 19）。
4. 全部前端行为类测试：20（跨标签页）、21（写盘失败）、22（刷新恢复三档）、23（完成重试）、24（flush 生命周期）、25（双通道首次均传输失败后重试）。
5. Repair 执行本身：须单独批准，执行时按 §1.4 前置核对 + 四步连续操作 + 收尾核对并留档；本次审查不批准 repair。

### SQL 执行体 SHA-256 对比（v5.1 原稿 vs v5.2 新稿）

- 对比范围：`c08-a-draft.sql` 中从 `begin;` 起至 `commit;`（含）为止的执行体，逐字节 SHA-256。
- v5.1 执行体 SHA-256：31c8c2436ee0a31d360227377b9d18d1fe5af339d7372579ec96934e8294983f
- v5.2 执行体 SHA-256：31c8c2436ee0a31d360227377b9d18d1fe5af339d7372579ec96934e8294983f
- 结论：v5.2 执行体与 v5.1 原稿逐字节相同，SHA-256 相同；本轮（v5.2）未改动任何执行体代码，仅修订 R-10、R-11 两处文字（见 §0.4）。
- 取值口径：从行首 `begin;` 起至行首 `commit;`（含）止的文本，末尾换行符不计。
- 历史：v5 执行体与 v4 原稿逐字节相同（SHA-256 同上）；v5.1 执行体与 v5 原稿逐字节相同（SHA-256 同上）。
