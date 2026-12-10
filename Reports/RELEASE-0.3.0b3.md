## 简体中文

**0.3.0b3 修复了 iPhone／iPad 从系统「文件」选取 XCI 或密钥后，资源页可能没有反应的问题。** 选取或取消后即可返回资源页，取消后可以再次选择。密钥在后台读取并验证，格式错误时会显示原因并保留原先可用的密钥。

首次导入请打开 **游戏资源 → 选择／更换 prod.keys**，保存后点 **导入 XCI**。如果文件提供方仍让文件显示为灰色，可在资源页选择对应的「备用：从文件夹选择」入口，授权该文件所在文件夹，再在 App 内点选。也可将两份文件放入「我的 iPad／iPhone → PJDV M39」根目录，点「检测 App 根目录中的 XCI／密钥」。

在 M4 iPad Pro 上，修复候选从空资源目录导入了一份 42.72 GB 的 XCI，97.73 秒完成，识别 1.0.9 和 27 个 DLC。再次选择相同文件时，37.35 秒完成已有资源校验，资源数据写入量为零。重开 App 后进入了游戏标题画面。M1 iPadOS 18 和第三方云盘仍待验证。[完整验证记录](https://github.com/HachiMiku39/pjdv_mega39s_ios/blob/v0.3.0b3/Reports/IOS-IMPORT-20261210.md)

**更新**

iPhone／iPad 下载本次完整未签名 IPA，使用原签名团队及应用标识覆盖安装。Mac 可用完整 DMG 覆盖安装，已安装 0.3.0b2 的 Mac 也可在启动页检查差分更新。

## English

**Version 0.3.0b3 fixes an issue on iPhone and iPad where the resource screen could stop responding after selecting an XCI or key file in Files.** Selecting or cancelling returns control to the resource screen and you can reopen the picker. The app reads and validates keys in the background. An invalid replacement shows an error and preserves the existing keys.

For a first import, open **Game resources**, select **Choose / replace prod.keys**, then **Import XCI**. If your file provider still shows either file in grey, use the corresponding folder option, grant access to its containing folder, and select the file inside the app. You can also put both files directly in **On My iPad/iPhone → PJDV M39** and use the resource screen’s root-folder scan.

On an M4 iPad Pro, the fix imported a 42.72 GB XCI into an empty resource directory in 97.73 seconds and detected version 1.0.9 with 27 DLCs. Selecting the same file again verified the resources in 37.35 seconds with zero resource payload bytes written. After relaunch, the game reached its title screen. The M1 iPad running iPadOS 18 and third-party cloud providers still need confirmation. [Full validation report](https://github.com/HachiMiku39/pjdv_mega39s_ios/blob/v0.3.0b3/Reports/IOS-IMPORT-20261210.md#english)

**Updating**

On iPhone or iPad, sign the full unsigned IPA with your existing team and application identifier and install it over the existing app. On Mac, install from the full DMG or check for a delta update from the 0.3.0b2 launcher.
