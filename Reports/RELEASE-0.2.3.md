# PJDV M39 0.2.3 · build 9

2026-12-08 · [English](#english)

## 画质与帧率

iPhone／iPad 提供原分辨率、内部 720p；Mac 另提供内部 1080p。游戏内容最高输出 1080p。Mac 窗口的 720p、1080p、1440p、2160p、匹配屏幕五档独立生效，受当前显示器工作区限制。MetalFX、PV 插帧及音符与界面 120 Hz 均放在「实验功能」，由玩家开启。

M3 Max 接 120 Hz 显示器，在《ゴーストルール》EXTREME 的同一段约 84 秒谱面做了对照。1080p 下人物和舞台的颜色、深度附件及实际视口都达到了 1920×1080。眼睛、发梢和衣领边缘更清楚。两张图取自同一镜头的相近时刻。

| 内部 3D 分辨率 | 舞台实际 FPS | 开启音符高刷后的屏幕 FPS |
|---|---:|---:|
| 1280×720 | 59.84 | 111.27 |
| 1920×1080 | 59.69 | 111.14 |

[人物局部](0.2.3/character-720-vs-1080.png) · [舞台远景](0.2.3/corridor-720-vs-1080.png)

高刷实验在两张原始画面之间绘制移动音符、阴影和固定靶出现时的光圈，输入、判定、连击和成绩仍由原游戏处理。默认关闭，需要支持 120 Hz 的实际屏幕及 SDR。在 720p 的 197.48 秒判定区间，M3 Max 舞台平均 59.87 FPS，屏幕平均 111.66 FPS；一段连续 8.02 秒的密集谱面测得 119.63 FPS。稀疏段会减少额外绘制。有一次实际显示间隔达到 108.33 毫秒，对应帧首次创建两条 Metal 渲染管线和两个着色器库。Mac 和 iPad 的测试成绩均使用独立 AutoPlay 存档。

M4 iPad Pro 的简体中文曲库也已在真机核对。10.89 秒内，系统实际呈现 654 张原画、306 张额外音符画面，合计 88.05 FPS，305 对同源画面的间隔中位数为 8.33 毫秒。

## 安装

两个公开 ZIP 分别从玩家已有的 0.2.0 build 1 原始 IPA 或 DMG 生成新版。本次离线补丁沿用原始 build 1 的四个着色器文件；本地从自有游戏资源重新构建的版本另有格栅透明材质修正，因此部分场景的铁网细节可能不同。[使用方法](../README.md)

## English

On iPhone and iPad, choose the original scene resolution or internal 720p. Macs also offer internal 1080p. Game output tops out at 1080p. The five independent Mac window sizes are 720p, 1080p, 1440p, 2160p and Match Display, limited by the available desktop. MetalFX, PV interpolation and high-refresh notes are opt-in settings under Experiments.

On an M3 Max driving a 120 Hz display, the 84-second Ghost Rule EXTREME comparison above used the same chart segment at both resolutions. The character and stage color and depth targets and viewports measured 1920×1080 in the higher setting. The full-screen and cropped comparisons use nearby frames from the same shot. [Character comparison](0.2.3/character-720-vs-1080.png) · [Stage comparison](0.2.3/corridor-720-vs-1080.png)

High-refresh mode draws moving notes, their shadows and the target-appearance ring between original frames. The game retains control over input, judgment and scoring. The experiment requires a 120 Hz-capable display and SDR. At 720p over the 197.48-second judgment interval, the M3 Max produced 59.87 stage FPS and displayed 111.66 FPS on average. A dense 8.02-second sample reached 119.63 FPS. Sparse passages require fewer extra frames. The longest display interval, 108.33 ms, coincided with first-use creation of two graphics pipelines and two shader libraries. The tests used disposable AutoPlay saves.

On an M4 iPad Pro using Simplified Chinese resources, a 10.89-second sample produced 654 native and 306 extra note frames, or 88.05 FPS actually displayed. The median gap across 305 paired frames was 8.33 ms.

The public updates take your original 0.2.0 build 1 IPA or DMG as input. They retain four shader files from build 1. A local rebuild from the player's own game data includes an additional transparency fix for metal grilles, so their appearance can differ. [Update instructions](../README.en.md)
