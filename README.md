# qianzhi.pw 全站深度审计

对 Class Memory（qianzhi.pw）网站生态的全面审计记录：主站、管理后台、音乐站、电台站，覆盖功能、性能、UI、旧代码遗留、前后端架构与安全性。

审计时间：2026-12-20。审计与修复由 Muse（栀）执行，用户逐批点头后推进。

## 里面有什么

- `qianzhi-pw-全站深度审计报告-2026-12-20.md` —— 完整汇总报告：架构地图、功能检查表、性能报告、UI 与旧界面清单、安全风险、技术债务、P0–P3 分级与第 0–10 批修复计划。先读这一份。
- `drafts/` —— 五条分线的原始底稿：A 架构与功能、 B 性能（重点）、 C 安全与数据完整性、 D UI 与旧代码、 E 代码质量与构建验证；以及各批执行与复核记录（第 0 批基线复核、第 2–8 批记录、P0 与第 2/3 批独立复核记录）。
- `fixes/20261220_profiles_self_promotion_fix.sql` —— 已执行的 P0 修复（任意成员自升超管）的迁移记录。
- `formal51/` —— 正式版 51（2.0-batch35 / code 51）的发布审计记录：变更记录、测试报告、现状记录与正式 APK。服务端已发布（2026-12-26 08:53，数据库验证通过），手机真机验收尚未完成。

## 当前状态（2026-12-20 10:00 更新）

- P0（C-01：任意注册成员可把自己改成 super_admin）**已修复并回读验证**：生产库 `profiles` 对 `authenticated` 的 UPDATE 授权已从 18 列收回为 9 列自助列，并加了触发器 `guard_profile_role_change` 做纵深防御；超管仍为已知两人，角色数 8 member / 2 super_admin。生产迁移记录 version `20261219180741`。
- 修复按报告顺序一批一批来：第 0 批基线复核、第 2 批、第 3 批、第 4 批、第 5 批、第 6 批、第 7 批、第 8 批已完成，第 9 批起待做。
- **第 7 批已完成并上线（2026-12-20 09:35，PR #1172，合并提交 181747f7，Pages 部署 run 50564992168 success）**：胶囊 RLS 开启门控、定向通知仅超管、全站通知聚合 RPC、彻底删除带服务端审计；迁移 `20261220_audit_batch7_security_data` 已执行生产库并回读验证。C-12 经核实为假阳性，未改。记录见 `drafts/audit-batch7-record.md`。
- **第 8 批已完成并上线（2026-12-20 10:00，PR #1173，合并提交 17e27bd9，Pages 部署 run 50567324560 success）**：样式收敛——深海块与 cleanup 覆盖层删除、Chat.polish 7529 行单文件拆成 8 个分块（构建产物逐字节一致）、位置分享弹窗与我的页青绿统一、`!important` 冻结在 6982 处。探针核对：除年份标签有意改可读外其余计算样式一致。记录见 `drafts/audit-batch8-record.md`。
- **第 4 批已完成并上线（2026-12-20 08:55，PR #1167，合并提交 925e1dc9，Pages 部署 run 50561149934 success）**：首屏拆包 + 顶栏玻璃撤挂 + 弹窗懒加载 + 音乐握手节流，改 3 个文件（App.tsx、dialog.tsx、MusicIsland.tsx，+28/-56），无数据库迁移；首屏 preload gzip 从 362,068 B 降至 194,388 B（-46%，目标 <250 KB 达成）。真机交互与弱网首屏测试仍待做。记录见 `drafts/audit-batch4-record.md`。
- **第 5 批已完成并上线（2026-12-20 09:00，PR #1168，合并提交 5d3848f3，Pages 部署 run 50562082107 success）**：发现页补话题广场与命运笔记本两个入口（改 `Explore.tsx` 1 个文件，+16 行），无数据库迁移；未改 Dock。核实后未改：`/music` 空 div 是假阳性（灵动岛在该路由挂全屏 music.qianzhi.pw 嵌入帧，外跳会断站内播放器入口）、发现页假刷新已由 A4 去掉、`/capsule` 与 `/wishes` 早已有入口、`/admin` 是用户定的有意重定向、旧后台 broadcast 已修、新后台 broadcast 路由与实页俱全。线上点按核对仍待云浏览器/真机做。记录见 `drafts/audit-batch5-record.md`。
- **第 6 批已完成并上线（2026-12-20，PR #1169 + 修正 PR #1170，合并提交 2599438b）**：D-04 关键业务链路空 catch 补日志，改 `App.tsx` 与 `auth.tsx`（3 处 console.warn + 1 处注释），`Login.tsx` 与 `Chat.tsx` 零改动，无数据库迁移。执行中出过一处范围差异：`refreshSiteConfig` 的 catch 被多加了一句站点配置日志，与记录不一致，已撤回；另 PR #1169 在撤回前按旧头合并了一次，修正由后续 PR #1170 带进 main。Pages 部署 run 50564201079 合并时仍在跑，待 success 后本批完全上线。记录见 `drafts/audit-batch6-record.md`。
- **独立复核（GPT 第一轮 + 栀只读再核，2026-12-20 08:37–09:05）**：① P0 只读复核通过，② 第 2 批静态复核通过（线上交互未验），③ 第 3 批生产回读通过。复核发现两处更正，已同步进 `drafts/audit-batch3-record.md`：C-05 原“自选 token 直插”攻击路径未证实、撤销（列授权不支持），收紧仍是纵深防御；C-08 只保证已完成不可覆盖，不等于防篡改（无归属检查）。另有待核查：maintenance-subscribe 是否转发访客 IP 做限速、其源码不在 qznb/main。记录见 `drafts/audit-p0-rereview-20261220.md` 与 `drafts/audit-batch2-3-rereview-20261220.md`。
- 其余修复（第 9–10 批）按顺序一批一批来，每批记录都会同步到本仓库 `drafts/`。
- 规矩（用户 2026-12-20 定）：以后审计及相关文件都放进本仓库，不只放本地。
- **正式版 51 已发布（2026-12-26 08:53）**：第二阶段正式版 2.0-batch35 / code 51，Release 构建 success，正式 APK 已托管到 qznb `/releases/51/`，管理后台发布成功；数据库直读验证通过（`public_native_app_update()` 返回 code 51，`native_app_releases` 新增 id=8）。手机真机验收尚未完成（用户录屏中「个人中心」一直转圈，设置页版本号待确认）。记录见 `formal51/`。

## 重要前提：基线说明

本次审计审的是本地分叉工作树（主站分支 `feat/feed-video-gif-support`，HEAD `ae3b0af`，当时落后 `origin/main` 约 133 提交），不是线上 live main。报告中凡标“本树无 / 待以 live main 复核”的项，不得直接套到线上；第 0 批已在干净 main 工作树上逐项复核，推翻 8 项假阳性，剩 10 项成立，复核表见 `drafts/audit-batch0-baseline.md`。

## 隐私与安全提醒

本仓库已公开，链接可直接分享给 AI 或他人阅读；待修复项处理完会同步更新记录。
