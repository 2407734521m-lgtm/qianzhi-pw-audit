# 正式版 51（2.0-batch35）现状 — 2026-12-26

## 结论
- 服务端：已发布，08:53 数据库直读验证通过（RPC 返回 51）。
- 手机：未完全还原。用户 09:00 录屏：首页、通知中心能打开，「个人中心」一直转圈未加载；设置里的版本号尚未确认（41 还是 51 未回）。

## 构建与托管（已完成）
- 升版提交 5813d51d（50→51、2.0-batch34→2.0-batch35，只改 2 文件）；Debug 构建 run 51866990277 success，测试 848/848。
- Release 首试 run 51866995794 失败，卡在 lintVitalRelease：批 4 的 DownloadWorker 用 FOREGROUND_SERVICE_TYPE_DATA_SYNC，Manifest 缺 dataSync 声明。修复提交 692e9c7d：AndroidManifest.xml 加 1 行 SystemForegroundService 声明（dataSync），业务逻辑未动。
- Release 重编 run 51869251673 success；正式 APK 7,796,196 字节，SHA-256 e2d7a6c56597a6a99c52da27270170cb63582c59e8485d126bde16a167be2592；本地解析包名 pw.qianzhi.app.native、code 51、2.0-batch35。
- 托管 qznb main 8bfba6a0，public/app/releases/51/qianzhi-native-2.0-batch35.apk；Pages 部署 run 51871904650 success；线上回下载 SHA 一致。

## 发布（已完成，08:53）
- 云浏览器首试失败：提交被“administrator required（42501）”拦下，页面显示线上最新版本（未设置）、发布历史为空——该会话无管理员权限；云浏览器随后连 admin.qianzhi.pw 都打不开（ERR_SSL_PROTOCOL_ERROR）。
- 换手机浏览器重试：退出旧会话、用超管重新登录，用户本人输 6 位二级 PIN 后，页面显示最新版 2.0-batch25（41）、历史有记录，提交成功。页面提示“已发布原生版 2.0-batch35”。
- 数据库直读验证（08:53）：public_native_app_update() 返回 code 51、2.0-batch35、URL /releases/51/…、SHA e2d7a6c5…2592、大小 7796196、强制关、最低 0；native_app_releases 新增 id=8（code 51，published_at 2026-12-26 00:53:25 UTC），旧行未动。

## 手机侧（待确认）
- 用户 09:00 录屏 + “51 没有完全还原”：首页、通知中心正常；「个人中心」停在加载转圈；设置页版本号未确认。下一步等用户报设置里的版本（41 还是 51），再定是更新没装上还是 51 的页面加载问题。修复方案等 GPT 指示（用户安排）。

## 相关
- GATE 弹窗去掉并上线（qznb PR #1196/#1197，deploy-radio 51868707992 success，radio 测试 93/93；云浏览器点按核对 08:11 三点全过）。
- 批 7（音乐/电台）与批 8（灵动岛）已于 08:53 开工，进行中。
- PR #1 未合并；未生成新签名密钥。
