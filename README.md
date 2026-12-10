# iPhone《实况导入》原生接收 App — 免 Mac 云端编译与 Windows 安装指南

本目录是一个零第三方依赖的纯原生 SwiftUI + PhotoKit iPhone 接收器，配合电脑端「小红书 AI 商拍实况工作台」的 **☁️ 原生 App 扫码领（支持 Cloudflare 临时通道 & 同 Wi-Fi 直传）** 使用：
- 底层调用苹果官方 `PHAssetCreationRequest`（`.photo` + `.pairedVideo`）将 `.JPG` 与 `.MOV` **原始字节无损写入系统相册**；
- **100% 保留 `Apple iPhone 16 Pro` 相机型号、镜头型号、光圈快门、模拟拍摄时间与标准 `IMG_XXXX` 文件名**。

---

## 第一步：用 GitHub 免费云端编译出 `.ipa` 安装包（只需操作 1 次，无需 Mac）

1. 登录你的 [GitHub](https://github.com)，点击右上角 **`+` → `New repository`**：
   - 仓库名随便填（例如 `live-photo-inbox`）；
   - 选择 **`Private`（私有仓库，完全免费）** → 点击 **`Create repository`**。
2. 把当前文件夹 `ios-inbox-app` 里的所有文件上传上去（任选下面一种方式）：
   - **网页拖拽上传（最简单）**：在新仓库页面点 `uploading an existing file`，把本文件夹里的 `.github`、`MobileInbox.xcodeproj`、`Info.plist`、`InboxApp.swift`、`InboxStore.swift` 一起拖进网页 → 点底部绿色 **`Commit changes`**。
   - **或命令行推送**：在本目录打开终端依次执行 `git init` → `git add .` → `git commit -m "init"` → `git remote add origin <你的仓库地址>` → `git push -u origin main`。
3. 点仓库顶部的 **`Actions`** 标签页：
   - 你会看到 **`Build Unsigned iOS IPA (For Sideloadly)`** 正在自动运行（黄色圆圈转约 1~2 分钟变绿色 `✓`）；
   - 点进去，拉到页面最底部的 **`Artifacts`**，点击下载 **`LivePhotoInbox-IPA`**，解压得到 **`LivePhotoInbox.ipa`**！

---

## 第二步：在 Windows 电脑用 Sideloadly 装进 iPhone（约 2 分钟）

1. 在电脑安装并打开官方免费的 **[Sideloadly](https://sideloadly.io/)**（若电脑未装过非微软商店版 iTunes / iCloud，按 Sideloadly 官网提示装一下驱动包）。
2. 用数据线将 iPhone 连上电脑（手机上点「信任此电脑」）：
   - iOS 16 / 17 / 18 首次侧载需在手机 **「设置 → 隐私与安全性 → 开发者模式」** 打开开关并重启一次；
   - 安装完成后在 **「设置 → 通用 → VPN 与设备管理」** 里点你的 Apple ID → 点 **「信任」**。
3. 在 Sideloadly 界面：
   - 把刚下载的 **`LivePhotoInbox.ipa`** 拖到左上角 IPA 图标框里；
   - 在 `Apple ID` 栏填入你自己的 Apple ID 邮箱，点击 **`Start`**（首次输入密码及手机验证码签名）；
   - 进度条走完显示 `Done.`，手机桌面上就会出现 **《实况导入》** App！
   - *(注：免费 Apple ID 每 7 天重签一次；Sideloadly 默认支持勾选 Wi-Fi 自动后台续签，或 7 天后插线点一下 Start 即可，App 里已保存进系统相册的实况照片永久有效，不会随重签消失！)*

---

## 第三步：日常扫码无损接收实况图

1. 在电脑工作台生成实况图后，点击 **「☁️ 原生App扫码领（100% 保相机/镜头信息）」**（支持勾选 **Cloudflare 临时公网通道** 用手机 4G/5G 跨网扫，或不勾选走同 Wi-Fi 秒传）。
2. 打开 iPhone 上的 **《实况导入》** App → 点击 **「扫描电脑二维码」** 对准屏幕一扫：
   - App 会自动高速拉取 `.JPG + .MOV` 原文件并自动配对存入系统相册；
   - 打开 iPhone「照片」App 查看：左上角带原生 **`LIVE` 实况** 角标，上滑即可看到完整的 **`Apple iPhone 16 Pro`、主摄像头 `24 mm ƒ1.78`、拍摄时间与 `IMG_XXXX` 文件名**！
