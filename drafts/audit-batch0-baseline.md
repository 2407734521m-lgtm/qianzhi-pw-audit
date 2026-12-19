# 审计修复第 0 批：基线复核表（live main）

- 任务：第 0 批基线复核。只做核对，未改任何代码、未改生产库、未提交、未删文件。
- 复核日期：2026-12-20 02:11–02:25 CST
- 审计报告：`~/workspace/goals/qianzhi-pw/files/qianzhi-pw-全站深度审计报告-2026-12-20.md`
- 分线底稿：`~/workspace/goals/qianzhi-pw/hidden_files/audit-A~E-*.md`

## 1. 基线

| 仓库 | 基线提交 | 说明 |
|---|---|---|
| qznb（主站） | `f6c1a47`（origin/main，2026-12-20 01:41 +0800，Merge PR #1156 工单 #55 第 4 批审批流后端） | 本地 origin/main 已有引用，直接使用，未 fetch（开始时约 30 分钟前，比审计基线 7176eb20 新一个合并） |
| qznb-admin（新后台） | `dabdb51`（origin/main，2026-12-20 01:47 +0800，Merge PR #25 原生版发布自动补齐） | 同上，直接使用，未 fetch |
| 干净对照 worktree | `~/workspace/qznb-audit-main`（detached HEAD f6c1a47）、`~/workspace/qznb-admin-audit-main`（detached HEAD dabdb51） | 新建的独立 worktree；`~/workspace/qznb` 与 `~/workspace/qznb-admin` 现有工作区未动，构建后两 worktree `git status` 均干净 |

## 2. 构建 / 类型 / 测试实测（干净 main）

| 检查 | 命令 | 结果 | 耗时 |
|---|---|---|---|
| qznb `typecheck` | `npm run typecheck` | ✅ 通过，0 错误 | 16.4 s |
| qznb `build` | `npm run build` | ✅ 通过，`✓ built in 11.75s`，有 >500KB 分块警告 | 12.6 s |
| qznb `test:unit` | `npm run test:unit` | ✅ **138 文件 / 1661 测试全部通过** | 116.7 s（测试本身；vitest 提示 `isolate: false` 可省约 60 s） |
| qznb-admin `build` | `npm run build`（vue-tsc + vite build，pnpm 安装依赖） | ✅ **通过，`✓ built in 3m 53s`** | 总计 5m 31 s |

说明：
- qznb-admin 依赖用 pnpm 安装（仓内有 `pnpm-lock.yaml`，`npm ci` 不可用）；`pnpm install --frozen-lockfile` 31.8 s。
- qznb-admin 构建通过，**推翻 E 线 D-02“构建红灯”**：干净 HEAD 下 `src/utils/pinyinInitials.ts` 存在，`accounts/index.vue:676` 的引用能对上；审计时的 TS2307 只是 WIP 工作区状态。
- qznb 构建产物（main）：`Admin-*.js` 1,030.17 KB（gzip 277.21 KB）为最大单分块，比分支的 363 KB 大得多；`App-*.js` 414.15 KB（gzip 122.37 KB）；新增 `snapdom-*.js` 434.18 KB（gzip 145.64 KB）；`Chat-*.js` 257.66 KB；`dist` 总计 60 MB（分支 36 MB）。
- qznb-admin 构建产物：最大 `index-DOaqpiQd.js` 1,657.58 KB（gzip 527.62 KB），echarts 748.03 KB。

## 3. 规模对照（分支 → main）

| 指标 | 审计分支（ae3b0af） | live main（f6c1a47 / dabdb51） |
|---|---|---|
| 迁移文件 | 127 个 | **206 个 `.sql`**（+ `split/` 5 个文件；生产已应用约 212 条，含 P0 修复那条，见 §4） |
| 测试文件 / 测试数 | 45 / 329 | **138 / 1661，全部通过** |
| Chat.tsx 行数 | 3,304 | **4,609**（审计报告称 live main“约 6600+ 行”有误，以本次实测为准） |
| 主站路由 `<Route` | 47 条 | **58 条**（含 /jobs×3、/liquid-glass 等） |
| src 文件数 / 总行数 | 397 / 91,082 | 895 文件（含全部类型）/ 226,919 行（ts/tsx/css 合计，口径与分支的 find 一致） |
| `!important`（src 内 CSS 出现次数） | 4,547（B/D 线）/ 4,182（E 线，口径不同） | **6,991**（本次方法：`grep -rho '!important' src --include='*.css' \| wc -l`，出现次数口径） |

## 4. 复核表

 verdict 口径：**已不存在** = 审计结论在 main 上被推翻（多为分支陈旧造成的假阳性）；**仍成立** = 在 main 上复核仍成立；**部分成立** = 核心成立但范围/数字有变。

| # | 审计项 | verdict | main 上的证据 |
|---|---|---|---|
| 1 | /jobs 招聘站在本树完全消失 | **已不存在** | `src/pages/Jobs.tsx`、`JobDetail.tsx`、`JobStatus.tsx` 均存在；路由 `src/App.tsx:1742-1744` 与 `:1953-1955`（/jobs、/jobs/status、/jobs/:id）；`App.tsx:717-718` 招聘页对外公开注释 |
| 2 | `broadcast-wake` 频道在本树 src 0 命中 | **已不存在** | `src/lib/broadcastWake.ts:9`（`BROADCAST_WAKE_CHANNEL = 'broadcast-wake'`）；`src/components/BroadcastPopup.tsx:252` 注释 |
| 3 | `_128`/`_480` 小图派生全仓 0 命中，疑似 PR #1048 回退 | **已不存在** | `src/lib/media.ts:76-77` 小图路径约定注释；`src/lib/mediaThumb.test.ts:8-19`（_128/_480 派生测试）；PR #1048 在 main 上完好 |
| 4 | 液态玻璃 1–3 批与演示页修复不在本树 | **已在 main** | `src/components/liquid-glass/` 32 项；`/liquid-glass` 路由 `App.tsx:1962`；批 1 `Home.tsx:482` GlassButton、`LoveWall.tsx:578` GlassTabs；批 3 GlassDialog/Accordion/DateReel 均存在；修复：`Member.tsx:460` GlassBadge `speed={0}`、`Login.tsx:478-489` `size="lg"` + LiquidGlassInput |
| 5 | 5 个 RPC 前端调、本地迁移无定义 | **已不存在** | 全部在 main 迁移中有定义：`bump_page_view` / `get_page_views` → `20261121103000_restrict_public_page_view_rpc.sql`；`public_admin_app_update` → `20261121095000_audit_phase5_drift_convergence.sql`；`withdraw_friend_request` → `20261121124000_revoke_anon_withdraw_friend_request.sql`；`clear_game_profile` → `016_member_data_rpc_privacy.sql`（另见 `20261122170000_drift_baseline.sql`） |
| 6 | 迁移文件数 127、测试 45/329 | **已不存在** | 见 §3：迁移 206、测试 138/1661 全过 |
| 7 | Chat.tsx live 约 6600+ 行 | **数字有误** | 实测 4,609 行 |
| 8 | 新后台快速入口 8/11 指向未注册路由 | **部分成立** | 实测 4/11 未注册：`Analysis`、`Chat`、`Register`、`ForgetPassword`（`src/config/modules/fastEnter.ts`）；已注册：Console、Fireworks、ChangeLog、Login、Pricing、UserCenter、ArticleComment。点击走 `router.push({ name })`（`art-fast-enter/index.vue:226`），未注册的点按会失败。审计称 8/11 有误 |
| 9 | P0-06 Chat 消息全量加载（无 range/limit） | **部分成立（已大幅缓解）** | `Chat.tsx:1113` `PAGE_SIZE = 50`，加载用 `.limit(PAGE_SIZE)` 倒序（`:1252`、`:1289`）；`loadOlder()` 游标分页 + `hasMoreOlder`（`:1281`、`:1788`）；Realtime 改走增量 `handleRealtimeMessage`（`:1410` 起）；12 秒轮询已无（无 12000 命中）。残留：仍是 `select('*')` 全列；首次仍拉 50 条全列 |
| 10 | 首页 `love_wall_published()` 无 limit | **仍成立** | `src/pages/Home.tsx:227` 仍无 limit（并行三路中的一路）；`member_directory(lim:100)` 也仍在（`:280`） |
| 11 | 3 处 `void supabase.rpc` 静默不执行（D-01） | **已不存在** | `BroadcastPopup.tsx:278,301` 与 `Login.tsx:226` 现在均带 `.then(() => undefined, () => undefined)`；BroadcastPopup 内注释明确写了“之前用 void 直接丢弃导致 view 事件从未落库”的教训 |
| 12 | 旧后台 `broadcast` 死入口（D-L-01） | **已不存在** | `Admin.tsx:109` TABS_ALL 已有 `['broadcast', '广播', false]`，`:447` 已有渲染分支 `{tab === 'broadcast' && <AdminBroadcast …>}` |
| 13 | `guest_browse_enabled` 写错 key 嫌疑（D-L-30③） | **已不存在（误报）** | site_settings 的 key 本来就是 `guest_browse_enabled`（`20261107170000_guest_access_controls.sql:20`、`20261107173000_admin_guest_access_controls.sql:17`）；`guest_browse_available` 是 RPC 函数名，不是设置 key（`App.tsx:1537` 等读的是函数返回值语义的派生字段） |
| 14 | `/music` 是占位空 div | **仍成立** | `src/App.tsx:1957` 仍只渲染空 div |
| 15 | 顶栏 LiquidGlass 被 CSS 隐藏但仍初始化 WebGL（B-1） | **仍成立（且范围更大）** | `App.tsx:1897` 仍挂载 `renderer="webgl"` 的 LiquidGlass；`styles-ios26-liquid-glass.css:347,350` 在桌面（min-width:769px）与手机（max-width:768px）两个媒体查询里都 `display:none !important`——即全宽度都被隐藏，但实例仍初始化 |
| 16 | App 常驻轮询 5 秒 + 15 秒 | **仍成立** | `App.tsx:1496` 维护校验每 5 秒；`:1523` `refreshSiteConfig` 每 15 秒；另 presence 心跳 60 秒（`:1630`） |
| 17 | Friends 15 秒轮询 | **仍成立** | `src/pages/Friends.tsx:605` `setInterval(..., 15000)` |
| 18 | 无入口路由（/topics、/wishes、/capsule、/fate-notebook） | **仍成立** | main 上对 `nav('/topics')` / `to="/wishes"` 等模式仍 0 命中 |
| 19 | `/admin` 死路由 | **仍成立** | `App.tsx:2003` 仍有 `/admin` 路由（AdminRoute） |
| 20 | qznb-admin 构建失败 TS2307（D-02） | **已不存在** | 干净 HEAD 构建通过（见 §2）；`src/utils/pinyinInitials.ts` 在 main 上存在 |
| 21 | `!important` 约 4,500 处 | **仍成立（数字更大）** | main 上 6,991 次（出现次数口径，见 §3） |
| 22 | P0 修复（guard_profile_role_change）在仓库里 | **仍不存在于仓库** | main 迁移与 src 中 0 命中。P0 修复只落在生产库（迁移 `20261220_profiles_self_promotion_fix`，直接经 API 应用），仓库未补档——第 9 批必须补 |

## 5. 结论：后续批次可直接开工的项

**已推翻、后续批次不用再修（8 项）：** /jobs 消失、broadcast-wake 缺失、_128/_480 回退、5 个 RPC 无定义、void rpc ×3、旧后台 broadcast 死入口、guest_browse_enabled 误报、qznb-admin 构建红灯；测试 329 的口径问题也已澄清（1661 全过）。

**仍成立、可直接开工（按报告第 1–10 批）：**
- 第 2 批（Chat/首页分页）：Chat 已部分缓解——剩下的工作是 `select('*')` 改按需列 + 首页 `love_wall_published()` 加 limit；12 秒轮询与全量重拉已不存在，不用再修。
- 第 3 批（P1 安全）：C-02/C-04/C-05/C-06/C-07/C-08/C-09 均未在本批复核生产库，默认仍成立（安全线结论基于生产库元数据，不受分支影响）。
- 第 4 批（首屏拆包 + 玻璃条件渲染）：顶栏玻璃全宽度隐藏仍初始化，仍成立；但首屏 preload 清单在 main 上已变（新增 scrollPause、userPreferences、useScrollLock、preload-helper、engine、style 等分块），B 线的 368 KB 数字需在 main 上重测。
- 第 5 批（死入口与空路由）：/music 空 div 仍成立；broadcast 已修，不用再做；无入口路由 4 条仍成立。
- 第 6 批（代码）：void rpc 已修，不用再做；空 catch 与 `any` 未在本批复核，默认仍成立。
- 第 7–10 批：按原计划；第 9 批须补 P0 修复的仓库迁移记录（§4 第 22 项）。

**需在各批动手前重测的数字：** 首屏 gzip 总量（main 的 preload 清单与分块已变）、`!important` 总量（6,991）、Admin 分块 1,030 KB（gzip 277 KB）、dist 60 MB。

## 6. 未验证项

- 未 fetch：基线是本地 origin/main（f6c1a47 / dabdb51，复核开始时约 30 分钟前）；此后若有新合并，本表不覆盖。
- 未登录、无浏览器实测：所有“点按”类结论仍为静态核对。
- 未连生产库复核 C 线安全项（C-02 等默认仍成立，未重测）。
- 未跑 `test:e2e`、未跑样式契约脚本、未跑 music/radio 构建。
- 构建副作用：qznb-admin 构建时自动改写了 `src/types/import/components.d.ts`（unplugin-vue-components 自动生成），已在复核 worktree 内 `git checkout` 还原，两 worktree 最终均干净；原始工作区未动（其未提交改动与复核前一致）。
