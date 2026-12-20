-- C-08-A 迁移草案 v5.2（未执行，仅供审查）
-- 决定：2026-12-20 用户选 A（首次提交由服务端铸造答题人 token）。
-- 归属：qznb 主仓 supabase/migrations（用户定），qznb-admin 不重复维护。
--   文件名时间戳待定：必须大于 origin/main 当前最新迁移
--   20261220170000_wo55_big12_credit.sql（2026-12-20 独立审查实查，见 R-9），
--   实施时重新 fetch origin/main 再编号，勿沿用过期本地工作区。
-- v5 说明（第四轮独立审查 2026-12-20 15:24，建议改 R-1–R-9 已落实，
--   生产迁移仍不批准）：
--   本文件执行体与 v4 一字未改（从 begin; 到 commit; 逐字节一致，
--   SHA-256 对比见配套文档 §9；数据库核心设计条件通过、待测试库验证）；
--   仅更新头部注释：R-7（statements 表述降级）、R-9（最新迁移基准订正）
--   与 R-1（mint_outcome_unknown 条件 (c) 累计口径引用）。
--   前端可靠性设计（submissionStatus 状态机、flushPendingSave 重构、
--   mintPending 持久化、Token 写盘校验、累计口径与输家页内恢复、
--   刷新恢复顺序）见配套文档
--   drafts/c08-a-migration-draft-20261220.md §3.1-§3.6 与 §4 测试 20-25。
-- v5.1 说明（纯文字修订三处，用户 2026-12-20 15:40 独立验证 v5 后提出）：
--   第一行版本标记由 v4 改为 v5.1；MD §3 条件 (d) 口径统一、MD 测试记录标题
--   由“待填：v3 SQL”改为“待填：v5 SQL”，详见配套文档 §0.3；
--   执行体与 v5 一字未改（从 begin; 到 commit; 逐字节一致，SHA-256 见配套文档 §9）。
-- v5.2 说明（纯文字修订两处，第五轮独立审查 R-10、R-11）：
--   第一行版本标记由 v5.1 改为 v5.2；配套文档 §8、§9 的轮次引用订正到当前轮次；
--   执行体与 v5.1 一字未改（从 begin; 到 commit; 逐字节一致，SHA-256 见配套文档 §9）。
-- 迁移源（v4 已纠正 v3 的错误结论）：
--   三份原始迁移在 qznb/main 上都存在，v4 已重新拉取全文核对：
--     20261205131224_couple_quiz_sessions.sql（原始建表，原 20261205213000 补档改名）
--     20261205214500_couple_quiz_no_downgrade.sql（防降级，upsert 加 where … or excluded.status='completed'）
--     20261220030200_couple_quiz_completed_immutable.sql（第 3 批，删掉 or 分支）
--   生产 schema_migrations 实际登记（用户 2026-12-20 12:23 只读核实：
--   version + name 已核实；statements 未留档核实，待执行前按配套文档
--   §1.4 前置核对逐行比对并留档，见 R-7）：
--     20261205131224 / couple_quiz_sessions
--     20261205131841 / couple_quiz_no_downgrade
--     20261219185125 / 20261220_couple_quiz_completed_immutable
--   后两项的 version 与仓库文件 version 前缀不同，名称能对应上；
--   “缺失迁移登记”已缩小为“版本号与仓库文件名不一致”，不要再写成生产完全没有登记。
--   收敛方案（只写方案，不执行）：先核对生产 statements 与 GitHub 文件内容一致，
--   再 metadata-only migration repair 对齐——20261205131841→20261205214500、
--   20261219185125→20261220030200（旧 version 标 reverted、仓库规范 version 标 applied，
--   四个操作连续完成，中间禁止 db push；避免重新执行较早的 no_downgrade、
--   短暂恢复已完成记录可被覆盖的旧行为）。详见配套文档 §1.4。
--   官方文档：https://supabase.com/docs/reference/cli/supabase-migration-repair
--   qznb-admin/main 另有独立 migrations 目录（2 份维护订阅迁移），C-08 不放那边。
-- 基底：生产 couple_quiz_submit 的实际定义（2026-12-20 只读 pg_get_functiondef 核对），
--   与最终文件 20261220030200 一致（where status <> 'completed'）。
-- 目标库：class-youth-archive2 (ldypnxxxgscibopgiaso)。
-- 旧数据：生产现 7 行全 in_progress、0 行 completed（2026-12-05~06），
--   全部冻结（hash 为 NULL → 拒绝再写），管理端仍可见，不删、不补 token。
--
-- v3 修改（第二轮审查）：
--   P0-1. p_token 去掉 DEFAULT NULL，改为必填参数。PostgREST 会给带默认值的参数补 NULL，
--     旧前端 9 参数调用仍能匹配新函数并铸造无人持有的 token；去掉默认值后旧调用无法匹配。
--     新前端首次铸造必须明确发送 p_token: <redacted>
--   P0-2. 铸造响应丢失与双通道 fallback 的冲突由前端状态机解决（服务端不新增状态）：
--     仅当“本次是新会话首次铸造 + 本地无 token + 同一次铸造流程内曾发生过无有效响应的
--     传输失败（累计口径，见配套文档 §3.5，R-1）+ 备用通道同请求
--     返回 invalid_token”四条件齐时，才进入 mint_outcome_unknown，废弃旧 id、生成新 id、
--     保留答案重试；普通 invalid_token（本次铸造流程内无任何传输失败）绝不自动换 id。
--   P0-3. completed 幂等确认：有效 token + 已 completed + 本次 p_status='completed'
--     → 返回成功确认 {ok:true, already_completed:true}，不写任何字段；
--     已 completed 且本次 p_status='in_progress' → 仍返回错误。
--   4. 咨询锁改为 64 位：pg_catalog.hashtextextended(p_id::text, 0)（生产实查存在，
--      签名 (text, bigint) → bigint），减少无关会话的锁冲突。
--   5. p_answers 校验拆成独立判断：先判 null / 非数组，再判长度，再判体积，
--      避免 jsonb_array_length 在非数组输入上抛错（SQL 的 OR 不保证求值顺序）。
--   6. 回滚桩保持 10 参数必填 p_token 签名，与新版一致，旧前端同样无法调用。
--
-- v2 已落实（保留）：
--   * pgcrypto 在 extensions schema（生产实查），gen_random_bytes / digest 一律 extensions. 限定，
--     其余一律 pg_catalog. 限定；search_path='' 时无限定调用会失败。
--   * 首次铸造只允许 in_progress：无 token 首建 completed 返回 mint_requires_in_progress。
--   * token 格式校验：64 位小写十六进制，否则 invalid_token（先于 digest，超长不进 digest）。
--   * 结尾 NOTIFY pgrst, 'reload schema'。
--   * 旧的 9 参数 void 版必须先 DROP，否则它仍可被调用、绕过 token 校验。

begin;

alter table public.couple_quiz_sessions
  add column if not exists responder_token_hash bytea,
  add column if not exists responder_token_created_at timestamptz;

comment on column public.couple_quiz_sessions.responder_token_hash is
  '答题人 capability token 的 SHA-256 哈希，只存哈希不存明文；NULL 表示旧会话（冻结，不可再写）。';
comment on column public.couple_quiz_sessions.responder_token_created_at is
  '答题人 token 铸造时间；NULL 表示旧会话。';

-- 先删旧签名，否则旧 void 版仍可被调用、绕过 token 校验。
drop function if exists public.couple_quiz_submit(uuid, text, text, text, timestamptz, timestamptz, numeric, int, jsonb);

create or replace function public.couple_quiz_submit(
  p_id uuid,
  p_to text,
  p_from text,
  p_status text,
  p_started_at timestamptz,
  p_finished_at timestamptz,
  p_total_seconds numeric,
  p_current_index int,
  p_answers jsonb,
  p_token text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_row public.couple_quiz_sessions%rowtype;
  v_exists boolean := false;
  v_inserted boolean := false;
  v_token text;
  v_hash bytea;
begin
  -- 输入校验（与生产现版一致，一字未改口径；answers 校验拆成独立判断，
  -- 避免 jsonb_array_length 在非数组输入上抛错）。
  if p_id is null then
    raise exception 'invalid session id';
  end if;
  if p_status is null or p_status not in ('in_progress', 'completed') then
    raise exception 'invalid status';
  end if;
  if pg_catalog.char_length(coalesce(p_to, '')) > 50
     or pg_catalog.char_length(coalesce(p_from, '')) > 50 then
    raise exception 'name too long';
  end if;
  if p_current_index is null or p_current_index < 0 or p_current_index > 30 then
    raise exception 'invalid current index';
  end if;
  if p_total_seconds is not null and (p_total_seconds < 0 or p_total_seconds > 86400) then
    raise exception 'invalid total seconds';
  end if;
  if p_answers is null then
    raise exception 'invalid answers';
  end if;
  if pg_catalog.jsonb_typeof(p_answers) <> 'array' then
    raise exception 'invalid answers';
  end if;
  if pg_catalog.jsonb_array_length(p_answers) > 30 then
    raise exception 'invalid answers';
  end if;
  if pg_catalog.pg_column_size(p_answers) >= 65536 then
    raise exception 'invalid answers';
  end if;

  -- 同一会话 id 的并发首次创建串行化（事务级咨询锁，随事务结束释放；
  -- 64 位锁键，减少无关会话的锁冲突）。
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_id::text, 0));

  select * into v_row
    from public.couple_quiz_sessions
   where id = p_id;
  v_exists := found;

  if not v_exists then
    -- 首次铸造只允许 in_progress：无 token 首建 completed 直接拒绝，
    -- 不许绕过进度阶段一步到位完成。
    if p_status <> 'in_progress' then
      return jsonb_build_object('ok', false, 'error', 'mint_requires_in_progress');
    end if;
    -- token 只能由服务端铸造，不接受客户端自选：调用方自带 token 来建行的一律拒绝。
    -- 注意 p_token 是必填参数：新前端首次铸造必须明确发送 p_token: null；
    -- 旧前端 9 参数调用无法匹配本函数（PostgREST 不会补必填参数）。
    if p_token is not null then
      return jsonb_build_object('ok', false, 'error', 'unexpected_token');
    end if;
    -- pgcrypto 在 extensions schema（生产实查）：search_path='' 时必须写限定名，
    -- 无限定调用会在运行时报 function does not exist。
    v_token := pg_catalog.encode(extensions.gen_random_bytes(32), 'hex');
    v_hash := extensions.digest(v_token, 'sha256');
    insert into public.couple_quiz_sessions (
      id, to_name, from_name, status, started_at, finished_at,
      total_seconds, current_index, answers, updated_at,
      responder_token_hash, responder_token_created_at
    ) values (
      p_id,
      coalesce(p_to, ''),
      coalesce(p_from, ''),
      p_status,
      p_started_at,
      p_finished_at,
      p_total_seconds,
      p_current_index,
      p_answers,
      pg_catalog.now(),
      v_hash,
      pg_catalog.now()
    )
    on conflict (id) do nothing;
    v_inserted := found;
    if v_inserted then
      -- 明文只返回这一次，前端收到后立即与 session id 一起存 localStorage。
      return jsonb_build_object('ok', true, 'minted', true, 'token', v_token);
    end if;
    -- 并发下另一事务先建行：重新读行，走下面的验 token 分支。
    select * into v_row
      from public.couple_quiz_sessions
     where id = p_id;
    v_exists := found;
    if not v_exists then
      return jsonb_build_object('ok', false, 'error', 'session_not_found');
    end if;
  end if;

  -- 行已存在：旧会话无 hash → 冻结，不可再写（不补发 token）。
  if v_row.responder_token_hash is null then
    return jsonb_build_object('ok', false, 'error', 'session_frozen');
  end if;
  -- token 格式校验先于哈希校验：64 位小写十六进制（gen_random_bytes(32) 的 hex 形式）；
  -- 超长 / 非十六进制 token 直接拒绝，不进 digest。
  if p_token is null
     or pg_catalog.char_length(p_token) <> 64
     or p_token !~ '^[0-9a-f]{64}$'
     or extensions.digest(p_token, 'sha256') <> v_row.responder_token_hash then
    return jsonb_build_object('ok', false, 'error', 'invalid_token');
  end if;
  -- 已完成会话：本次同样提交 completed → 幂等成功确认，不写任何字段
  -- （完成请求的响应丢失后重试走这里）；本次提交 in_progress → 仍拒绝。
  if v_row.status = 'completed' then
    if p_status = 'completed' then
      return jsonb_build_object('ok', true, 'minted', false, 'already_completed', true);
    end if;
    return jsonb_build_object('ok', false, 'error', 'already_completed');
  end if;

  -- 更新：to_name / from_name 冻结，不再改写；其余沿用现版口径。
  update public.couple_quiz_sessions set
    status = p_status,
    started_at = p_started_at,
    finished_at = p_finished_at,
    total_seconds = p_total_seconds,
    current_index = p_current_index,
    answers = p_answers,
    updated_at = pg_catalog.now()
  where id = p_id
    and status <> 'completed';
  if not found then
    -- 竞态：检查通过后、更新前被另一请求完成了。重读一行再定性，
    -- completed 的重试按幂等确认处理，不误报错误。
    select * into v_row
      from public.couple_quiz_sessions
     where id = p_id;
    if found and v_row.status = 'completed' and p_status = 'completed' then
      return jsonb_build_object('ok', true, 'minted', false, 'already_completed', true);
    end if;
    return jsonb_build_object('ok', false, 'error', 'already_completed');
  end if;

  return jsonb_build_object('ok', true, 'minted', false);
end;
$function$;

-- couple_quiz_admin_list 不改：它用显式列清单（id、to_name、from_name、status、
-- started_at、finished_at、total_seconds、current_index、answers、created_at、
-- updated_at），新加的两列不在清单里，管理端拿不到 token 明文也拿不到哈希。
-- 回归断言须覆盖这一点（见审查文档）。

revoke all on function public.couple_quiz_submit(uuid, text, text, text, timestamptz, timestamptz, numeric, int, jsonb, text) from public;
grant execute on function public.couple_quiz_submit(uuid, text, text, text, timestamptz, timestamptz, numeric, int, jsonb, text) to anon, authenticated;

commit;

-- PostgREST 刷新 schema 缓存（新签名否则可能继续报旧函数不存在 / 参数不匹配）。
notify pgrst, 'reload schema';

-- 回滚方案（单独的新迁移文件执行，绝不编辑已应用的迁移；绝不恢复旧 9 参数函数）：
--   1. 前置快照（apply 前）：记录 couple_quiz_sessions 行数与最新 updated_at；
--      需要时用 pg_dump 单表备份。回滚不删列、不删哈希（删了就毁掉已铸造的 token，
--      堵死向前修复的路）。
--   2. 回滚迁移：把 couple_quiz_submit（10 参数 jsonb 版，p_token 必填）函数体替换为桩，
--      一律返回 jsonb_build_object('ok', false, 'error', 'quiz_disabled')，
--      不写表。前端保持 C-08-A 版（它会把 {ok:false} 显示给用户），
--      不要把前端回滚到旧的静默吞错版。
--   3. 验证：submit 返回 quiz_disabled；admin_list 仍可读；维护模式状态不动。
--   4. 之后只向前修复，不重开无归属校验的写入入口。
