# PJDV M39 0.3.0b9 · Ghost Rule / ゴーストルール

[English](#english) · [下载版本 / Release](https://github.com/HachiMiku39/pjdv_mega39s_ios/releases/tag/v0.3.0b9) · [5 秒分段数据 / 5-second samples](GHOST-RULE-STYLES-0.3.0b9.csv)

## 前台全屏演奏

在 Apple M3 Max 上依次测试三种画风，每种一次。全部正常到达结算页，**PERFECT、715 COOL、715 连击、达成率 101.21%、730,510 分**。AutoPlay 使用临时存档。退出后核对了各轮普通存档副本，内容均与起始副本一致。

| 画风 | 上屏 FPS | P95 ms | P99 ms | 最长 ms | 24 至不足 33 ms | ≥33 ms 次数 | 最低 5 秒 FPS |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| MEGA39’s | 59.995 | 16.667 | 16.667 | 25.001 | 7 | 0 | 59.80 |
| Future Tone | 60.000 | 20.833 | 25.000 | 25.000 | 340 | 0 | 60.00 |
| Future Tone HD | 59.995 | 16.672 | 25.000 | 25.006 | 244 | 0 | 59.85 |

三种画风平均帧率接近，均未记录到 33 ms 或更长的上屏间隔。此轮 MEGA39’s 的帧间隔最均匀。HD 结算后，游戏内还分别试选了 MEGA39’s 和 Future Tone，下一次启动的勾选状态随之更新。

60 FPS 的均匀间隔约为 16.67 ms。相邻的短帧和长帧能在平均值里互相抵消，比较节奏稳定性时也要看间隔分布。

### 怎样复测

1. 在启动页的「游戏设置 → 画风」选择模式。使用 1080p 内部渲染和 1080p 输出、原生 60 FPS、SDR、默认服装和立体声。关闭 MetalFX、插帧、谱面高刷、光追与用户 Mod，开启不记录成绩的 AutoPlay。
2. Mac 前台全屏运行，从街机模式选择《ゴーストルール》与当前最高可选难度 EXTREME ★9，点击「リズムゲーム スタート」，直到出现结算画面。EXTRA EXTREME 在当前曲库中不可选。
3. 前两轮在启动页选择画风。Future Tone 结算后，在「输出 → 画风」选择 HD，菜单显示「Future Tone → Future Tone HD」。退出并重开后，启动页仍勾选 HD，未重新选择。HD 轮使用已通过校验的本地 Steam 舞台文件 `stgpv266.farc`，并核对实际读取。前两轮使用原版舞台。每轮使用独立的测试目录，未清空系统 Metal 缓存。

### 两条管线

此前静音后台测试中，开头和约 103 秒处曾出现 50.0 和 58.3 ms 上屏间隔，附近伴有管线创建记录。此次将 `09c25a622024` 与 `2caea6ec7ad6` 所标识的描述符加入 Mac 的只读清单。三轮启动日志均确认预热 **153 条**，演奏期间没有记录到慢管线创建。两次测试的声音、前台状态不同，不能把差异完全归因于预热。

| 画风 | 0–5 s FPS | 最长 ms | 101–106 s FPS | 最长 ms |
| --- | ---: | ---: | ---: | ---: |
| MEGA39’s | 60.00 | 20.834 | 60.00 | 16.667 |
| Future Tone | 60.00 | 25.000 | 60.00 | 25.000 |
| Future Tone HD | 60.00 | 25.000 | 60.00 | 25.000 |

### 采样与限制

| 画风 | 时长 s | 上屏间隔数 | 前台全屏 / 采样 | 音频回调增量 | 非静音块增量 | 峰值 MiB |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| MEGA39’s | 197.5 | 11,849 | 790/790 | 16,000 | 37,152 | 2517 |
| Future Tone | 197.0 | 11,820 | 788/788 | 16,000 | 37,152 | 2415 |
| Future Tone HD | 197.0 | 11,819 | 788/788 | 16,000 | 37,152 | 2399 |

- 使用 b9 的 Mac Catalyst Release 构建对象，额外链接仅供测试的界面操作和窗口记录代码。测试通过启动页、菜单和虚拟按键操作，不预选歌曲或跳关。计时期间没有抓图。
- 从 AutoPlay 首次到末次判定所在的采样区间，边界约 0.5 秒。FPS 为上屏间隔数除以 Metal 实际呈现间隔总秒数。P95、P99 使用原始间隔的最近秩。最低 5 秒均值按约 0.5 秒滑动。CSV 仅列不重叠的完整 5 秒段，整曲表包括末尾余段。
- 约每 0.25 秒检查全屏和窗口激活状态，另用系统前台进程记录交叉核对。CoreAudio 48 kHz 双声道数据取演奏区间首末两次周期日志之差。未录制音频。内存为应用物理内存占用，系统热状态采样正常。
- 已验证各画风往返选择、HD 文件校验、Mod 优先级、着色器输出，并在渲染专项测试中运行 Metal API 验证、TSan、ASan 与 UBSan。专项测试不等于整曲在检测器内运行。数据只代表这一台 Mac、这一首歌和此配置。iOS 只做构建与包检查，没有以此轮数据为移动端评级。

## English

Each style completed one full rhythm run on an Apple M3 Max. All three results showed **PERFECT, 715 COOL, 715 combo, 101.21% and 730,510 points**. AutoPlay used disposable saves. The regular save copies matched their initial contents after exit.

| Style | Presented FPS | P95 ms | P99 ms | Max ms | 24 to <33 ms | ≥33 ms count | Lowest 5 s FPS |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| MEGA39’s | 59.995 | 16.667 | 16.667 | 25.001 | 7 | 0 | 59.80 |
| Future Tone | 60.000 | 20.833 | 25.000 | 25.000 | 340 | 0 | 60.00 |
| Future Tone HD | 59.995 | 16.672 | 25.000 | 25.006 | 244 | 0 | 59.85 |

The mean rates were similar. No presentation interval reached 33 ms. MEGA39’s showed the most even pacing in this run. After HD, both other choices were selected in turn and the pending indicator updated in the game menu.

A steady 60 FPS corresponds to about 16.67 ms per presentation. Short and long intervals can cancel out in the average. The two count columns show less even pacing.

Select **Game Settings → Visual style** in the launcher, enable unranked AutoPlay and start the game. In Arcade mode, choose Ghost Rule, EXTREME ★9, then Rhythm Game Start. This was the highest selectable chart in the installed library. Each run used a fresh test directory, default costume, 1080p internal and output resolution, native 60 FPS, SDR, full screen in the foreground and 48 kHz stereo. MetalFX, frame generation, high refresh notes, ray tracing and user mods were disabled. After the Future Tone results screen, the in-game Output menu showed “Future Tone → Future Tone HD”. HD was still checked after restarting. The test proceeded without selecting it again and confirmed the verified local Steam stage archive was read. The OS Metal cache was retained.

The Mac log confirmed 153 prewarmed pipelines per run. Two descriptors correspond to slow creations near the opening and 103 seconds in an earlier muted background run. No slow pipeline creation was logged during these three performances. The change in test conditions prevents a causal comparison with the earlier run.

| Style | 0–5 s FPS | Max ms | 101–106 s FPS | Max ms |
| --- | ---: | ---: | ---: | ---: |
| MEGA39’s | 60.00 | 20.834 | 60.00 | 16.667 |
| Future Tone | 60.00 | 25.000 | 60.00 | 25.000 |
| Future Tone HD | 60.00 | 25.000 | 60.00 | 25.000 |

| Style | Seconds | Present intervals | Active full-screen samples / total | Audio callback delta | Nonzero block delta | Peak MiB |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| MEGA39’s | 197.5 | 11,849 | 790/790 | 16,000 | 37,152 | 2517 |
| Future Tone | 197.0 | 11,820 | 788/788 | 16,000 | 37,152 | 2415 |
| Future Tone HD | 197.0 | 11,819 | 788/788 | 16,000 | 37,152 | 2399 |

The test linked the b9 Mac Catalyst Release objects with a private driver for menu actions and window monitoring. It navigated the launcher and game menus without direct song selection or scene skips. No captures were taken during measurement. Window state was sampled every 0.25 seconds and cross-checked with the system foreground process. Audio counters span the first and last periodic log entries within play. No audio was recorded.

Measurement includes the half-second buckets containing the first and last AutoPlay judgements. FPS is the number of Metal presentation intervals divided by their combined duration in seconds. Percentiles use nearest rank. The lowest five-second mean slides in half-second steps. The CSV lists complete non-overlapping windows. The overall results include the final partial window. Memory is the process physical footprint. System thermal samples remained nominal.

Separate regression tests covered style switching, stage validation, mod priority and shader output, including targeted Metal API validation, TSan, ASan and UBSan checks. These figures apply only to the tested Mac and chart. The iOS build and packaging were checked separately without a device performance run.
