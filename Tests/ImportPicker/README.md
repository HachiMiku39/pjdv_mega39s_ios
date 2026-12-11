# iPad 文件导入回归

只在独立测试 App／设备容器操作；不要用合成密钥覆盖已有游戏 App 的真实导入密钥。

1. 运行 `Tests/ImportVariants/build_fixtures.py` 生成测试夹具。它们不含真实游戏或生产密钥。
2. 使用独立 bundle ID 构建 iPad 测试 App；将生成的 `fixture.keys`、`base-only.xci`，以及两个无效内容的 `.keys`／`.xci` 小文件放入该测试 App 的 Documents。
3. 资源管理 → 选择密钥：文件应可点选，选择器关闭；无效密钥显示具体错误，不应覆盖旧密钥。
4. 首次导入时也可先在系统「文件」选择 XCI。资源页应显示选中的文件名并提示选择 prod.keys。打开密钥选择器后取消一次，确认同一个文件名仍在，再选择有效密钥，观察导入完成。整个过程只选一次 XCI。
5. 在独立容器选择合成 `fixture.keys`，再选择 `base-only.xci`。应生成 `GameResources/game-content.json` 和 `romfs/complete.json`，Title ID 为 `0100F3100DA46000`，语言仅日语，无 DLC。源 XCI 仍在原位，SHA-256 与夹具一致。
6. 再次打开选择器并取消，确认旧资源清单未变。分别检查本机文件、外置盘与第三方 Files 提供方；不能以一个提供方通过代替全部覆盖。

2026-10-23 实测：iPadOS 27.2／iPad (A16) 模拟器，上述本机文件选择、无效密钥、缺失密钥、合成完整导入、取消路径通过；不是游戏运行测试。iPad Pro 2021 M1／iPadOS 18 和其他 Files 提供方仍待回测。真实 40+ GB XCI 本轮未重复导入。

## build13 自动检测与进度

在全新独立模拟器 App 的 Documents 根目录放置生成的虚拟 `fixture.keys` 和合成 XCI，回到启动首页。至少四秒元数据稳定后，应自动打开导入界面，显示完成标记、百分比及累计读写量。校验源 XCI 哈希与原文件一致；关闭／重启后，同一批已完成文件不应再触发自动导入。

通过生成器的 `game_files()` 额外加入 64 MiB 零数据文件可验证传输计数；不是游戏画面或物理 SSD 速度测试。2026-10-23 此流程通过，界面累计写入约 67.1 MB，读取约 71.9 MB（包括元数据与校验）。单元／集成测试还覆盖空闲速率归零、并发计数、续导无新增写入、复制中元数据变化重置等待、忽略子目录与符号链接。

M4 真机使用用户明确授权的真实密钥，验证根目录自动识别／保存；没有把合成密钥存入真机。无效小文件位于专用 PJDV-ImportCheck-b12 子目录，系统选择的格式错误路径通过。M1／iPadOS 18 和真实大包全流程本轮待回测。

M4 build13 的备用入口也已验证：系统选中专用测试文件夹并确认后，App 列出对应的 XCI，选择刻意无效的文件后显示截断错误和统计字段；现有 GameResources 保持可用。

## 系统 Files 选择、取消与重选

将正式工程构建为独立的模拟器应用，设置 `PRODUCT_BUNDLE_IDENTIFIER=com.local.pjdv.pickerqa`、`PJDV_EMBED_KEYS=0`。在使用英文 Files 界面的模拟器上运行以下命令。首次选择从 On My iPad 进入 PJDV M39 下的 Picker QA 文件夹。

```sh
bash Tests/ImportPicker/run-picker-ui.sh "$SIMULATOR_UDID" "$SIMULATOR_APP" "$EXTERNAL_TEST_OUTPUT"
```

测试使用正常启动页和系统文件选择器。对密钥与 XCI 分别点击取消，检查状态提示，然后重新打开并选择本地文件。最后核对原文件内容、游戏标识、日语、零 DLC 和完成标记。结果保存在独立的 `.xcresult` 中。

先选 XCI 的用例使用另一个全新安装的模拟器 App，bundle ID 以 `com.local.pjdv.pickerfresh` 开头，构建时关闭嵌入密钥。使用系统「文件」能浏览到的上述测试文件。运行 PickerQA 时给 xcodebuild 设置环境变量 `TEST_RUNNER_PJDV_FRESH_PICKER_BUNDLE` 为该 App 的 bundle ID，并选择 `PickerQA/PickerLifecycleUITests/testXCIBeforeKeysResumesAfterCancellation`。每次复测使用一个尚未保存密钥的独立测试安装。

同文件夹首次导入用例使用另一份尚未保存密钥的独立安装。设置 `TEST_RUNNER_PJDV_FOLDER_PICKER_BUNDLE` 为该安装的 bundle ID，运行 `testOpenFolderWithXCIAndKeys`。测试在系统「文件」中进入同时包含测试密钥和合成 XCI 的文件夹，点击「打开」，检查导入完成状态。
