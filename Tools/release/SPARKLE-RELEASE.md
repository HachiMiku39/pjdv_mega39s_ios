# 发布完整应用与 macOS 差分更新 · Releasing full installers and macOS deltas

## 准备及发布

1. 从同一次 Release 构建准备签名的 Mac Catalyst App 和未签名的 iPhoneOS App。沿用同一应用标识。两个 App 的营销版本及构建号必须相同。每次发布都增加 `CFBundleVersion`，包括营销版本变化时。标签形如 `v0.3.0b2`，其中 b 后的数字等于该构建号。
2. 使用项目固定校验的 Sparkle 2.9.6 发行工具。发布 Mac 的登录钥匙串中需已有项目专用的 `pjdv-m39-release` 签名项。公开仓库只保存 `sparkle-public-key.txt`。首次在某台 Mac 发布时，按系统提示授权签名工具。
3. 执行下方命令。`--previous-dmg` 选择上一公开版本的完整 Mac 安装包，可重复提供多个不同构建号。0.3.0b1 首次迁移时可使用由旧公开更新重建的准确 App 制作的 DMG。私有开发变体即使版本号相同也可能有不同文件。构建输出目录应为尚未存在的路径。
4. 创建 GitHub Release 草稿，上传输出目录中的完整 DMG、完整 IPA、所有 Mac 差分、校验文件和签名后的 appcast.xml。发布草稿后，通过标签下的公开下载链接核验文件与 SHA-256。然后将输出的 appcast.xml **逐字节**复制到主分支的 `Updates/appcast.xml`。远端内容可用同一 SHA-256 校验。编辑、加换行或重新排版均会损坏签名。
5. 旧客户端 0.3.0b1 及更早用本次完整 DMG 覆盖安装一次。从包含 Sparkle 的版本起，更新器会按已安装 App 的构建号选择差分，本地现有 App 内容不匹配时可下载同一版本完整 DMG。用户只需要其已安装 App。iOS/iPadOS 始终下载完整 IPA 并按所用签名方式覆盖安装。

```sh
python3 Tools/release/prepare_release.py \
  --tag v0.3.0b2 \
  --mac-app "/path/to/mac/PJDVM39.app" \
  --ios-app "/path/to/ios/PJDVM39.app" \
  --previous-dmg "/path/to/previous-public-macOS.dmg" \
  --sparkle-dir "/path/to/Sparkle-2.9.6" \
  --output "/path/to/releases/0.3.0b2"
```

## Maintainer workflow

1. Prepare the signed Mac Catalyst release app and unsigned iPhoneOS release app. Use the same bundle identifier, marketing version and integer build number for both. Increase `CFBundleVersion` across **all** releases, including marketing version changes. The beta suffix of a tag such as `v0.3.0b2` equals its build number.
2. Run the command above with the pinned Sparkle 2.9.6 tools and the existing `pjdv-m39-release` item in the signing Mac's login Keychain. The repository stores only the public signing key. Supply the exact previously published Mac installer. Repeat `--previous-dmg` for additional distinct supported source builds.
3. The command audits input files, checks the target platform and updater settings, verifies the DMG and IPA contents, applies each delta to its reference app, and checks the reconstructed bundle and code signature. It signs and verifies each Mac download and the feed. The new output directory appears once all checks pass.
4. Upload all output assets to the tagged GitHub Release. After publication, download and verify the public files against `SHA256SUMS.txt`. Only then copy the exact signed bytes of `appcast.xml` to `main/Updates/appcast.xml`. Publish a higher build to correct a faulty release.
5. Mac builds through 0.3.0b1 need a one-time full DMG install to acquire the updater. Sparkle-equipped Macs use the installed app as their delta source and can fall back to the full DMG. iOS and iPadOS receive a full IPA to re-sign and reinstall.

The installations contain the application. Players' XCI files, extracted GameResources, keys and saves stay separate. Keep the private update signing key and personal provisioning files outside distribution assets.

[Sparkle delta updates](https://sparkle-project.org/documentation/delta-updates/) · [Publishing signed updates](https://sparkle-project.org/documentation/publishing/)

## 安装回归 / Installation regression

在已登录的 Mac 桌面会话运行下列命令，验证差分安装、损坏后的完整包回退、重启与存档保留。两次安装都使用独立测试 App、临时签名密钥和本机更新源。Run the following from a logged-in Mac desktop session to exercise both update paths in an isolated test app with a temporary signing key and loopback feed.

```sh
python3 Scripts/test-mac-update-install.py --archive /path/to/Sparkle-2.9.6.tar.xz
```
