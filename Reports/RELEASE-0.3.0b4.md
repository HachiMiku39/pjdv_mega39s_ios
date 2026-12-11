## 0.3.0b4 · 从同一文件夹导入 XCI 和密钥

在 iPhone 或 iPad 上，如果 XCI 和 `prod.keys` 放在一起，进入 **游戏资源 → 从同一文件夹导入 XCI 和密钥**，进入它们所在的文件夹，点右上角 **打开**。首次导入时，只有一份 XCI 和一份密钥的文件夹可直接开始导入。已有密钥会优先使用。多个 XCI 会在 PJDV 中列出供选择。

两份文件分开存放时，用 **导入 XCI** 和 **选择／更换 prod.keys** 分别选择文件。先选 XCI 也可以，取消一次密钥选择后，资源页仍会显示已选 XCI 的文件名。

M4 iPad Pro（iPadOS 27.2.1）在系统「文件」里打开含有真实 42.72 GB XCI 的文件夹后，资源页显示校验进度并达到 100%。此次设备已有游戏数据，38 秒内累计读取 41.95 GB，资源写入量为零。独立模拟器安装使用合成 XCI 和测试密钥，验证了首次从文件夹导入。早期反馈所用的 M1 iPad／iPadOS 18 仍需同环境验证。

iOS／iPadOS 请下载未签名 IPA，并按现有签名方式覆盖安装。Mac 使用完整 DMG，已安装 b3 的 Mac 也可从启动页接收差分更新。

## 0.3.0b4 · Import an XCI and keys from one folder

On iPhone or iPad, open **Game resources → Import XCI and keys from one folder**, go into the folder containing your files, then tap **Open** in the top right. On first import, a folder with one XCI and one key file starts importing immediately. An existing saved key file takes priority. When the folder contains multiple XCIs, PJDV asks you to pick one.

If the files are in different locations, select them separately with **Import XCI** and **Choose / replace prod.keys**. You can select the XCI first and cancel and reopen the key picker. The resource screen keeps the selected XCI until you supply the keys.

On an M4 iPad Pro running iPadOS 27.2.1, opening the folder that contained a real 42.72 GB XCI from Files advanced the resource screen to 100%. Existing game data was verified in 38 seconds with 41.95 GB read and zero resource payload bytes written. A separate fresh simulator installation completed its first folder import with synthetic fixtures. Confirmation on the M1 iPad running iPadOS 18 is still pending.

Install the unsigned IPA using your existing iOS signing method, or install the full macOS DMG. Macs running b3 can also apply the delta update from the launcher.
