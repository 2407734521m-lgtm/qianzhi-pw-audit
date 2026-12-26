# 第二阶段正式版变更记录 — 2.0-batch35 / code 51（已发布：2026-12-26 08:53）

- 版本：`2.0-batch35` / code `51`
- 基底：Compose 分支 `feat/batch2-login`，tip `89af6951e5755555cbfa1c2da4c41d60ca1b1d17`（第二阶段最终版，Debug code 50 / 2.0-batch34）
- 本次提交：`5813d51d426ed449f9855ed0c234ca1504fa99b1`（升版提交）+ `692e9c7d8b147bd46209a0b103c74d1ec5dc4df2`（Manifest 修复提交）
- 状态：**已发布**——2026-12-26 08:53 通过管理后台发布成功；数据库直读验证：`public_native_app_update()` 返回 code `51`、版本名 `2.0-batch35`；`native_app_releases` 新增 id=8（code 51，published_at 2026-12-26 00:53:25 UTC），旧行未动。

## 四项验证区分

- **构建验证：已通过。** Release run `51869251673` success（`lintVitalRelease` 通过、badging 校验与签名指纹门控通过）；正式 APK 7,796,196 字节，SHA-256 `e2d7a6c56597a6a99c52da27270170cb63582c59e8485d126bde16a167be2592`；托管 qznb main `8bfba6a0`（`public/app/releases/51/qianzhi-native-2.0-batch35.apk`），Pages 部署 run `51871904650` success，线上回下载 SHA 一致。
- **自动化测试：已通过。** 848/848（同代码基底 Debug run `51866990277`；Release 任务内 8 组单测全部 BUILD SUCCESSFUL）。
- **服务端发布验证：已完成。** 2026-12-26 08:53 发布成功；数据库直读验证通过（`public_native_app_update()` 返回 code 51，`native_app_releases` 新增 id=8）。发布经过见“发布”一节。
- **手机真机验收：未完成。** 用户 09:00 录屏：首页、通知中心正常，「个人中心」一直转圈未加载；设置页版本号尚未确认（41 还是 51 未回）。见“未解决事项”。

## 改动文件（仅 3 个，功能代码一字未动）

| 文件 | 改动 |
|---|---|
| `app/main/build.gradle.kts` | versionCode 50 → 51；versionName `2.0-batch34` → `2.0-batch35` |
| `.github/workflows/android.yml` | debug badging 校验 50/batch34 → 51/batch35；release badging 校验 41/batch25 → 51/batch35 |
| `app/main/src/main/AndroidManifest.xml` | 修复提交 `692e9c7d`：加 1 处 `androidx.work.impl.foreground.SystemForegroundService` 的 `<service>` 声明，`android:foregroundServiceType="dataSync"`，`android:exported="false"`，与 `MusicPlaybackService` 的 `mediaPlayback` 声明同款写法；只为过 lintVitalRelease，不改业务逻辑 |

说明：`core/data/.../DiscoverRepository.kt:101` 的构造函数默认值仍是 `"2.0-batch34"` / 50，未动——生产唯一构造点在 `QianzhiApp.kt:166-171`，取的是 `BuildConfig.VERSION_NAME` / `VERSION_CODE`（已随升版变 51/batch35）；默认值只供 JVM 测试用，配套测试 `Batch11Test` 是自带显式参数断言，不依赖默认值。`Batch11AdminTest` 里的 `2.0-batch25` 是上一正式版记录的测试数据，与本次升版无关。

## 构建

- 同 HEAD 的 push 触发 Debug run `51866990277`：**success**；测试 848/848（见 TEST_REPORT）。
- Release run `51866995794`（workflow_dispatch，HEAD `5813d51d`）：**failure**。8 组单测在 Release 任务里全部 BUILD SUCCESSFUL，构建死在 `:app:main:lintVitalRelease FAILED`，assembleRelease 未执行，无产物、无 artifact。
- 修复后重跑 Release run `51869251673`（workflow_dispatch，HEAD `692e9c7d`）：**success**。`lintVitalRelease` 通过；8 组单测全部 BUILD SUCCESSFUL；`assembleRelease` 完成；badging 校验（正式包名 + 版本）与 apksigner 签名指纹门控均通过；产物 artifact `qznb-batch2-my-release`（7,149,856 字节）。

## 正式 APK

- 本地产物：`~/workspace/tools/cloud-build/apk-release/main-release.apk`，**7,796,196 字节**，SHA-256 `e2d7a6c56597a6a99c52da27270170cb63582c59e8485d126bde16a167be2592`
- 本地 AXML 解析确认：package `pw.qianzhi.app.native`、versionCode `51`、versionName `2.0-batch35`，无 `2.0-batch34` 残留
- 签名指纹门控在云端构建内通过（与正式密钥证书 `5D:F0:32:E8:…:2D:85:F2:7F` 一致）；未生成新密钥、未新建 Secret

## 托管

- 网站仓 qznb main 提交 `8bfba6a052383e2085bd24e91cd278ab1c92a6a3`（基底 `3c4df3a868e05259bf16663c1ee366168a234b1e`，推送前 API 核对未动；只加 `public/app/releases/51/qianzhi-native-2.0-batch35.apk` 一个文件，`/releases/41/` 及之前不动）
- Pages 部署 run `51871904650`（Deploy to GitHub Pages）：**success**
- 线上回下载核对：`https://qianzhi.pw/app/releases/51/qianzhi-native-2.0-batch35.apk` 重新下载 7,796,196 字节，SHA-256 与构建产物完全一致；AXML 再验 package / 51 / 2.0-batch35 通过

## 卡住的原因（根因已查实）

Release 任务日志唯一错误（两处同款）：

```
Error: Missing dataSync foregroundServiceType in the AndroidManifest.xml
[SpecifyForegroundServiceType from androidx.work]
.../app/system/DownloadWorker.kt:143
```

- `DownloadWorker.createForegroundInfo()` 在 API 29+ 传了 `FOREGROUND_SERVICE_TYPE_DATA_SYNC`。
- `AndroidManifest.xml` 只声明了 `FOREGROUND_SERVICE_DATA_SYNC` 权限，没有给 WorkManager 的前台服务声明 `android:foregroundServiceType="dataSync"` 的 `<service>` 项；lint `SpecifyForegroundServiceType` 在 Release 构建（lintVitalRelease）上是硬错，Debug 构建不跑它。
- **与升版无关，是第二阶段就埋下的潜伏问题**：`DownloadWorker` 是第二阶段批 4 加的（`PHASE2_BATCH4_CHANGELOG.md:48`，前台服务 dataSync 保活）；上一次 Release 构建是模块 5 的 41 版（2026-12-20），那时还没有这个 Worker；之后所有构建都是 Debug，从未跑过 lintVitalRelease，所以 848 项测试全过也发现不了。

## 建议的修法（已执行，2026-12-26）

在 `AndroidManifest.xml` 的 `<application>` 内加 WorkManager 前台服务声明（与已有的 `MusicPlaybackService` 的 `mediaPlayback` 声明同款写法）：

```xml
<service
    android:name="androidx.work.impl.foreground.SystemForegroundService"
    android:foregroundServiceType="dataSync"
    android:exported="false" />
```

已由修复提交 `692e9c7d8b147bd46209a0b103c74d1ec5dc4df2` 落地（推送前 API 核对分支头仍是 `5813d51d`），重跑 Release run `51869251673` success，`lintVitalRelease` 通过。修法只加 1 处声明，不动业务逻辑、不升版本、不新增测试。

## 发布前基线（只读核对，生产库零写操作；修复后重跑前再次复核）

- `native_app_releases` 表：6 行，历史最高 version_code `41`（id=7，2.0-batch25，2026-12-20 15:55 发布）
- `site_settings` 镜像：`native_app_version_code` = `41`，`native_app_version_name` = `2.0-batch25`（`public_native_app_update()` 回读一致，SHA `ec8be0d7…`、地址 `/releases/41/…batch25.apk`、大小 4429110、force false）
- 51 满足两层硬拦：下载地址数字 51 == 序号 51；序号 51 > 历史最高 41

发布后：镜像已变为 51 / 2.0-batch35，表新增 id=8（code 51），见“发布”一节。

## 发布（已完成，2026-12-26 08:53）

- 云浏览器首试失败：提交被 `administrator required`（错误码 42501）拦下；当时页面显示线上最新版本“（未设置）（序号 0）”、发布历史“暂无原生版发布记录”，说明该会话没有管理员权限，未进入 6 位二级密码步骤；随后云浏览器连 admin.qianzhi.pw 都打不开（ERR_SSL_PROTOCOL_ERROR）。
- 换手机浏览器重试：退出旧会话、用超管账号 2407734521@qq.com 重新登录，用户本人输 6 位二级密码后，页面显示线上最新版本 2.0-batch25（序号 41）、发布历史有记录，具备管理员权限；逐项核对表单后提交，页面提示“已发布原生版 2.0-batch35，原生 App 下次启动或切回前台时会检查更新。”；提交后线上最新版本变为 2.0-batch35（序号 51），历史新增记录 2.0-batch35 · #51。
- 数据库直读验证（08:53）：`public_native_app_update()` 返回 code `51`、版本名 `2.0-batch35`、地址 `https://qianzhi.pw/app/releases/51/qianzhi-native-2.0-batch35.apk`、SHA-256 `e2d7a6c5…2592`、大小 7796196、强制关、最低 0；`native_app_releases` 新增 id=8（code 51，published_at 2026-12-26 00:53:25 UTC），旧行未动。

## 未解决事项

- 手机端「个人中心」加载问题（未解决）：用户 09:00 录屏中，首页、通知中心正常，「个人中心」一直转圈未加载。等待实际安装版本确认（设置页显示 41 还是 51）后再排查；本次不修、不查。

## 未做事项

- 已通过管理后台发布（2026-12-26 08:53，见“发布”一节）；发布经 `admin_publish_native_app_release()` 更新了 `native_app_releases`（新增 id=8）与 `site_settings` 镜像，数据库直读验证通过
- 未合并 Compose PR #1（仍 open、mergeable，头已随修复提交变为 `692e9c7d`），未动模块 1–5 与第二阶段各批功能代码
- 未新增测试；未用 Claude（Claude 账号已暂停，本次纯升版 + 1 处声明也不需要）
- 交付副本：`~/workspace/your_files/正式版-v2.0-batch35.apk`（与构建产物 SHA 一致）
