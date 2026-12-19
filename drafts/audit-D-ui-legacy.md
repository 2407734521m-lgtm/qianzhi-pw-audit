# D 线审计报告：UI 一致性与旧代码 / 遗留审计

- 审计线：D（UI 与旧代码/遗留）
- 日期：2026-12-20（基线：qznb 本地 HEAD `ae3b0af`，含未提交改动；qznb-admin 未记录 HEAD，以文件现状为准）
- 方式：只读。读代码、路由、CSS、package.json、迁移定义、grep/脚本统计；**未改任何代码，未删文件，未跑迁移，未动 Dock 逻辑**。未登录任何账号、未做浏览器实测——凡标“待真机/登录态核对”的项均未验证通过。
- 前置阅读：`~/workspace/qznb/DESIGN.md`（设计系统 v1.0）、`AUDIT_PHASE_1~4.md`（第 4 阶段已确认旧后台多处死入口，部分在本报告复核时已修复，见 D-L-01 备注）。
- 方向红线：简洁现代、白色纸面质感、手机优先；**不提议回深海蓝加青绿**；首页 Dock 与长按液态玻璃交互只记录问题、不擅自改动。

## 统计总览（本线实测数字）

| 维度 | 数字 | 口径 |
|---|---|---|
| 主站 CSS 文件 | 41 个全局/页面/组件样式表（另有 fx.css 等组件内样式） | `src/*.css` + `src/pages/*.css` + `src/components/*.css`，合计源码约 989 KB |
| `!important` 总数 | **4,547 处**（.css 内）+ 39 处（tsx 内联 `<style>`/style 字符串） | `grep -o '!important'` 全仓统计 |
| 旧后台 CSS | 18 个 `styles-admin-*.css`，合计约 309 KB，`Admin.tsx` 一次性全量引入 | 全部 18 个均被 import，无零引用文件——问题是层叠而非死文件 |
| 内联 `style={{}}` | 1,875 处 | 全仓 tsx 统计 |
| 主站页面 | 66 个 `src/pages/*.tsx`（含 `admin/` 13 个）+ 131 个 `src/components/*.tsx` | 不含测试文件 |
| 主站路由 | 约 50 条（`App.tsx:1496-1545`），含 3 条纯重定向 | 见 D-L-02 |
| 零引用组件（确认死） | **2 个** | 见 D-L-07 |
| 未使用依赖（确认） | **1 个**：`@electric-sql/pglite`（0 处引用） | 见 D-L-12 |
| 迁移定义函数 | 169 个；前端 `.rpc()` 调用 119 个 distinct；Edge 另调 15 个 | 见 D-L-13（41 个无前端/Edge 直接调用，多为内部/触发器函数，**不可直接判死**） |
| 新后台 Vue 文件 | 211 个，views 134 个 | 见 D-L-09 |
| 电台/波形站 JS | radio 107 个 JS 文件（7.5 MB）、wave 108 个（8.1 MB），近乎全量重复 | 见 D-L-11 |
| 音乐子模块 | `music/folia` 74 MB（detached HEAD `a44758bbc`） | 见 D-L-10 |

---

## A. UI 一致性问题表

> 证据格式：文件:行 + 可复核的描述。P 级按总任务书口径：P0 数据安全/核心不可用；P1 明显影响核心功能、性能或主要体验；P2 影响部分功能/页面体验/维护效率；P3 细节优化。**本线无 P0**（安全类归其他线；但 D-UI-01 的覆盖链是 P1 级维护风险）。

### A1. 旧视觉仍在生效：深海军蓝块未删除，靠 `!important` 反向覆盖

| # | 问题 | 证据 | P | 处置建议 |
|---|---|---|---|---|
| D-UI-01 | `styles.css:386` 起整段「用户端视觉统一：青春档案 · 深海军蓝电影感」仍是有效样式：`.page .hero` 深藏青渐变底白字、`.page .card/.mcard` 深蓝渐变、` .page .searchbar` 深蓝毛玻璃面板。现行浅色外观全靠后加载的 `styles-light-cleanup.css` 用 `!important` 逐条盖回去（文件头自述“只剩两处还在生效”）。删/调任一文件顺序即复发；且 `.page .card` 深蓝底是否被完全盖住未逐页核对（cleanup 只显式处理了 hero/searchbar/表单控件，`.page .card` 背景未在 cleanup 出现）。 | `src/styles.css:386-~470`；`src/styles-light-cleanup.css:1-21`（注释自认）；`grep`：`light-cleanup` 只覆盖 hero/searchbar/input，未提 `.page .card` | P1 | 删除 styles.css 深海块（先灰度：逐页截图比对 hero/card/searchbar 三处，确认无页面依赖深蓝底后再删）；cleanup 文件随之删除。不要再加一层覆盖。 |
| D-UI-02 | 青绿（teal）旧 accent 仍散落在 4 处可达界面，与现行暖橙主按钮/冷调蓝私信冲突：① 位置分享弹窗主按钮 `linear-gradient(135deg,#176477,#2c9999)` + 徽标 `#eaf5f5/#176477`（`src/App.tsx:1681,1727`，10px 小字徽标）；② 我的内容图标 `#eaf4f5/#176477`（`src/pages/MeContent.tsx:112`）；③ 成长页数字与标记 `#176477`（`src/pages/MeGrowth.tsx:169,187`）；④ 旧后台 `styles-admin-unified.css:64` 超时按钮 `#176477 !important`。另两个后台弹窗发送按钮用 `#188b94→#39b9bd` / `#157c86→#269ea0` 渐变。 | 上述行号；另 `grep 176477\|188b94\|157c86` 共约 10 处 | P2 | 统一换现行 token：主按钮走暖橙渐变（用户已定 `linear-gradient(135deg,#de8f3e,#bf671f)`），次级信息色走冷蓝/中性。先改 App.tsx 位置弹窗（全员可达），再改 MeContent/MeGrowth，后台两弹窗随后台视觉走。 |
| D-UI-03 | 4 个旧后台弹窗/卡片仍是深色底，与旧后台现行浅色纸面冲突：`AdminMemberMessageComposer.tsx:17,32,44`（`#020711d9` 遮罩 + `#17243a→#0b1423` 渐变 + `#081321` 输入框）；`AdminMemberModeration.tsx:19,64,184,230`（同款深色 + `#101c2d` 输入框）；`AdminNotificationCenter.tsx:174,184-186`（`#080d1c` 白字输入框）；`AdminSongWall.tsx:8`（卡片 `#11182b`）。共 11 处硬编码深色值。 | `grep '#0b1423\|#101c2d\|#080d1c\|#11182b' src/components/Admin*.tsx` = 11 处，4 个文件 | P2 | 按新后台（qznb-admin）浅色走：白底输入框 + 浅边 + 深字；遮罩改浅/中性。注意：旧后台是否仍在用以 admin.qianzhi.pw 切向新后台为准——若旧后台已下线，修这 4 处改为“随旧后台下线删除”，不要单独重做。 |
| D-UI-04 | 品牌残留仍在代码层（非 UI 显示，但会随数据回流进界面）：`src/lib/brand.ts:4,10-11` 退役标题/副标题表含「堯 / 我们的班级 / 青春档案 / 连接人与内容」（属有意兼容逻辑，读库旧值时回退，保留）；`src/styles-motion-premium.css:1` 注释「Premium motion layer for 堯」；`src/styles.css:386` 注释「青春档案 · 深海军蓝电影感」（随 D-UI-01 删除）。另生产 `site_subtitle` 仍为「连接人与内容」（AUDIT_PHASE_4 C 线 S7 已报，属数据侧，非代码）。 | 上述行号；AUDIT_PHASE_4.md S7 | P3 | 代码注释随 D-UI-01 清理；`brand.ts` 兼容表保留（删了会使旧库值直显）；生产 `site_subtitle` 改值需用户确认后由数据线处理。 |
| D-UI-05 | 私信列表深色问题已修（复核通过，非问题）：现 `src/pages/Friends.chatcn.css` 与 `Friends.tsx:849-939` 内联覆盖均为白底（`background:#fff !important`、`#edf0f2` 等），Roshan 深色 `#333` 底已不存在。保留记录以免后人“修复”已修好的项。 | `src/pages/Friends.tsx:849,929`；`Friends.chatcn.css` 无 `#333` 背景 | — | 不做。 |

### A2. 样式层叠失控：覆盖链、圆角/字号/颜色动物园

| # | 问题 | 证据 | P | 处置建议 |
|---|---|---|---|---|
| D-UI-06 | **4,547 处 `!important`**，分布极不均匀：`Chat.polish.css` 1,009 处（文件 4,360 行、141 KB，单文件占全站 22%）；`styles-quiet-editorial-detail.css` 344；`styles-ios26-liquid-glass.css` 309；`styles-quiet-premium.css` 256；`styles-quiet-community-detail.css` 247；`MeHub.polish.css` 160；`styles-admin-wallpaper.css` 157；`styles-admin-unified.css` 136；`styles.css` 134；`styles-admin-cinematic.css` 131；`styles-admin-paper.css` 128；`styles-admin-reference-glass.css` 125；`styles-admin-pages.css` 123；`styles-admin-reference-match.css` 113。另 `main.tsx` 注释多次出现“必须最后加载 / 必须最最后引入”（`Admin.tsx:18-27` 6 处“最后/最最后”），顺序即语义，新人改一处即崩一片。 | `grep -rn --include='*.css' -c '!important'` 全表（本报告统计总览）；`src/main.tsx:21-51`；`src/pages/Admin.tsx:18-27` | P1 | 分批收敛，不许一刀删：① 先冻结——新样式禁 `!important`（`check-style-contracts.mjs` 加阈值门）；② 按文件拆：Chat.polish.css 拆为“布局/气泡/输入/弹窗”四段并逐段去 `!important`（每段上线后真机核对）；③ 三个 `quiet-*` + `ios26-liquid-glass` 合并为一套 token，删重复覆盖；④ 旧后台 18 个 admin 样式随旧后台下线删除，不单独重构。 |
| D-UI-07 | 圆角无刻度：CSS 中 `border-radius` 取值横跨 6/8/9/10/11/12/13/14/16/18/20/22/24/26/28/30/50%/99px/999px（`99` 出现 80 次、`999px` 80 次、`50%` 99 次、另 `999` 不带单位混用）；tsx 内联 `borderRadius` 同样有 999/12/10/16/18/14/13/11/99/24/9/20/26/8/22/4/28/15/30/2 共 20 档。DESIGN.md §3.3 只定义 8/12/16/20/药丸五档。 | `grep -rhoE 'border-radius:[^;]+'` 统计；`grep -rhoE 'borderRadius: [0-9]+'` 统计 | P2 | 定五档 token（8/12/16/20/999）并 codemod 映射：9/10/11→12 前先截图核对，13/14→16，22/24/26/28/30 逐处确认（多为弹窗/大卡，宜 20）。先做新后台与主站高频页，后做旧后台（或随下线删）。 |
| D-UI-08 | 字号无下限：`font-size` 7px/8px/9px 大量存在（9px 57 处、8px 16 处、7px 14 处，仅 .css 统计），集中在 `Explore.css:80,230`、`FateNotebook.css:88,115,251,303`、`GuestBrowse.css:103,117`、`GuestPosts.css:7`、`MeHub.css:237,288,326,346,400`、`App.tsx:1681`（10px 徽标）。DESIGN.md §3.2 要求 caption 最小 12px（“where practical”）。手机上 7–9px 几乎不可读。 | 同左；`grep -rhoE 'font-size:[ ]*[0-9]+px'`：11px 164 处、12px 135 处、13px 122 处、10px 96 处 | P2 | 全站字号下限提到 11px（eyebrow/角标类）/正文 12px；7–9px 处逐个提档并核对不溢出。先改 MeHub.css（5 处）与 FateNotebook.css（4 处）。 |
| D-UI-09 | 颜色硬编码：tsx 内联十六进制色 Top 值：`#ffffff` 111 次、`#22314a` 44、`#f8fafc` 34、`#e2e8f0` 28、`#202632` 27、`#172033` 24、`#606673` 20、`#64748b` 17、`#16835d` 16……同一语义多值并存（如深墨 `#202632` vs `#172033` vs `#1c2733` vs `#1f2a3a`；中灰 `#606673` vs `#64748b` vs `#68707c`）。DESIGN.md §3.1 的 token（`--qz-ink #20242A` 等）在组件层基本没被用。 | `grep -rhoE '#[0-9a-fA-F]{6}' src --include='*.tsx'` 统计；`src/styles-ios26-tokens.css` 存在但组件少引用 | P2 | 先把 Top 10 色值映射进 token（ink/ink-secondary/muted/border/surface），新代码禁硬编码；旧代码随页面重构逐步替换，不单独立项全量改。 |
| D-UI-10 | 1,875 处内联 `style={{}}`，且 39 处内联 CSS 字符串含 `!important`（重灾区 `SettingsShell.tsx:11-19`、`MeSettings.tsx:159-163`、`Friends.tsx:849-939`：整段 `<style>` 用 `!important` 把页面钉成米白/白底）。“组件自带整页覆盖”是 D-UI-06 的同源问题：换主题先改 3 个地方。 | `grep -rn 'style={{' src --include='*.tsx' | wc -l` = 1875；`grep -rn '!important' src --include='*.tsx'` = 39 | P2 | SettingsShell/MeSettings 两处重复的整页 `<style>` 合并为一处（两者内容几乎逐行相同，见 D-L-05）；Friends.tsx 内联覆盖随 Chat.polish.css 拆分一并收敛。 |
| D-UI-11 | 三套“quiet”视觉层 + iOS26 液态玻璃 + dock-rdev + ui-foundation 层层叠加：`main.tsx:21-51` 一次引入 styles.css → editorial → desktop → motion-polish → visual-rules → liquid-backdrop → ios26-tokens → ios26-liquid-glass → form-ux → dock-rdev → light-cleanup → fullheight-dialogs → quiet-premium → quiet-editorial-detail → quiet-community-detail → archive → motion-premium → ui-foundation → toast，共 19 个全局层，注释自相矛盾（“keep last to prevent legacy theme collisions”出现多次，最后加载的有 4 个文件）。 | `src/main.tsx:21-51` | P1 | 画一张“谁覆盖谁”层叠图（本报告 A2 即底稿）；新层禁入 main.tsx 全局引入，改为页面级 import；长期目标把 19 层收成 foundation + tokens + 2 个页面层。 |

### A3. 逐页 UI 问题（抽查，有文件证据；未做浏览器实测，均标待核对）

| # | 页面/位置 | 问题 | 证据 | P |
|---|---|---|---|---|
| D-UI-12 | 首页 Dock（只记录，不改） | Dock 本身 4 栏固定（首页/发现/私聊/我的，`App.tsx:93-104`）；长按液态玻璃交互在 `FloatingDock.tsx`（148 行壳）+ `liquid-glass-dock/LiquidGlassNav.tsx`（768 行）两文件分层；`App.tsx:433-434` 注释称空闲预热其余三栏分块。风险点：① `liquid-glass-react` 与 `simple-liquid-glass` 两个液态玻璃依赖并存（见 D-L-12）；② Dock 区域 `zIndex: 50`（`FloatingDock.tsx:76`），与灵动岛/弹窗层叠关系只在注释里，未见统一 z-index 表。 | `src/App.tsx:93-104,433-434`；`src/components/FloatingDock.tsx:76`；`src/components/liquid-glass-dock/LiquidGlassNav.tsx` 768 行 | P2（记录） |
| D-UI-13 | 发现页 `/explore` | `Explore.tsx` 仅 38 行 import 壳？不——实测 `Explore.tsx` 约 200+ 行卡片配置（`sed 40-120` 可见分组卡片），但 `Explore.css` 含 9px 字号两处；“下拉刷新”`handleRefresh` 是空等 500ms 的假刷新（`Explore.tsx:78-80`：`await new Promise(resolve => setTimeout(resolve, 500))`），拉了不刷新数据。另 `/music` 卡片指向站内 `/music` 空锚点路由（见 D-L-02），点后无音乐站内容。 | `src/pages/Explore.tsx:53,78-80`；`src/pages/Explore.css:80,230` | P1（假刷新 + /music 空锚点） |
| D-UI-14 | 动态页 `/feed`（Discover） | `Discover.tsx` 38 行壳，内含注释“PostList 内部没有共享的（刷新）……用 key 换掉当前子页强制重挂载重拉”（`Discover.tsx:15-16`）：下拉刷新靠整页重挂载实现，重挂载会丢滚动位置与输入态。`Feed.tsx` 仅 6 行 shim（见 D-L-03）。 | `src/pages/Discover.tsx:15-16,38 行`；`src/components/PostList.tsx` 878 行 | P2 |
| D-UI-15 | 私聊 `/friends`、`/chat/:cid` | ① Chat.polish.css 4,360 行/1,009 个 `!important` 单文件承载全部聊天视觉（见 D-UI-06）；② `Friends.tsx:849-939` 内联 `<style>` 用 `!important` 把收件箱钉白底，与 Chat.polish.css 各管一段，同一页面两套覆盖源；③ 固定高度散落（`Chat.polish.css:45,56,174,222,251,279,447,463,590,601,630`：44/46/43/52/82px 等），窄屏/字号放大时易裁切。 | 同左 | P1 |
| D-UI-16 | 我的 `/me`（MeHub） | 9px 字号 5 处（`MeHub.css:237,288,326,346,400`，含 8px 一处 `:326`）；`MeHub.css` 17,288 字节 + `MeHub.polish.css` 15,377 字节双层覆盖（后者 160 个 `!important`）。快捷入口分散在 `MeHub` 与 `lib/meQuickEntries.ts` 两处，需核对是否重复。 | `src/pages/MeHub.css`；`src/pages/MeHub.polish.css`；`src/lib/meQuickEntries.ts` | P2 |
| D-UI-17 | 个人主页 `/members/:id` | `Member.polish.css`（7,776 字节）覆盖层 + 徽章裁切刚在 PR #1153/#1155 修过（根因为 GlassBadge 引擎滚动，非 CSS）；成员页搜索框深色底已由 light-cleanup 盖掉（见 D-UI-01）。遗留：徽章修复只改了 Member.tsx（`speed={0}` 冻结），演示页同款 Badge 仍坏（见记忆：演示页复查 2/6），同一组件两处表现不一致。 | `src/pages/Member.polish.css`；记忆 PR #1153/#1155 | P2 |
| D-UI-18 | 登录页 | `Login.polish.css`（7,253 字节，35 个 `!important`）+ `styles-form-ux.css`（`.login-card.float-field input` 曾把 GlassInput 改成 52px 白盒，PR #1152 已修）；登录按钮下方灰色描边偏移未修（记忆：与原生 input 无关，真机待查）。另 `Login.tsx:583` 与 `Home.tsx:269`、`GuestBrowse.tsx:216` 三处挂 `VisitCounter`，同一计数器三处渲染。 | `src/pages/Login.polish.css`；记忆 PR #1152 | P3 |
| D-UI-19 | 弹窗/抽屉/菜单 | 至少三套并存：① `lib/dialog.tsx` DialogHost（`confirmDialog/slideConfirmDialog/alertDialog/promptDialog`，254 行）；② 10 个 bespoke `*Dialog/*Modal` 组件（`AppAnnouncementDialog`、`AppUpdateDialog`、`BroadcastPopup`、`DisappearingCustomDialog`、`FeedbackModal`、`GuestNicknameDialog`、`KaiboxDialog`、`LinkDialog`、`SponsorModal`、`AdminMemberModal`）；③ `OptionSheet`（站内选择器，替代原生 select）。样式上 `AppUpdateDialog.css` 有 `max-height: 38vh`（`:66`），小屏内容易裁；`OptionSheet.css:18` `overflow:hidden`。另主站弹窗主按钮暖橙渐变已统一，但后台弹窗主按钮走马卡龙粉紫、两个后台发送按钮走青绿渐变（D-UI-02），三处口径不一。 | `src/lib/dialog.tsx:56-160`；`ls src/components/*Dialog* *Modal* *Sheet* *Popup*` | P2 |
| D-UI-20 | 空状态缺失（页面级） | 对 `暂无|还没有|空空` 的页面级 grep：`Discover/Explore/Daily/Member/MeAccount/MeContent/MeDevices/MeGeneral/MeNotifications/MePasskey/MePrivacy/MeSettings` 等 20+ 个页面文件 0 命中。注意：空态可能由共用组件（PostList、fx/Skeleton）集中提供，故此处定为“页面级无自有空态、依赖共用组件”，需逐页登录态核对，不能直接判“无空态”。反例：`GuestPosts.css:45` 有 `.guest-post-empty` 专属空态设计，是好的。 | 页面级 grep 统计（本报告 A3 方法说明）；`src/pages/GuestPosts.css:45` | P2（待核对） |
| D-UI-21 | 加载态 | `fx/Skeleton.tsx` 被引用 78 处，是集中式骨架屏（好）；但 `main.tsx` 的 `DelayedPageSkeleton/RouteLoading` 与各页自有 loading 混用，`Home` 等页另有自写加载文案。未发现统一的加载失败/重试空态规范。 | `grep Skeleton` 78 处；`src/main.tsx:2` | P3 |
| D-UI-22 | 旧后台（Admin.tsx，37→28 页签） | 18 个 admin CSS 层层覆盖（D-UI-06）；页签导航三处事实源：`TABS_ALL`（28 项，`Admin.tsx:62-90`）、`NAV_GROUPS`（`AdminWorkspace.tsx:20-29`）、`descriptionFor/ICON_PATHS`，已出现过多次“注册了、导航里没有”的翻车（PR #712、AUDIT_PHASE_4 A3/B9-1/C63）。本次复核：`notifications` 已补（`TABS_ALL` 有、渲染分支 `Admin.tsx:299` 有），但 `broadcast` 仍只存在于 `NAV_GROUPS` 与 `ICON_PATHS`，`TABS_ALL` 与渲染分支均无（见 D-L-01）。另普通管理员点超管药丸空白问题（AUDIT_PHASE_4 A21）是否已修未在本次只读范围内核对。 | `src/pages/Admin.tsx:62-90,284-312`；`src/components/AdminWorkspace.tsx:20-47` | P1（死入口，见 D-L-01） |
| D-UI-23 | 新后台（qznb-admin） | Art Design Pro 模板底：211 个 Vue 文件含大量模板演示（views/examples、views/template、views/widgets、src/mock，见 D-L-09）；顶栏头像菜单点的 `/system/user-center` 曾 404，`router/modules/index.ts` 注释称已单注册一条（需登录态核对）；深色菜单样式配置仍在（`src/config/index.ts:23,98,110` darkMenuStyles、themeStyles.dark），与“浅色纸面”方向冲突，默认是否浅色未核对。 | `qznb-admin/src/router/modules/index.ts`；`src/config/index.ts:23,98,110`；`src/store/modules/setting.ts:127` | P2 |
| D-UI-24 | 音乐站（music.qianzhi.pw，Folia） | 暗色沉浸式是 DESIGN.md §4.5 允许的专属视觉，不判违规。但：① 主站 `/music` 只是空锚点（D-L-02），站内“音乐”卡片点后无内容，与音乐站是两套入口；② `MusicIsland`（22,809 字节 CSS）+ `MusicFullscreenPlayer`（12,131 字节 CSS）+ Folia 内置播放器三套播放 UI，状态同步靠 `lib/musicResumeSession.ts` 与跨站 postMessage，需核对断点续播一致性；③ Folia 为 AGPL-3.0 子模块，overlay 改动走构建期脚本（`scripts/apply-folia-*.mjs`），升级即漂移。 | `src/components/MusicIsland.css`；`music/README.md`；`src/App.tsx:1499` | P2 |
| D-UI-25 | 电台站（radio.qianzhi.pw）与 Wave（wave.qianzhi.pw） | 两站同源 Mineradio v2.2.0（GPL-3.0），`radio/public/js` 与 `wave/public/js` 107 vs 108 个文件，diff 前 5 个文件均不同（已漂移）；Wave 新增 Lattice 封面墙/黑洞预设/3D 歌单架未同步回 radio。视觉上两站各有暗色舞台，是专属视觉不判违规；问题在**一式两份的维护体**。另 `radio/public/download.html` 是无入口隐藏下载页（noindex，记忆称有校验），与 Wave 的 `download.html` 是否同款未比对。 | `diff -rq radio/public/js wave/public/js`；`wave/README.md`；`radio/public/download.html` | P2 |
| D-UI-26 | 游客态 | `GuestBrowse.tsx` 有专属空态（`GuestPosts.css:45`）与 9px 角标字（D-UI-08）；`GuestBrowse.css` 11,460 字节 + `Guest.cruip.css` 8,711 字节（Cruip 模板残留样式）+ `GuestPosts.css` 三层。游客无 Dock（既定），顶栏 9 个导航项手机挤一行问题（记忆：批 1 补核发现）未在本线复核代码——`GuestBrowse.tsx:122-125` 底栏链接为 feed/daily/board 三项，顶栏需真机核对。 | `src/pages/GuestBrowse.tsx:122-125`；`src/pages/Guest.cruip.css` | P2（待真机） |

---

## B. 旧功能与旧代码清单

> 处置口径：保留（仍在用/有意兼容）· 整合（两套并一处）· 修复（在用但坏）· 删除（确认死 + 无数据依赖）。**删除前必须逐项核对调用链与数据依赖；本表“删除”仅为建议，未执行。**

### B1. 死路由 / 死导航入口

| # | 项 | 现状 | 证据 | 建议 | 删除风险 |
|---|---|---|---|---|---|
| D-L-01 | 旧后台 `broadcast` 页签 | **死入口**：`NAV_GROUPS`（消息与反馈组）与 `ICON_PATHS` 均有 `broadcast`，但 `TABS_ALL` 无此项、`Admin.tsx:284-312` 渲染分支无此项；`switchTab` 不校验 id，点后内容区空白。另 `AdminBroadcast.tsx` 组件本身存在且被 import 吗？——本线查到 `AdminBroadcast.tsx` 存在于 components，但 `Admin.tsx` 渲染区无引用，需核对是“组件已写好未接线”还是“旧实现”。与 AUDIT_PHASE_4 的 A3/C63（`notifications` 死链，已修复）同款。 | `src/components/AdminWorkspace.tsx:24,47`；`src/pages/Admin.tsx:62-90,284-312` | 修复：二选一——① 接入 TABS_ALL + 渲染分支（若 AdminBroadcast 可用）；② 从 NAV_GROUPS/ICON_PATHS 删除。若旧后台即将下线，选②并记入下线清单。 | 低。先确认 `AdminBroadcast.tsx` 是否被他处引用（本线未见 Admin.tsx 引用）；删导航项不碰数据。 |
| D-L-02 | 主站 `/music` 路由 | **空锚点路由**：`<Route path="/music" element={<div className="qz-music-route-anchor" aria-hidden="true" />} />`（`App.tsx:1499`），渲染空 div；真音乐在外站 `music.qianzhi.pw`（`MusicIsland.tsx:24-25`）。但 `Explore.tsx` “音乐”卡片与 `MusicIsland` 的 `navigate('/music')` 都指向它，站内点按无内容。另 `App.tsx:505`、`MusicIsland.tsx:210` 有 `isMusicPage` 判断依赖此路径。 | `src/App.tsx:1499,505`；`src/pages/Explore.tsx:78`；`src/components/MusicIsland.tsx:210,745` | 修复：`/music` 改为外跳 `music.qianzhi.pw`（或站内音乐页占位说明），不要留空 div。 | 低。改路由不碰数据；注意 `isMusicPage` 判断与岛状态联动。 |
| D-L-03 | `/messages`、`/albums` | **有意重定向**，保留：`/messages → /friends`（`App.tsx:1517`）、`/albums → /feed`（`:1514`，带 `openTab:"albums"`）。属兼容旧链接，不是死路由。 | `src/App.tsx:1514,1517` | 保留。 | — |
| D-L-04 | `/admin` 站内路由 | `App.tsx:1544` 有 `/admin` 路由（AdminRoute），但 `main.tsx` 注释称“独立 admin 子域名不会加载主站 App……后台只在 admin.qianzhi.pw 上打开”（用户 2026-11-07 定）。站内 `/admin` 是否仍可达需登录态核对；若不可达，路由与 `AdminLogin.tsx` 的站内分支即为残留。 | `src/App.tsx:1544`；`src/main.tsx` 注释（isAdminHost） | 核对后决定：保留（作回退）或删除。 | 中。删前确认 admin.qianzhi.pw 切流已完成且无外链指向 `qianzhi.pw/#/admin`。 |
| D-L-05 | 新后台 `/system/user-center` | 曾 404（用户 2026-12-19 录屏），`router/modules/index.ts` 注释称已单注册 `userCenterRoute`，其余 `system.ts`（用户/角色/菜单/嵌套页）“是 Art 演示页，不进新后台”且 `system.ts` 从未被 import。现状：路由已注册一条，演示页未进。 | `qznb-admin/src/router/modules/index.ts` 注释原文 | 保留已注册的一条；`system.ts` 演示路由确认不启用。 | 低。 |

### B2. 死组件 / 死文件（零引用，已核对）

| # | 项 | 现状 | 证据 | 建议 | 删除风险 |
|---|---|---|---|---|---|
| D-L-06 | `src/pages/Feed.tsx` | **不是死文件**：仅 6 行 shim，`Discover.tsx:3` import 它（`/feed` 实际渲染 `Discover`，内含 `Feed`）。保留，但应注明“动态页实现在 PostList，不在 Feed”。 | `src/pages/Feed.tsx` 全文 6 行；`src/pages/Discover.tsx:3` | 保留（可加注释，勿删）。 | 删了会断 Discover。 |
| D-L-07 | `src/components/QianzhiIslandNavigationActivity.tsx` | **确认死**：全仓无任何文件提及该组件名（import/路由/测试均无）。同为岛活动组件的 Call/Download/Upload/VoiceRecording/TaskDrawer/Alert 均有引用，唯独 Navigation 无。 | 零引用脚本扫描（components 全量） | 删除（先移 trash/备份分支）。 | 低。删前 `git grep` 复核一次；无数据依赖。 |
| D-L-08 | `src/components/fx/TiltCard.tsx`（+ `TiltCard.css`） | **确认死**：`fx/` 内其余 11 个组件均有引用（BlurImg 12、NumberTicker 14、Skeleton 78、VoiceGlow 9、SmoothProgress 6、ShimmerButton 3、Marquee 2、ThinkingOrb 2、BlurText/ShinyText/BorderBeam 各 1），唯独 TiltCard 0 处。`TiltCard.css` 仅被自身 import。 | 同上扫描 | 删除。 | 低。纯展示组件，无数据。 |

### B3. 重复实现（两套同功能）

| # | 项 | 现状 | 证据 | 建议 |
|---|---|---|---|---|
| D-L-09 | 两套后台 | 旧后台 `qznb/src/pages/Admin.tsx`（28 页签）+ 新后台 `qznb-admin`（Vue 3 + Art Design Pro，`src/views/admin/` 36 个目录，`router/modules/admin.ts` 43 个 component 路由）。admin.qianzhi.pw 已切向新后台（记忆 2026-12-19 20:25）。旧后台 18 个 CSS + 28 个 Admin* 组件 + 13 个 `pages/admin/*` 文件仍在主站 bundle 里。 | `qznb-admin/src/views/admin/` 36 目录；`src/pages/Admin.tsx`；`src/components/Admin*.tsx` 约 28 个 | 整合：确认新后台 36 页签覆盖旧后台 28 页签的功能映射表后，旧后台整包下线（不是逐文件删）。下线前核对：旧后台独有的 `TestTab`、维护码、测试账号切换是否已搬。 |
| D-L-10 | 新后台模板演示代码 | `qznb-admin` 含 Art 模板全套演示：`src/views/examples/`（forms/permission/socket-chat/tables/tabs）、`src/views/template/`（banners/calendar/cards/charts/chat/map/pricing）、`src/views/widgets/`（11 类）、`src/mock/`（json/temp/upgrade）。`routeModules` 未引入 examples/template/widgets（`asyncRoutes.ts:3,9` 只引 routeModules），故**路由不可达、但文件在仓内**；`src/mock/temp/*` 却被生产组件 import（`comment-widget/index.vue:46`、`article/comment/index.vue:76`、`article/list/index.vue:96` 用 mock 假数据；`utils/sys/upgrade.ts:37` 引 mock changeLog）。 | `qznb-admin/src/router/routes/asyncRoutes.ts:3,9`；`src/router/modules/index.ts`；mock import 4 处 | 删除：examples/template/widgets 整包 + 未被引用的 mock；**先修**被引用的 4 处 mock（换真数据或明确标演示），再删 mock。 |
| D-L-11 | 电台 radio 与 Wave 两站 | Mineradio v2.2.0 同源两份：`radio/` 7.5 MB（107 JS）与 `wave/` 8.1 MB（108 JS），`diff -rq` 前 5 文件均不同（已漂移）；Wave 的 Lattice/黑洞/3D 歌单架未回 radio。两站 `download.html` 各一份。 | `diff -rq radio/public/js wave/public/js`；`wave/README.md` | 整合：抽公共 `mineradio-core` 一份，两站只留差异 overlay；或明确一站为主、另一站冻结。GPL-3.0 署名（NOTICE.md）两边都要保留。 |
| D-L-12 | 液态玻璃两依赖 + 两实现 | `liquid-glass-react`（仅 `FloatingDock.tsx` 用）与 `simple-liquid-glass`（仅 `App.tsx` 用）并存；另 `src/components/liquid-glass/`（上游 bilalgursen 40 文件原样抄）与 `liquid-glass-dock/LiquidGlassNav.tsx`（768 行）各一套。 | package.json；`grep -l` 统计 | 整合：Dock 只留一套实现；`liquid-glass/` 演示组件与 Dock 实现的归属写清（演示页用上游抄件、Dock 用 liquid-glass-react，不要混用）。 |
| D-L-13 | 三套弹窗/确认 | `lib/dialog.tsx` DialogHost（confirm/slide/alert/prompt）+ 10 个 bespoke Dialog/Modal + `OptionSheet`。`AdminAccountManagement.tsx:215-219` 的删号流程同时用 `confirmDialog` + `promptDialog`，链路是对的，但样式与按钮口径各组件自带。 | `src/lib/dialog.tsx:56-160`；组件列表见 D-UI-19 | 整合：新弹窗一律走 DialogHost；bespoke 弹窗逐个迁移（先迁 SponsorModal/KaiboxDialog 这类简单弹窗）。 |
| D-L-14 | 两套 Toast | Sonner `Toaster`（`main.tsx` PaperToaster，纸面冷白）+ 旧后台 `Admin.tsx` 自写 `setMsg` toast（`toastTimer/toastSequence`，`Admin.tsx:~150-170`）。后台提示与主站提示样式、停留时长（错误 9s/信息 12s/成功 5.2s）各一套。 | `src/main.tsx` PaperToaster；`src/pages/Admin.tsx` setMsg | 整合：旧后台随下线统一走 Sonner；下线前不动。 |
| D-L-15 | 两套整页 `<style>` 覆盖 | `SettingsShell.tsx:11-19` 与 `MeSettings.tsx:159-163` 的整页 `<style>` 内容几乎逐行相同（米白底 `#f5f1e9`、顶栏改色、`.wrap` padding 150px），两处各管一摊。 | 行号同左 | 整合为一处（留 SettingsShell，MeSettings 改引它）。 |
| D-L-16 | 搜索两处 | `GlobalSearch.tsx`（全站搜索，`App.tsx` 引用）+ 各页自有搜索（Friends、私信、后台各中心）。未发现重复 bug，但样式与空态各写各的。 | `grep -l GlobalSearch` | 保留现状，记入统一样式待办（P3）。 |

### B4. 旧 CSS 覆盖新 CSS（层叠债务，见 A2，此处只列清单）

| # | 项 | 证据 | 建议 |
|---|---|---|---|
| D-L-17 | 全局 19 层引入链 | `main.tsx:21-51`（styles.css → … → toast.css），4 处自称“最后加载” | 画层叠图；禁新增全局层（D-UI-11） |
| D-L-18 | 旧后台 18 层引入链 | `Admin.tsx:10-27`，6 处“最后/最最后引入” | 随旧后台下线删除（D-UI-06） |
| D-L-19 | 页面级 `.polish.css` 双层 | `Board.polish.css` + `Board.starterblog.css`；`Chat.polish.css`；`MeHub.css` + `MeHub.polish.css`；`Home.vibe.css`；`Login.polish.css`；`Member.polish.css`；`Timeline.starterblog.css`；`Friends.chatcn.css`；`Album.afilmory.css`；`Guest.cruip.css` + `GuestBrowse.css` + `GuestPosts.css`——每页 2–3 层，后缀即来源（starterblog/cruip/afilmory/chatcn 均为外部模板/参考名） | 逐页合并为一层，删模板后缀名；先做 Chat/MeHub 两处最大的 |
| D-L-20 | `styles-admin-reference-*.css` 6 个文件 | `reference-glass/match/mobile/motion/polish/second`（`Admin.tsx:21-27`），“按参考图重做”的过程层全部留在线上 | 随旧后台下线删除；新后台不要再建 reference-* 层 |

### B5. 废弃依赖

| # | 依赖 | 现状 | 证据 | 建议 |
|---|---|---|---|---|
| D-L-21 | `@electric-sql/pglite` 0.5.16（主站） | **确认未引用**：全仓 src 0 处。 | `grep -l pglite src` = 0 | 删除（`npm uninstall` + 锁文件更新）。无数据依赖。 |
| D-L-22 | `tempus` ^1.0.0（主站） | 仅 `src/lib/island/dev-frame-profiler.ts:1-2` import，`QianzhiIslandProvider.tsx:25` 用 `void import(...)` 动态引入——疑似开发期帧率分析器随生产包走。需核对是否只在开发环境启用。 | 同左 | 核对后决定：开发专用则移 devDependencies 或加环境门；生产在用则保留并注明。 |
| D-L-23 | `liquid-glass-react` + `simple-liquid-glass` | 各 1 处引用（见 D-L-12），功能重叠 | package.json；grep 统计 | 二选一（随 D-L-12） |
| D-L-24 | 新后台依赖 | `xgplayer/vue-draggable-plus/qrcode.vue/file-saver/crypto-js/highlight.js/mitt/nprogress/ohash/vue-i18n/echarts/axios` 在新后台均有 ≥1 处引用（xgplayer 2、qrcode 2、file-saver 2、crypto-js 2、highlight 1、ohash 1……），**无零引用依赖**。但 `highlight.js`、`ohash` 各仅 1 处，需核对是否模板演示专用。 | `grep -l` 统计（qznb-admin/src） | 保留；highlight/ohash 随模板清理复核。 |

### B6. 旧 RPC / 旧表 / 兼容逻辑

> 方法：迁移定义函数 169 个；前端 `.rpc('name', …)` 119 个 distinct；Edge Functions 另调 15 个。41 个无前端/Edge 直接调用——**其中多数是 SQL 内部函数、触发器函数或 schema（`*_private` 是 schema 名而非函数），不可直接判死**。下表只列需人工核对的候选，结论均为“待核对”而非“已确认死”。

| # | 项 | 现状 | 建议 |
|---|---|---|---|
| D-L-25 | `admin_delete_member_account` | 迁移有定义；前端删号走 `admin_execute_sensitive_action`（`AdminAccountManagement.tsx:226-228`，`p_action_type:'delete_member_account'`）。需核对执行函数内部是否转调它。 | 核对 `admin_execute_sensitive_action` 定义；若无人调，标记删除候选（删前确认无其他函数转调）。 |
| D-L-26 | `join_class` / `join_with_code` / `username_available` / `set_role` / `set_invite_code` / `set_invite_settings` | 迁移有定义，前端无 `.rpc()` 调用。`set_role` 在迁移内有 22 处文本出现（含 GRANT/注释），`join_with_code` 5 处。可能已被新注册/邀请流程替代，或仅供 SQL 内部调用。 | 逐个 `pg_get_functiondef` + 全仓文本核对；确认替代流程后再标删除。 |
| D-L-27 | `public_app_update` vs `public_admin_app_update` | 前者迁移有定义、前端 0 调；后者前端有调但迁移无定义（“called, no migration def” 5 个之一，另 4 个：`bump_page_view`、`get_page_views`、`clear_game_profile`、`withdraw_friend_request`）。**迁移与代码双向漂移**：5 个函数代码在调、仓内无 CREATE；`public_app_update` 反向有定义无人调。 | 补齐 5 个函数的迁移留档（或确认已在生产执行未留档）；`public_app_update` 确认被 `public_admin_app_update` 替代后标删除候选。 |
| D-L-28 | `bootstrap_super_admin` | 迁移有定义，前端 0 调。记忆：bootstrap 已失效（安全加固 2026-10-24）。 | 保留定义但确认执行权限已收回（记忆称已收回）；不要删除定义（删了无法追溯），改标“已失效、禁调”。 |
| D-L-29 | `migrate_legacy_love_wall_media_path`、`consume_song_audio_upload_token`、`log_music_download`、`snapshot_admin_broadcast_recipients`、`messages_disappearing_insert`、`unhide_conversation(_on_message)`、`member_moderation_allows`、`song_wall_audio_readable`、`love_wall_media_object_readable`、`site_feature_enabled`、`is_member`、`submit/report/answer_anonymous_question`、`my_sent_anonymous_questions`、`public_anonymous_question_answers`、`anonymous_question_profile`、`notify_*_recipient`、`delete_anonymous_question`、`delete_member`、`chat_private/love_private/song_private/guest_api_private/login_private/maintenance_private/admin_private`、`handle_new_user`、`touch_*` | 迁移有定义，前端/Edge 无直接 `.rpc()` 调用。多数名字表明是内部/触发器/RLS 辅助（如 `handle_new_user` 为 auth 触发器，`touch_*` 为 updated_at 触发器，`*_private` 多为 schema）。本线未逐个读函数体，**不判死**。 | 由数据库线逐个 `pg_get_functiondef` + 查触发器/策略引用后分类：内部调用（保留）、触发器（保留）、真死（删除候选）。 |
| D-L-30 | 兼容逻辑（代码层，有意保留） | ① `src/lib/brand.ts` 退役品牌回退（D-UI-04）；② `src/App.tsx:974`「兼容旧版 seen 数组」；③ `AdminGuestAccess.tsx:29,130` 仍写 `guest_browse_enabled`（记忆：实际字段是 `guest_browse_available`，代码里不存在 `guest_browse_enabled`——此处前端写该 key，需核对是写错 key 还是另有映射）；④ `Chat.tsx:861` `legacy-group-member`；⑤ `MePasskey/MyProfile` 旧客户端不支持时静默跳过。 | ③ 单独核对（可能是真 bug：写库 key 与实际字段不一致）；其余保留。 |
| D-L-31 | 迁移文件问题 | 128 个迁移；编号混乱：`010` 有两个文件（`010_admin_role_null_guard.sql` 与 `010_song_wall.sql`）、`007/009/010` 文件头写“未执行”但生产定义与之一致（AUDIT_PHASE_4 B 线漂移已报）；`site_settings` 与 `backup_logs` 在仓内无 CREATE TABLE（AUDIT_PHASE_4 A 线漂移，FIX-4-7 称已收敛，需复核）。 | 由数据库线复核 FIX-4-7 收敛结果；迁移编号不重排历史文件（只补说明）。 |

### B7. 历史页面残留导航入口

| # | 项 | 现状 | 建议 |
|---|---|---|---|
| D-L-32 | 发现页分组卡片 | `Explore.tsx` 分组：创作工具（ParticleFlower/AirInk）、热门特效（/hot）、创作空间（签名外链、/music）。`/music` 空锚点见 D-L-02；签名是外链 `https://qianzhi.pw/signature/`（public/signature 静态站），与主站 SPA 各一套。 | `/music` 修掉后复核；签名站保留外链（独立部署）。 |
| D-L-33 | `public/` 静态残留 | `public/404.html` 全仓 0 引用；`public/x-avatar.png` 0 引用（且为未提交新文件）；`public/mobile-polish.css` 仅 1 处引用；`public/app/`、`public/realworld/`、`public/signature/`、`public/x-videos/`、`public/licenses/` 目录未逐个核对引用。 | 404.html/x-avatar.png 核对后删除或接线；其余目录由资源线核对（不要凭名字删——signature/app 是在用静态站）。 |
| D-L-34 | `wave/` 目录位置 | `wave/` 在 qznb 仓根（与 radio 平级），README 称独立站点 `wave.qianzhi.pw`。任务书范围未列 wave，本线顺带发现与 radio 重复（D-L-11）。 | 纳入后续范围确认：wave 是否在运营；若在运营，按 D-L-11 整合。 |
| D-L-35 | `audit-phase*-work/`、`dist/` | 仓内有 `audit-phase1~5-work/` 底稿目录与 `dist/` 构建产物（含未提交）。属工作区残留，不进部署（`.gitignore` 待核对）。 | 确认 `.gitignore` 覆盖 dist 与 audit-phase*-work；不删底稿（审计证据）。 |

---

## C. 优先级排序（本线）

| 级 | 项 |
|---|---|
| P1 | D-UI-01（深海块靠 !important 反向覆盖）、D-UI-06（4,547 处 !important）、D-UI-11（19 层全局引入链）、D-UI-13（发现页假刷新 + /music 空锚点）、D-UI-15（聊天单文件 4,360 行/1,009 !important）、D-UI-22/D-L-01（旧后台 broadcast 死入口） |
| P2 | D-UI-02（青绿残留 4 处）、D-UI-03（后台 4 弹窗深色底）、D-UI-07（圆角 20 档）、D-UI-08（7–9px 字号）、D-UI-09（颜色硬编码）、D-UI-10（1,875 内联 style）、D-UI-12（Dock 双实现记录）、D-UI-14（动态页重挂载刷新）、D-UI-16/17/18/19/20/21/23/24/25/26、D-L-02（/music 空路由）、D-L-09/10/11/12（两套后台/模板/电台/液态玻璃）、D-L-30③（guest_browse_enabled key 存疑） |
| P3 | D-UI-04（品牌注释残留）、D-L-21（pglite）、D-L-22（tempus 核对）、D-L-24（新后台低频依赖）、D-L-31（迁移编号）、D-L-33/35（静态残留） |

## D. 后续实施批次建议（本线范围，只列目标与验收，不执行）

| 批 | 目标 | 涉及文件 | 风险/依赖 | 验收 |
|---|---|---|---|---|
| D-1 | 修死入口与空路由 | `AdminWorkspace.tsx`（broadcast 二选一）、`App.tsx:1499`（/music 外跳）、`Explore.tsx:78`（真刷新） | 低；依赖 D-L-01 定夺（接线还是删除） | broadcast 点按有内容或导航消失；/music 点按到达音乐站；发现下拉刷新数据变化 |
| D-2 | 删确认死代码 | `QianzhiIslandNavigationActivity.tsx`、`fx/TiltCard.tsx`、pglite 依赖 | 低；先 `git grep` 复核 + 移 trash | 构建/类型检查通过；无引用残留 |
| D-3 | 样式冻结 + 拆 Chat.polish | `check-style-contracts.mjs` 加 !important 阈值门；`Chat.polish.css` 按布局/气泡/输入/弹窗拆 4 段 | 中；每段上线后真机核对聊天页 | !important 总数停止增长；聊天页视觉逐段比对一致 |
| D-4 | 深海块删除 + 青绿/深色弹窗统一 | `styles.css:386` 段、`styles-light-cleanup.css`、App.tsx 位置弹窗、MeContent/MeGrowth、4 个 Admin 弹窗 | 中；依赖旧后台去留定夺（若下线则后台 4 处不做） | 删 cleanup 后全站逐页截图与删前一致；无青绿主按钮残留 |
| D-5 | 圆角/字号/颜色 token 化 | 五档圆角 token、字号下限 11px、Top 10 色值 token | 中；逐页核对溢出 | token 文件 + 映射表；MeHub/FateNotebook 先行 |
| D-6 | 旧后台下线（大项，需另立任务） | 旧 Admin 整包 + 18 个 admin CSS + `pages/admin/*` | 高；依赖新后台功能映射表与用户点头 | 新后台 36 页签覆盖旧 28 页签逐项打勾；旧域名切流后旧包删除 |
| D-7 | 模板/重复体清理 | qznb-admin examples/template/widgets/mock、radio/wave 合并、液态玻璃二选一 | 中；mock 4 处先换真数据 | 仓内无模板演示路由文件；radio/wave 共用 core；构建通过 |
| D-8 | RPC/迁移收敛（数据库线牵头） | D-L-25~31 清单 | 中；删函数前逐个查触发器/内部调用 | 5 个无定义被调函数补迁移；死函数清单逐项有结论（保留/删除） |

## E. 未验证项（明确记录，未假装通过）

1. 未登录任何账号：所有“点按有内容/空白”结论均来自代码静态分析（路由表、TABS_ALL/NAV_GROUPS/渲染分支三方比对），**未经登录态/真机点按验证**。
2. 未做浏览器实测：无截图、无 Console、无性能数据（性能归其他线）；D-UI-12~26 的“遮挡/溢出/拥挤”描述来自代码（固定高度、小字号、层叠）推断，需真机逐页核对。
3. `public/app|realworld|signature|x-videos|licenses` 目录未逐个核对引用；`dist/` 与 `.gitignore` 未核对。
4. RPC 清单：41 个无前端/Edge 直接调用的函数未逐个读函数体与触发器引用，D-L-29 全部标“待核对”，其中任何一个都可能实际在用。
5. qznb 工作区有未提交改动（`git status` 见基线），本线只读，未动；行号以当前工作区文件为准，合并后可能漂移。
