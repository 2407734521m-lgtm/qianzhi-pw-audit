-- C-08-A 迁移草案 v2（未执行，仅供审查）
-- 决定：2026-12-20 用户选 A（首次提交由服务端铸造答题人 token）。
-- 归属：建议放 qznb 主仓 supabase/migrations（用户定），文件名时间戳待定——
--   须先 fetch origin/main 核对最新迁移再编号；本地 ~/workspace/qznb 已过期
--   （HEAD e895dff，behind origin/main 18 提交，最新迁移文件停在 20261121），
--   不能以本地工作区为准。qznb-admin 不重复维护同一份迁移。
-- 前置缺口：第 3 批迁移（couple_quiz_completed_immutable）的文件在 qznb、
--   qznb-admin、qznb-couple-quiz-admin 三处工作区均不存在，生产 schema_migrations
--   里只有时间戳版本号、无法按名映射。实施前须先在 origin/main 上定位第 3 批文件；
--   若 origin/main 上也没有，须先把第 3 批（及原始 20261205213000）补档进 qznb 主仓，
--   再接本迁移，否则迁移链断档。单权威源未闭环前不要 apply。
-- 基底：生产 couple_quiz_submit 的实际定义（2026-12-20 只读 pg_get_functiondef 核对）。
--   不要以仓库 20261205213000 版为准：该版 upsert 缺少 `where status <> 'completed'`
--  （第 3 批已在生产补上，仓库文件未同步）。
-- 目标库：class-youth-archive2 (ldypnxxxgscibopgiaso)。
-- 旧数据：生产现 7 行全 in_progress、0 行 completed（2026-12-05~06），
--   全部冻结（hash 为 NULL → 拒绝再写），管理端仍可见，不删、不补 token。
--
-- v2 修改（第一轮审查）：
--   1. pgcrypto 在 extensions schema（生产实查），search_path='' 时无限定调用会失败。
--      gen_random_bytes / digest 一律写 extensions. 限定；其余一律写 pg_catalog. 限定。
--   2. 首次铸造只允许 in_progress：无 token 首建 completed 直接拒绝。
--   3. token 格式校验：64 位小写十六进制，否则 invalid_token（先于 digest 校验，
--      超长 token 不进 digest）。
--   4. 结尾 NOTIFY pgrst, 'reload schema'（PostgREST 刷新 schema 缓存）。
--   5. 附回滚方案（见文件末尾注释）：回滚绝不恢复旧的 9 参数无归属校验函数。
--
-- 关键点（v1 已有，保留）：
--   * 旧的 9 参数 void 版必须先 DROP，否则它仍可被调用、绕过 token 校验
--     （PostgREST 按参数匹配，旧签名留着就是一条旁路）。
--   * 铸造必须原子：同一会话 id 的并发首次创建用 pg_advisory_xact_lock 串行化，
--     再加 INSERT ... ON CONFLICT DO NOTHING 兜底；FOUND 用完立刻存变量
--     （P0-1 的教训：聚合/后续查询会冲掉 FOUND）。
--   * 只存 SHA-256 哈希，不存明文；明文只在铸造成功时返回一次。
--   * 认证类失败一律返回 jsonb {ok:false, error:...}，不 raise，
--     使 api.qianzhi.pw 代理与 Supabase 直连两通道的响应协议完全一致；
--     输入格式校验仍沿用现版的 raise（与现版行为一致）。
--   * to/from 只在建行时写入，之后冻结；completed 一律不可覆盖，
--     也不许 completed → in_progress 回退。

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
  p_token text default null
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
  -- 输入校验（与生产现版一致，一字未改口径）。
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
  if p_answers is null
     or pg_catalog.jsonb_typeof(p_answers) <> 'array'
     or pg_catalog.jsonb_array_length(p_answers) > 30
     or pg_catalog.pg_column_size(p_answers) >= 65536 then
    raise exception 'invalid answers';
  end if;

  -- 同一会话 id 的并发首次创建串行化（事务级咨询锁，随事务结束释放）。
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtext(p_id::text));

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
  -- 已完成不可覆盖，也不可回退成 in_progress。
  if v_row.status = 'completed' then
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
--   2. 回滚迁移：把 couple_quiz_submit（10 参数 jsonb 版）函数体替换为桩，
--      一律返回 jsonb_build_object('ok', false, 'error', 'quiz_disabled')，
--      不写表。前端保持 C-08-A 版（它会把 {ok:false} 显示给用户），
--      不要把前端回滚到旧的静默吞错版。
--   3. 验证：submit 返回 quiz_disabled；admin_list 仍可读；维护模式状态不动。
--   4. 之后只向前修复，不重开无归属校验的写入入口。
