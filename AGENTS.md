# 项目协作约定

## 打包规则（用户于 2026-10-21 更新）

- 后续仅生成不含游戏资源的精简安装包，不再自动制作 40+ GB 的全量 ZIP、IPA 或 DMG。
- 仅当用户重新明确要求时才生成全量包；历史全量包是否删除另按用户指示处理。
- 公开包不得包含 XCI、提取后的 GameResources、prod.keys、个人存档或本机开发签名配置。
- 项目与构建输出保存在外置 SSD。不得删除或改动无关 exFAT 文件及原始 XCI。

- 每次 GitHub Release 提供完整的宿主 DMG、未签名 IPA 和校验清单；Mac 另发从已安装版本更新的签名差分。iOS 用完整 IPA 覆盖安装。签名更新源在发布文件通过验证后推送。具体步骤见 `Tools/release/SPARKLE-RELEASE.md`。
