# 0.3.0b7 · Mac 高刷验收 / Mac high-refresh validation

M3 Max，3840×2400、120 Hz 屏幕，游戏区 3840×2160，内部 1920×1080，MetalFX Spatial。预先关闭整画面插帧、HDR、光追与 Mod。从独立测试版的启动页进入节奏游戏、街机模式，在列表选《ゴーストルール》EXTREME 9 星并开始 AutoPlay。全屏前台观测 197/197 次。结算 715 COOL、PERFECT、101.21%，临时 AutoPlay 未改动普通测试档的内容。未测真人输入延迟。

The instrumented Mac test used an M3 Max and a 3840×2400 120 Hz display, with internal 1920×1080 and MetalFX Spatial output at 3840×2160. Full-frame interpolation, HDR, ray tracing and Mods were off. We selected Ghost Rule EXTREME (9 stars) in Arcade Mode through the visible menus. All 197 window samples were in the foreground. AutoPlay finished with 715 COOL, PERFECT and 101.21%. Both ordinary test save files were unchanged. Manual input latency was outside this test.

| 指标 / Metric | b7 调整前 / Before tuning | 调整后 / After tuning |
|---|---:|---:|
| 有效区间 / Measured duration | 196.40 s | 196.80 s |
| 主画面生成 / Main frame production | 60.00 FPS | 60.00 FPS |
| 可见主画面编号 / Visible source IDs per second | 59.86 | 59.91 |
| 实际显示含音符 / Presentation including notes | 102.35 FPS | 111.09 FPS |
| P95 / P99 | 19.82 / 20.82 ms | 12.58 / 20.82 ms |
| 间隔超过 20 ms / Gaps over 20 ms | 771 | 394 |
| 最长间隔 / Worst gap | 30.40 ms | 37.49 ms |
| 每秒至少 115 帧 / Whole seconds at 115+ FPS | 111 / 196 | 149 / 196 |
| 内存峰值 / Peak memory | 2721 MiB | 2746 MiB |

前后各一次，基线是此前的高刷测试版。对 Metal 返回的正上屏时间去重，排除加载和结算。按最后 196.4 秒对齐，结果为 102.35 与 111.07 FPS。四次超过 33.34 ms 的间隔出现在约 36、88、115 和 121 秒，均无额外音符快照，主画面显示命令在目标时间前完成。开头采样的 180 个主画面编号中，仅 90 个观察到目标场景的绘制。不能将主画面生成速率等同于每秒独立的 3D 更新次数。静止和移动色块测试验证了混合逻辑，仍需更多实际镜头对照。

Each column represents one run. The baseline was the earlier high-refresh test build. Counts use unique positive Metal presentation timestamps and exclude loading and results. Aligning the last 196.4 seconds yields 102.35 and 111.07 FPS. Four gaps over 33.34 ms occurred near 36, 88, 115 and 121 seconds. No extra note snapshot was available in those gaps. The main display commands finished before their targets. In the opening sample, only 90 of 180 main frame IDs drew to the tracked scene target. Main frame rate does not measure distinct 3D updates. Synthetic moving and still patches verified the blend logic. More in-game comparisons are needed.

## iPad Pro M4 · iPadOS 27.3

M4 iPad Pro 真机已从启动页完成《ゴーストルール》EXTREME，结算为 715 COOL、PERFECT、101.21%。MetalFX 720p → 1080p、音符高刷开启，演奏期间 18 次上屏读数为 60.0–90.5 FPS，中位数 78.1 FPS。该区间为抽样，不能当作整曲均值。

在原有 b6 上覆盖安装本地签名 b7，保留 1.0.9 资源、27 个 DLC 和 10 个已启用的 Mod。用 XCTest 点按启动页「图形实验」，确认 MetalFX 和音符与界面 120 Hz 同时选中，开启临时存档 AutoPlay。经主菜单 → 节奏游戏 → 街机模式，以虚拟方向键选曲并确认 EXTREME 9 星。演奏时整画面插帧已自动关闭，舞台光追回退。预期为歌曲完成并显示结算。

以第一次和最后一次演奏中界面采样为界，145.7 秒内提交 8,713 帧，约 59.8 FPS。提交计数按界面刷新，有采样误差。上屏数据来自 Metal 呈现回调的一秒滚动窗口，包含音符额外更新。排除载入、选曲与结算。主画面编号 17,700 至 25,800 的 28 组日志中，每组 300 帧的主画面上屏间隔 P99 均为 25.00 ms。该统计不含额外音符帧。截图与界面读取可能扰动帧时间。未测 iPhone 实机或真人判定延迟。

On a physical M4 iPad Pro, Ghost Rule EXTREME completed with 715 COOL, PERFECT and 101.21%. With MetalFX scaling 720p to 1080p and high-refresh notes enabled, 18 in-song display readings ranged from 60.0 to 90.5 FPS, with a median of 78.1 FPS. These are samples, not a full-song average.

XCTest operated the shipping interface on a locally signed b7 installed over b6. The device retained v1.0.9 data, 27 DLC and 10 active Mods. Both graphics options were checked in the launcher. AutoPlay used temporary saves. The test opened Rhythm Game → Arcade Mode, used the virtual D-pad to select the 9-star chart and checked that the results screen appeared. Whole-frame interpolation switched off for gameplay. Stage shadows fell back to the original path.

The HUD counter advanced by 8,713 submitted frames in 145.7 s, approximately 59.8 FPS. Sampling a periodically refreshed counter introduces timing error. Display readings use a rolling second of Metal presentation callbacks including extra note updates. They exclude loading, menus and results. The 28 batches of 300 main frames ending at frame IDs 17,700 through 25,800 each reported 25.00 ms P99 for primary presentation intervals. These intervals exclude extra note frames. Screenshots and UI reads can affect timings. No physical iPhone or manual input latency test was conducted.

## 发布检查 / Release checks

- 对 Mac 渲染单元执行 Clang 静态分析。ThreadSanitizer、AddressSanitizer 和 UBSan 专项覆盖显示时钟、重放缓存及资源交接。热切换、暂停恢复、Metal 合成、版本检查及 Mod 文件列表通过回归。测试覆盖范围内未报告竞态。这些检查不能证明整个程序不存在竞态。
- Mac 以独立测试版完成前台演奏。发布包另行完成编译及签名校验。iOS 与 b6 的渲染资源逐项一致，新增 iPhone 高刷声明。Mac 从 b6 生成差分并验证重建。构建仍有旧版 Metal 接口、系统版本、Catalyst 链接和运行时整数转换的提示。
- Clang analyzed the Mac renderer. Targeted ThreadSanitizer, AddressSanitizer and UBSan runs covered the display clock, replay buffers and resource handoff. Hot switching, suspend/resume, Metal composition, update checks and Mod downloads list tests passed. No race was detected in the exercised paths. These checks cannot establish that the entire program is race-free.
- Mac gameplay testing used an instrumented app. Release builds and signatures were checked separately. iOS renderer assets match b6. The iPhone ProMotion key is enabled in the IPA. The Mac delta was replayed against b6. Existing warnings include legacy Metal APIs, deployment target, Catalyst linkage and integer narrowing in the runtime.
