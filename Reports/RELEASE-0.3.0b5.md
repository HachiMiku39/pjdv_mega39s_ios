## 0.3.0b5 · Mac 画质与人物光照

Mac 启动页打开 **画质 → PC 画质（实验）**，选择 **Future Tone · 900p → 1080p MetalFX**。屏幕和设备支持时，可在「900p 超分策略」里切换模式。下次进入游戏时生效。

- **MetalFX Spatial** 先放大 3D 场景，再绘制音符和界面。遇到快速动作拖影时建议先用这一档。
- **Temporal（实验）** 在支持的 Mac 上使用同帧深度和估算运动。需要 macOS 14.4 或更高版本。缺少可用深度时回落到空间超分。
- **动态 810–900p（实验）** 按持续 GPU 负载调节场景分辨率，界面目标保持 1080p。减少了深度缓冲重复分配，并增加了管线预热。
- 调整 Future Tone 人物的暗部补光，减轻蓝光下脸颊发灰和暖光下肤色偏红。《ゴーストルール》可另选经校验的 Steam 舞台文件 `stgpv266.farc`。这个可选文件不随应用分发，人物光照调整可单独使用。

**验证范围**　M3 Max 前台运行《ゴーストルール》EXTREME，AutoPlay、900p Temporal → 1080p、高清舞台、SDR、原生 60 档。整曲 201.40 秒，呈现 59.92 FPS，P95 和 P99 均为 16.67 ms，最长 25.00 ms。该次跑分在最后一次肤色微调前完成。调色后复看了《39みゅーじっく！》《恋は戦争》和《ゴーストルール》的 PV。后者有个别闪光镜头在最终合成时局部过曝，仍待核对。

**更新**　Mac build 4 可从启动页获取签名差分。其他版本可用完整 DMG 覆盖安装。配套的未签名 IPA 沿用上版移动端渲染资源。此次图形更新仅限 Mac，无需为这些功能重装 iOS 版。

### 移动端后续方向

- **iOS / iPadOS**　优先验证 720p 场景到 1080p 输出时的音符清晰度和连续触控响应。用 M1、M4 分别测试长帧、内存和温升，并核对原版及 Mod 人物在冷暖光下的肤色。
- **[Android](https://github.com/HachiMiku39/pjdv_mega39s_android)**　优先优化 Vulkan 管线预热和驱动更新后的缓存管理。在 Adreno、Mali 和折叠屏内外屏上，以同曲同难度演奏比较 720p 与 1080p，分别记录内部渲染尺寸、实际呈现帧率与 P95 / P99 帧时间。

以上移动端内容为后续计划，尚未随本版推出。

---

## 0.3.0b5 · Mac graphics and character lighting

In the Mac launcher, open **Quality → PC graphics (experimental)** and select **Future Tone · 900p → 1080p MetalFX**. On supported displays and hardware, choose a mode under **900p upscaling**. The selection takes effect the next time you start the game.

- **MetalFX Spatial** upscales the 3D scene before notes and menus are drawn. Try this mode first if fast motion leaves trails.
- **Temporal (experimental)** uses same-frame depth and estimated motion on supported Macs running macOS 14.4 or later. It falls back to spatial upscaling when usable depth is unavailable.
- **Adaptive 810–900p (experimental)** adjusts scene resolution under sustained GPU load while keeping the UI target at 1080p. This build also reduces repeated depth buffer allocations and warms up more rendering pipelines.
- Updated Future Tone skin lighting reduces gray shadows under blue lights and excessive redness in warm light. An optional, verified Steam stage file (`stgpv266.farc`) can be selected for Ghost Rule. The file is separate from the app and is optional for the character lighting changes.

**Test coverage**　An M3 Max ran Ghost Rule on EXTREME in the foreground with AutoPlay, 900p Temporal → 1080p, the HD stage, SDR and a native 60 FPS target. Over 201.40 seconds, presented frames averaged 59.92 FPS. P95 and P99 were both 16.67 ms, with a maximum interval of 25.00 ms. This run preceded the last skin adjustment. After that change we checked the PVs for 39 Music!, Love Is War and Ghost Rule. A brief flash in Ghost Rule still clips highlights in the final composite.

**Updating**　Mac build 4 can download a signed delta through the launcher. Other versions can use the full DMG. The accompanying unsigned IPA keeps the previous mobile rendering assets. The new graphics options are Mac-only. Existing iOS users can skip this update if they only want these options.

### Mobile priorities

- **iOS / iPadOS**　Check note clarity and rapid touch input with 720p scenes upscaled to 1080p. Compare long frames, memory use and thermals on M1 and M4, then check skin lighting on original and modded characters under cool and warm stage lights.
- **[Android](https://github.com/HachiMiku39/pjdv_mega39s_android)**　Improve Vulkan pipeline warm-up and cache handling after driver updates. Compare 720p and 1080p in the same song, difficulty and gameplay mode on Adreno, Mali and both foldable displays. Track internal resolution, presented FPS and P95 / P99 frame times separately.

These mobile items are plans for future builds.
