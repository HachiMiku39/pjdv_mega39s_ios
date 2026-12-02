# PJDV M39 0.2.2 · build 8

2026-12-02 · [English](#english)

在 Mac 上以简体中文运行游戏，同时加载 **MORE MORE JUMP! Module Pack** 和 **X Song Pack**，在启动页选择 **Google Sans**。下图截取自相同角色、相同衣柜位置的两次游戏画面，左侧为旧版，右侧为字体修复候选。复测时保留了旧版字体缓存。

![Mac 衣柜前后对照。上排为花里みのり，下排为日野森雫，左下的方框在右下恢复为「雫」。](images/release-0.2.2/wardrobe-names.png)

- **花里みのり**。修复前名字回退到原版字体，修复后五个字均使用所选字体方案中的 Noto Sans CJK。
- **日野森雫**。修复前显示「日野森□」，修复后完整显示「日野森雫」。
- **愛Dee / 爱Dee**。在同一组 Mod 的选曲页核对了 X Song 的日文、简中双标题和拉丁字母。

该模型包的服装表用英文标识角色，日文与简中字符串表则保存游戏中显示的名字。现在按对应的服装编号和本地化名称匹配所用字形。这组画面对照取自 Mac；iPhone 和 iPad 的衣柜画面仍待真机复核。[升级说明](../README.md#更新到-022)

已用原始 0.2.0 build 1 安装文件实测两份公开更新 ZIP。重建的 Mac App 与发布构建的 2,899 个文件逐个一致，且通过签名校验。重建的未签名 IPA 与参考 IPA 逐字节一致。

## English

We ran the game in Simplified Chinese on a Mac with **MORE MORE JUMP! Module Pack** and **X Song Pack** active and **Google Sans** selected in the launcher. The screenshot above compares the same wardrobe selections before the fix (left) and with the fix (right). The test started with the previous version’s font cache.

- **花里みのり (Hanasato Minori)** previously fell back to the original game font. All five characters now use the bundled Noto Sans CJK face.
- **日野森雫 (Hinomori Shizuku)** previously appeared as 日野森□. The final character 雫 is now legible.
- **愛Dee / 爱Dee** displayed both the Japanese and Simplified Chinese song titles, including the Latin letters, at song select with the same mod combination.

The costume table identifies these characters in English, while the Japanese and Simplified Chinese string tables supply their display names. The font lookup now matches those entries using the costume ID and localized names. The screenshot comparison was performed on Mac. Visual verification of these wardrobe entries on physical iPhones and iPads is pending. [Upgrade instructions](../README.en.md#updating-to-022)

We tested both public update ZIPs with the original 0.2.0 build 1 packages. All 2,899 files in the rebuilt Mac app matched the release build, and its code signature verified. The rebuilt unsigned IPA matched the reference IPA byte for byte.
