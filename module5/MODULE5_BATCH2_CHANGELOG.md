# 模块 5 批 2 变更记录 — 媒体消息（图片 / 语音 / 视频 / 文件）

- 批号：B2
- 版本：`2.0-batch19` / code `35`
- 基底：B1 提交 `0dd446c8`（待云端构建变绿后以实际 tip 为准；见测试报告）
- 审计依据：`MODULE5_AUDIT.md` §(b)/(c)（媒体标记与 Storage 规则）
- 状态：代码与测试已写完；云端构建验证待跑。

## 改动文件

### 新增

| 文件 | 内容 |
|---|---|
| `core/data/.../ChatMedia.kt` | 纯函数：`chat-media` 桶与 15/50MB 上限、60 秒语音上限、文件名清洗（`\|`/`]`→`_`、80 字符）、可执行后缀拦截、唯一存储名、对象路径、图片/语音/视频/文件四种 `[[im-…:…]]` 体构造、`_480` 小图路径、上传前检查 |
| `core/data/.../ChatMediaTest.kt` | 上述纯函数单测（清洗、拦截、唯一名、路径、标记往返解析、小图、检查） |
| `feature/chat/.../ChatMediaPrep.kt` | Android 侧准备：图片下缩 1440 / JPEG 82 / `_480` 小图（GIF 原样直传无小图）、视频首帧海报、拍照 FileProvider Uri、MediaRecorder AAC `.m4a` 录音（60 秒自动停）、MediaPlayer 单例语音播放（进度/时长） |

### 修改

| 文件 | 改动 |
|---|---|
| `core/data/.../ChatRepository.kt` | 接口 + 实现新增 `uploadChatMedia`（Storage REST 网关上传主文件 + 尽力传小图/海报；存储名唯一化，`x-upsert: false` 下重名不再失败）与 `deleteChatMediaObjects`（发送失败后清理已传对象，网站同款规则）；`ChatRepositoryImpl` 构造加 `uploadGateway: AvatarUploadGateway? = null` |
| `core/data/.../ChatRepositoryTest.kt` | 新增 `RecordingGateway` 与上传单测（唯一路径 + 小图路径 + 桶名 + 失败透传） |
| `feature/chat/.../ConversationViewModel.kt` | `OutboxEntry` 加 `mediaPayload` / `uploadProgress` / `uploadLabel` / `uploadedPaths`；新增 `sendMedia`（先上传再插标记体，失败原地重试——上传失败重传、插入失败只重插不重传并清理已传对象）、`reportError`、`mediaUrls` 签名流 + `mediaUrlFor` + `signMediaPathsFor`（加载/增量/Realtime 合并时批量签 `chat-media` 1 小时 URL） |
| `feature/chat/.../ConversationScreen.kt` | 附件栏（图片/拍照/语音/视频/文件）、录音条（计时、60 秒自动发送、取消）、图片气泡（小图、点按全屏预览）、语音气泡（播放/暂停、进度条、时长）、视频气泡（海报、点按系统播放器）、文件气泡（名/大小、DownloadManager 下载）、发送箱上传进度条 |
| `feature/chat/.../ChatListViewModelTest.kt`、`ConversationViewModelTest.kt` | Fake 仓储补新接口方法；会话 VM 新增三项媒体单测（上传成功→标记体合并、上传失败→重试重传、插入失败→清理已传对象） |
| `app/main/.../QianzhiApp.kt` | `ChatRepositoryImpl` 传入头像上传用的 `avatarUploadGateway`（同一 Storage REST 网关，桶无关） |
| `app/main/.../AndroidManifest.xml` | 加 `RECORD_AUDIO`（点语音按钮时才申请；图片/视频/文件走系统选择器，不需要媒体读取权限） |
| `app/main/.../res/xml/file_paths.xml` | FileProvider 加 `cache-path chat-photos/`（拍照临时文件） |
| `app/main/build.gradle.kts` | versionCode 35 / versionName `2.0-batch19` |
| `.github/workflows/android.yml` | debug badging 改 35 / 2.0-batch19 |
| `MODULE5_BATCH2_CHANGELOG.md` | 本文件 |
| `MODULE5_BATCH2_TEST_REPORT.md` | 测试报告（构建后更新） |

## 已完成功能

- 图片：系统选择器或拍照 → 15MB 校验 → 下缩 1440 / JPEG 82 → 传 `chat-media`（唯一名）→ `_480` 小图尽力传 → 消息体 `[[im-image:<path>]]`；列表与气泡用小图签名 URL，点按全屏原图预览；GIF 原样直传（不破坏动画、无小图）。
- 语音：点麦克风申请录音权限 → MediaRecorder AAC `.m4a` → 60 秒自动发送/可取消 → 体 `[[im-audio:<path>]]`；气泡点按播放/暂停、进度条、时长（播过一次后记住）。
- 视频：50MB 校验 → 首帧海报 JPEG 尽力传 → 体 `[[im-video:<path>|<poster>]]`；气泡显示海报 + 播放钮，点按调系统播放器播签名 URL。
- 文件：50MB 校验、可执行后缀拦截、文件名清洗 → 体 `[[im-file:<path>|<name>|<size>]]`；气泡显示名/大小，点下载走 DownloadManager 到公开 Downloads 目录。
- 发送箱：媒体上传显示“上传中 N%”+ 进度条；上传失败点按重试（重传）；插入失败点按重试（只重插，已传对象先清理）；网站来信的媒体与原生互通（同一标记、同一桶、同一路径规则）。

## 数据库 / RPC / Storage / RLS

- 无新增、无修改。复用 `chat-media` 桶（私有、50MB）与已有 Storage 策略（`<cid>/<uid>/…` 路径 + 会话成员门控）；上传走与头像同一 Storage REST 端点（用户 access token + apikey + `x-upsert: false`）。

## 影响 Modules 1–4

- 无功能影响。`file_paths.xml` 只新增一个 `cache-path`；`AndroidManifest` 只新增 `RECORD_AUDIO` 声明；`QianzhiApp` 只给聊天仓储多传一个已有的网关实例。

## 已知风险 / 待验证

1. `BucketApi.delete(paths)` 的 supabase-kt 签名以云端构建为准（失败时按日志修正；该调用只影响失败清理，不影响主流程）。
2. `LinearProgressIndicator(progress = { … })` lambda 重载需 Material3 1.3+（BOM 2025.10.01 满足）；云端构建验证。
3. 视频播放走系统播放器（ACTION_VIEW + 签名 URL），不做应用内播放器；弱网下播放失败由系统播放器提示。
4. 语音时长只在播过一次后显示（时长来自 MediaPlayer prepare 后的 duration）；未播过的语音只显示“语音”。

## 下一批任务（B3）

- 回复跳转原文（jump-to-original，向上翻页直至命中/60 轮上限）、表情回应渲染与切换（6 个 tapback + Realtime reactions 订阅）、长按菜单（回复/回应/复制/转发/编辑/撤回/下载）、会话内搜索 + 跳转结果、转发（复制媒体对象到目标会话 + `forward_chat_message`）。
