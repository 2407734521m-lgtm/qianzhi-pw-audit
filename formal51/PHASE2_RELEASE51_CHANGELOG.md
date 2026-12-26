# 第二阶段正式版变更记录 — 2.0-batch35 / code 51（已完成：正式 APK 已托管，待后台发布）

- 版本：`2.0-batch35` / code `51`
- 基底：Compose 分支 `feat/batch2-login`，tip `89af6951e5755555cbfa1c2da4c41d60ca1b1d17`（第二阶段最终版，Debug code 50 / 2.0-batch34）
- 本次提交：`5813d51d426ed449f9855ed0c234ca1504fa99b1`（升版提交）+ `692e9c7d8b147bd46209a0b103c74d1ec5dc4df2`（Manifest 修复提交）
- 状态：**已完成——Release 构建 success，正式 APK 已托管到 qznb `/releases/51/`，Pages 部署 success，线上回下载 SHA 一致。未通过管理后台发布（主代理浏览器步骤，须用户输二级 PIN）。**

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

## 未做事项

- 未通过管理后台发布（主代理浏览器步骤，须用户输二级 PIN）；未调用 `public_native_app_update`，未改 `native_app_releases` / `site_settings`，未写生产库
- 未合并 Compose PR #1（仍 open、mergeable，头已随修复提交变为 `692e9c7d`），未动模块 1–5 与第二阶段各批功能代码
- 未新增测试；未用 Claude（Claude 账号已暂停，本次纯升版 + 1 处声明也不需要）
- 交付副本：`~/workspace/your_files/正式版-v2.0-batch35.apk`（与构建产物 SHA 一致）
