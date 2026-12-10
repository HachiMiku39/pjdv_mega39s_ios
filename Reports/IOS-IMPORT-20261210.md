# iOS 文件导入验证 · 2026-12-10

**测试对象**为 0.3.0b3 的导入修复候选。测试时界面仍显示基线版本 0.3.0b2。以下使用实测设备型号、系统版本和应用内计数。

## iPad Pro 11 英寸（M4）· iPadOS 27.2.1

从「游戏资源」打开系统「文件」，在「我的 iPad → PJDV M39」选择本机密钥，资源页确认已保存。随后选取 42,716,664,832 字节的 XCI。本次首次导入从空资源目录开始，已有资源备份留在设备上。

| 操作 | 耗时 | 应用读取字节 | 资源数据写入字节 | 采样内存峰值 |
| --- | ---: | ---: | ---: | ---: |
| 首次导入 | 97.73 秒 | 42,359,651,800 | 41,943,373,493 | 132.3 MiB |
| 再次选择同一 XCI | 37.35 秒 | 41,948,348,101 | 0 | 35.7 MiB |

两次导入均完成。28 个卷的完成标记和前后清单通过比对，覆盖 22,391 个文件的路径、大小和 SHA-256 记录。另外从 21 个卷抽样回读了小文件。App 重启后识别游戏版本 1.0.9 和 27 个 DLC，播放片头并显示标题画面的按键提示。表内读写计数来自导入器，内存值为该轮采样峰值。

## 选择器与导入回归

- A16 iPad 模拟器、iPadOS 27.0。在正常资源页分别打开密钥和 XCI 选择器，点击系统「取消」，确认 App 状态更新，重新打开后点击本地合成文件。密钥保存和 XCI 导入均完成。校验了源文件逐字节一致、日语、零 DLC 和完成标记。[复测方法](../Tests/ImportPicker/README.md)
- 本地合成数据回归覆盖有效密钥、格式错误、无效 UTF-8、超过 1 MiB、保留旧密钥，以及首次导入、断点续导和并发保护。
- 原反馈涉及 M1 iPad Pro 2021、iPadOS 18。该设备和第三方 Files 提供方有待回测。

## English

The candidate used to validate the 0.3.0b3 import fix still displayed the baseline version, 0.3.0b2. On an 11-inch M4 iPad Pro running iPadOS 27.2.1, the system Files picker returned a local key file and the resource screen confirmed it had been saved. A local 42,716,664,832-byte XCI was then selected. The first run used an empty resource directory.

| Operation | Elapsed | Application bytes read | Resource payload bytes written | Peak sampled memory |
| --- | ---: | ---: | ---: | ---: |
| First import | 97.73 s | 42,359,651,800 | 41,943,373,493 | 132.3 MiB |
| Select the same XCI again | 37.35 s | 41,948,348,101 | 0 | 35.7 MiB |

The completion markers for 28 volumes and the manifest records for 22,391 files matched across the two resource sets, including paths, sizes and SHA-256 digests. Small files were also read back from 21 volumes. After restarting, the app detected version 1.0.9 with 27 DLCs and played the opening sequence through to the title prompt. The data counters measure work done by the importer.

On an A16 iPad simulator running iPadOS 27.0, UI tests opened the production picker, cancelled, and selected a file on the next attempt, separately for keys and XCI. Both synthetic inputs remained byte-identical. The completed import reported Japanese, zero DLCs and a valid completion marker. Host regressions also covered malformed and oversized keys, retention of existing keys, resumable imports and concurrent imports. The originally reported M1 iPad on iPadOS 18 and third-party Files providers still need verification. [Simulator test instructions](../Tests/ImportPicker/README.md)
