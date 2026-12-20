# 审计修复第 5 批记录：修死入口与空路由 + 假刷新

- 执行日期：2026-12-20 08:48–09:00 CST
- 状态：**已完成并上线**
- 基底：`f61c228`（本地 origin/main，当时最新；未 fetch）；合并时 live main `925e1dc9`（第 4 批）
- 工作区：`~/workspace/qznb-audit-b5`，分支 `feat/audit-b5-dead-entries`
- PR：qznb #1168，合并提交 `5d3848f3`；CI `build` success；Pages 部署 run 50562082107 completed / success（head 即合并提交）

## 改了什么（1 个文件，+16 / -0）

| 文件 | 改动 |
|---|---|
| `src/pages/Explore.tsx` | `discoverCards` 加 2 张卡：话题广场（`/topics`，社区）与命运笔记本（`/fate-notebook`，日常）。复用已有图片与分类，无新 CSS、无新依赖 |

两页都是功能完好的页面（话题广场统计 #标签、点话题看相关动态；命运笔记本抽幸运签），但全站无任何入口、仅深链可达。入口机制与已有的 `/capsule`、`/wishes` 卡片完全一致；StaggeredMenu 与搜索自动跟随同一份 `discoverCards` 数据。两页也都有回发现页的入口（Topics 用 BackButton fallback `/explore`；FateNotebook 有“返回发现”链接），进出闭环。

## 动手前只读复核的结果（与审计底稿的出入）

| # | 审计项 | 复核结论 | 证据 |
|---|---|---|---|
| 1 | `/music` 是占位空 div，应外跳 music.qianzhi.pw（D-L-02） | **假阳性，未改** | 路由元素确实只是空 div（`App.tsx:1962`），但 `MusicIsland` 在 `App.tsx:1869` 全局挂载，在 `/music` 路由渲染全屏 `music.qianzhi.pw` 嵌入帧（`MusicIsland.tsx:868-871`，`src={MUSIC_URL}`，fixed 全屏、zIndex 1000），带“返回 Class Memory”按钮、连接中状态、连不上时的回退链接（“在新页面打开音乐空间”）。点发现页“音乐空间”卡实际已到达音乐站（站内嵌）。外跳会断掉：灵动岛 `openMusic` 入口（`navigate('/music')`）、全屏播放器 `onOpenMusic`、进 `/music` 置 `openedOnce` 触发 iframe 挂载与续播机制。属改变产品方向，不做；如用户仍坚持外跳，需另行定夺 |
| 2 | 发现页下拉刷新是 500ms 空等 | **已不存在（A4 已修），未改** | `Explore.tsx:415-416` 注释写明：本页是静态卡片、无服务端数据，下拉刷新原来是 450ms 空操作（旧审计 S5），已去掉 PullToRefresh、不做假手势；全仓 `PullToRefresh` 在 Explore.tsx 仅剩该注释，无挂载 |
| 3 | `/capsule`、`/wishes` 无入口 | **已不存在，未改** | 两者都在发现页卡片堆（`Explore.tsx:127-143`）、我的页（`MeContent.tsx:48-51`）与 IconCloud（`fx/IconCloud.tsx:24,32`）有入口；第 0 批“仍成立”是静态漏查 |
| 4 | `/topics`、`/fate-notebook` 无入口 | **仍成立，已修** | 全仓除路由定义与 `App.tsx:188` 顶栏归组外 0 引用；本次补入口（见上表） |
| 5 | `/admin` 死路由 | **有意为之，未改** | `AdminRoute`（`App.tsx:223`）无条件回首页，注释写明“后台只在 admin.qianzhi.pw 上打开；主站的 /admin 直接回首页（用户 2026-11-07 定）”。删路由与保留行为一致（`*` 也回首页），但会抹掉用户定夺的记录，故保留 |
| 6 | 旧后台 `broadcast` 死入口（D-L-01） | **已不存在，未改** | `Admin.tsx:109` TABS_ALL 已有 `['broadcast', '广播', false]`，`:447` 已有渲染分支；`AdminWorkspace.tsx` 另有图标、描述与搜索词 |
| 7 | 新后台 broadcast 入口 | **核实有内容，未改** | 新后台 `qznb-admin`（本地 origin/main `dabdb51`，只读核查未动）：路由已注册（`src/router/modules/admin.ts:187`，path `broadcast`，roles R_SUPER/R_ADMIN），视图 `src/views/admin/broadcast/index.vue` 共 2687 行实页（模板、发布表单俱全），菜单由 `MenuProcessor` 从路由模块生成。静态核查，未做点按实测 |

## 检查结果

- `npm run typecheck` 通过；`npm run build` 通过（仅既有 >500KB 分块警告，12.31s）；`npm run check:styles`、`check:admin-styles` 均通过；`npm run test:unit` 139 文件 / 1662 测试全过（基线 1661，+1 来自第 3 批基底 f61c228，非本批新增）。
- 推送走 Git Data API：live Explore.tsx blob 与 f61c228 基底逐字节一致（`2156b4e`），无重叠，可直接以 live main 树为 base_tree；blob SHA 与本地 `git hash-object` 一致（`9493aad`）；提交 `e0fba285` 父提交即 live main `925e1dc9`。
- 未改生产库，无迁移。未改 Dock。

## 未完成验证

- 线上交互核对（发现页新卡片点按是否到达话题广场/命运笔记本、返回发现是否正常）需云浏览器/真机复核；部署成功的 run 是现有证据。`browser.open` 读 SPA 空壳无可提取文本（第 2 批已试过），未重试。
- 新后台 broadcast 入口只做了静态核查（路由 + 实页 + 菜单生成逻辑），未做登录态点按实测。

## 回滚方案

- 删掉 `Explore.tsx` 新增的 2 张卡片即回滚；或直接 revert 合并提交 `5d3848f3`。
- `/music` 外跳如用户日后仍要做，需另立项评估灵动岛入口与续播影响，不可直接改路由。
