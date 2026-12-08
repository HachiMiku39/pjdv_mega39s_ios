# PJDV M39 0.3.0b1

2026-12-08 · [English](#english) · [GitHub 下载](https://github.com/HachiMiku39/pjdv_mega39s_ios/releases/tag/v0.3.0b1)

### 用一首歌选画质

在启动页的「实验功能」中打开「性能测试」。如果是首次导入游戏，请先关掉 AutoPlay，正常启动游戏并完成首次存档。点「开始测试」后，App 自动选择当前曲库里《ゴーストルール》的最高可用谱面，从本机支持的最高内部 3D 分辨率开始，以原生 60 FPS 自动演奏到结算。演奏期间请让游戏保持前台。

测试使用独立临时存档。想提前结束时，点游戏画面顶部的「性能测试 → 取消性能测试」。正常结算和取消都能返回启动页，并保留普通成绩与画质设置。若提前打开测试面板，资源校验完成时「开始测试」会自动变为可点。

### 怎样读报告

舞台 FPS 记录游戏出帧，屏幕 FPS 记录实际呈现。P95 是 95% 的显示帧间隔都能达到的上限，数值越小通常越流畅。评级也检查全曲最慢的连续五秒，跨段和曲尾的停顿都会计入。切到后台、采样不足、配置改变或设备过热时会提示重测。若建议降低分辨率，可以从结果页选择下一档。取消会保留上次有效建议。

以下数据来自定版前的本地 0.2.3 build 10 候选。0.3.0b1 更新了版本元数据，两平台的可执行文件 UUID 均与实测版一致。两台真机在前台用日版 1.0.9 的 EXTREME 谱面完整演奏，均开启增强舞台、SDR 和原生 60 FPS。每台最后一轮采样 201.3 秒。

| 设备和配置 | 舞台 / 屏幕 FPS | P95 / P99 帧间隔 | 最慢连续 5 秒 | 最长单帧 | 超过 50 ms |
| --- | --- | --- | --- | --- | --- |
| M3 Max，内部与输出 1080p，PC 人物材质，MetalFX 和 RT 关闭 | 59.72 / 59.71 | 25.00 / 25.00 ms | 58.8 FPS | 41.67 ms | 0 次 |
| M4 iPad Pro，内部 720p，MetalFX 输出 1080p，原版人物材质，启用 RT 选项与 10 个 Mod | 59.89 / 59.76 | 16.67 / 16.67 ms | 58.0 FPS | 54.17 ms | 1 次 |

**M3 Max 建议复测 720p。** 同配置三轮的 P95 分别为 16.67、25.00 和 25.00 ms。**M4 iPad 建议保留 720p。** 全曲有一次 54.17 ms 停顿。两台设备均已正常结算并回到启动页，存档校验一致。公开更新沿用原始 0.2.0 build 1 中的部分着色器，铁网等透明材质在个别镜头可能与本地测试画面有差异。

### 退出与覆盖更新

- **磁盘不足时退出。** 在 M3 Max 上将跑分临时存档放入独立的 144 MiB APFS 卷。演奏中写满并收到系统空间不足错误后，点击取消，0.73 秒出现取消结果。回到启动页后可再次开始普通游戏。临时档已清理，普通档校验一致。
- **iPad 保留导入记录。** 覆盖更新时，即使系统移动了 App 的 Documents 目录，也能记住已处理的 XCI 和密钥。迁移旧记录时可能需要一次完整校验。M4 首次迁移读取 41.95 GB，第二次覆盖安装后 3.2 秒识别已有文件，跳过了整库重读。替换导入文件仍会触发检测。

### 安装 0.3.0b1

旧版启动更新检查只识别 IPA／DMG 附件，请从本版发布页手动下载对应平台的 ZIP。两个离线更新工具都使用你保留的 **0.2.0 build 1 原始安装文件**，即使设备上已运行其他版本，也使用同一个底包。[下载更新](https://github.com/HachiMiku39/pjdv_mega39s_ios/releases/tag/v0.3.0b1)

- **Apple Silicon Mac** 上解压 `PJDVM39-0.3.0b1-macOS-update-from-b1.zip`，打开 `Update-PJDVM39-Mac.command`，选择原始 build 1 DMG 和输出目录。退出旧版后启动生成的新 App。
- **iPhone／iPad** 用户在电脑上解压 `PJDVM39-0.3.0b1-iOS-update-from-b1.zip`，保留其中的差量 ZIP。用 Python 3.9 或更新版本从解压目录执行下面的命令，再用现有应用标识和签名身份签名并覆盖安装。

```sh
python3 pjdv_ios_update.py "/path/to/build1-unsigned.ipa" PJDVM39-0.2.0b1-to-0.3.0b1-iOS-host-update.zip "/path/to/PJDVM39-0.3.0b1-iOS-unsigned.ipa"
```

首次安装或底包不匹配时，可用自己的游戏副本按仓库说明准备所需的本地输入。[本地构建指南](https://github.com/HachiMiku39/pjdv_mega39s_ios/blob/v0.3.0b1/BUILDING.md)

## English

### Choose a graphics setting with Ghost Rule

Open **Home → Experiments → Performance test**. After importing the game for the first time, turn AutoPlay off, launch normally and let the game create its first save. Choose **Start test**. The app finds the highest Ghost Rule difficulty in your library, starts at the device’s highest supported internal 3D resolution and plays the song through to its results screen at a native 60 FPS target. Keep the game in the foreground.

The benchmark uses a temporary save. To stop early, open **Performance test → Cancel performance test** at the top of the game screen. Completing or cancelling returns you to the launcher with your regular scores and graphics preferences intact. If you open the test panel while resources are being checked, **Start test** becomes available as soon as the check finishes.

### Reading the results

Stage FPS measures frames produced by the game. Displayed FPS measures frames presented on screen. P95 is the frame interval that 95% of displayed intervals fall at or below. The benchmark also checks the slowest continuous five seconds anywhere in the song, including stalls across sample boundaries or at the end. It prompts for a retest if the app goes into the background, sampling is incomplete, settings change or the device gets too hot. A lower-tier recommendation lets you retest from the results screen. Cancelling preserves the last valid recommendation.

These measurements come from the local 0.2.3 build 10 candidate. Version 0.3.0b1 updates the bundle version metadata. The executable UUID on each platform matches the tested build. Both physical devices played the EXTREME chart from the Japanese 1.0.9 game in the foreground with the enhanced stage, SDR and native 60 FPS. Each final run covered 201.3 seconds of gameplay.

| Device and settings | Stage / displayed FPS | P95 / P99 interval | Slowest 5 s | Longest frame | Frames over 50 ms |
| --- | --- | --- | --- | --- | --- |
| M3 Max, 1080p internal and output, PC character materials, MetalFX and RT off | 59.72 / 59.71 | 25.00 / 25.00 ms | 58.8 FPS | 41.67 ms | 0 |
| M4 iPad Pro, 720p internal, 1080p MetalFX output, original character materials, RT option and 10 mods enabled | 59.89 / 59.76 | 16.67 / 16.67 ms | 58.0 FPS | 54.17 ms | 1 |

**The M3 Max recommendation was to retest at 720p.** Three runs at the same settings returned P95 intervals of 16.67, 25.00 and 25.00 ms. **The M4 iPad recommendation was to keep 720p.** It had one 54.17 ms stall. Both devices reached the game’s results screen and returned to the launcher with matching save checksums. The public update retains some shaders from the original 0.2.0 build 1 package. Transparent materials such as metal grilles can look different in individual shots compared with the local test build.

### Exiting a test and updating in place

- **Low disk space.** On the M3 Max, the temporary benchmark save was placed on a dedicated 144 MiB APFS volume. Once writes to that volume returned an out-of-space error during the song, choosing Cancel displayed the cancellation result in 0.73 seconds. The app removed the temporary save, the regular save checksums matched, and normal game launch was available again.
- **iPad imports.** The app recognizes previously processed XCI and key files after an update, even when iPadOS moves the app’s Documents directory. Migrating an older record may trigger one full verification. The first migration on the M4 read 41.95 GB. After a second installation, the same files were recognized in 3.2 seconds and the full reread was skipped. Changing an input file still triggers detection.

### Installing 0.3.0b1

Earlier versions of the launcher check for IPA or DMG attachments. Download the ZIP for your platform manually from this release page. Both offline updaters take your saved **original 0.2.0 build 1 installer** as input, even if you are running a newer version. [Download the update](https://github.com/HachiMiku39/pjdv_mega39s_ios/releases/tag/v0.3.0b1)

- **Apple Silicon Mac.** Extract `PJDVM39-0.3.0b1-macOS-update-from-b1.zip`, open `Update-PJDVM39-Mac.command`, and select the original build 1 DMG and an output folder. Quit the previous app and open the newly generated app.
- **iPhone or iPad.** On a computer, extract `PJDVM39-0.3.0b1-iOS-update-from-b1.zip` and keep the inner patch ZIP intact. From the extracted folder, run the Python command above with Python 3.9 or later and your original unsigned build 1 IPA. Sign the resulting IPA with the app identifier and signing identity from your existing installation and install it in place.

For a first installation or a different base package, use your own game copy to prepare the local build inputs. [Local build guide](https://github.com/HachiMiku39/pjdv_mega39s_ios/blob/v0.3.0b1/BUILDING.md)
