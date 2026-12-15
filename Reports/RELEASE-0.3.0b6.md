## 0.3.0b6 · iOS / iPadOS 渲染与并发修复

- iPhone 和 iPad 在后台预热 39 条 Metal 管线，复用相同的着色器常量。确认整段绘制不需要深度或模板时，跳过这些附件。两类人物材质加入保留高光的肤色补光。
- 修复 GPU 完成状态、显示节拍、预热配置、提交线程标识和呈现计数的 5 处并发读写问题。切回前台时丢弃旧队列请求，切换插帧时保留原生帧率偏好。
- 修正同一进程再次进入游戏时的上屏时间统计，避免迟到的 GPU 回调覆盖新一轮计时。

**验证范围**　修复前的 b6 候选在 M4 iPad 上完成两轮《ゴーストルール》EXTREME，720p 经 MetalFX 输出 1080p，实际呈现分别为 59.66 和 59.46 FPS。最终 IPA 已通过构建与并发专项回归，尚未在真机重复整曲。没有证据表明帧率稳定性已提高。

**安装**　iOS / iPadOS 请使用原签名团队和应用标识重新签名 IPA，备份后覆盖安装。Mac 延续 b5 的渲染逻辑，已装 b5 可使用签名差分，其他版本可用完整 DMG。安装包不含 XCI、密钥、游戏资源库或个人存档。

## 0.3.0b6 · iOS and iPadOS rendering and concurrency fixes

- Prewarm 39 Metal pipelines in the background, reuse identical shader constants and skip depth and stencil attachments only when the entire pass can omit both. Two character material variants now get fill lighting that preserves highlights.
- Fix five data races involving GPU completion, display timing, warm-up settings, submission thread identity and presentation counts. Reject stale requests after suspension and preserve the native frame-rate preference when switching frame generation.
- Map presentation timestamps to the current session and prevent late GPU callbacks from overwriting newer timing data.

**Validation**　Before the concurrency fixes, an M4 iPad completed Ghost Rule EXTREME twice at 720p with MetalFX output at 1080p. Presented FPS averaged 59.66 and 59.46. The final IPA passed the build and focused concurrency checks. A full-song device rerun is pending. Improved frame pacing has not been established.

**Installation**　Back up saves, sign the IPA with the same team and application ID, and install over the existing app. Mac retains the b5 rendering behavior. Mac b5 users can install the signed delta through the updater. The full DMG is also available. Packages exclude XCI files, keys, the game resource library and personal saves.

## 回归记录 / Regression coverage

| 测试 / Test | 覆盖范围 / Coverage |
| --- | --- |
| ThreadSanitizer | 5 个复现用例修复后均通过 / Five isolated reproducers passed after the fix |
| GPU 与队列 / GPU and queue | 50,000 exchanges, 1,000 timing resets, 100 saturated suspend/resume cycles |
| 显示 / Display | 1,000 cadence cycles, 100 pending stops, late frame callbacks and slot reuse |
| Metal API validation | 2,048 concurrent constant-buffer reuse checks on a Mac GPU |
| iPhoneOS Release | arm64 build, matching generated renderer, Clang shallow analysis of the renderer reduced from 1 finding to 0 |

Mac 上运行了抽取自 iPhoneOS 渲染代码的测试，分别使用 ThreadSanitizer 和 AddressSanitizer / UBSan。显示时序与 GPU 交接由受控回调模拟。真机对照在修复前进行，未用光追阴影，未开启插帧。旧版 b4 在同一台 M4 上测得 59.77 FPS。两次 b6 候选中超过 50 毫秒的间隔分别为 1 和 4 次。

The tests run selected iPhoneOS renderer code on a Mac under ThreadSanitizer and, separately, AddressSanitizer / UBSan. Controlled callbacks exercise display timing and GPU handoff. The earlier device runs used original stage shadows and no frame generation. Build 4 presented 59.77 FPS on the same M4. The two b6 candidate runs had one and four intervals over 50 ms, respectively.

Run `sh Tests/MobileRenderer/run.sh` on an Apple Silicon Mac with Xcode and a Metal device. The suite uses synthetic inputs and requires no game files.
