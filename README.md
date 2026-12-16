# FaceCapt · 达妮娅

用普通摄像头驱动达妮娅或导入的 Live2D 角色，转头、眨眼和口型随你变化。识别在本机运行，模型已随包提供，不录音、不上传相机画面。

| 系统 | 下载便携包 | 解压后启动 |
| --- | --- | --- |
| Windows 10 / 11 x64 | [Windows 版](https://github.com/nonAbe1ian/FaceCapt/releases/download/megumi-v1.1.0/FaceCapt-2.3.2-Windows-x64.zip) | 选择「全部解压」，保留 Runtime 文件夹，双击 FaceCapt.exe |
| macOS 14 起，Apple 芯片 | [Mac 版](https://github.com/nonAbe1ian/FaceCapt/releases/download/megumi-v1.1.0/FaceCapt-2.3.2-macOS-arm64.zip) | 将 FaceCapt.app 拖到「应用程序」后打开 |

[下载 2.3.2 完整源码](https://github.com/nonAbe1ian/FaceCapt/releases/download/megumi-v1.1.0/FaceCapt-2.3.2-Source.zip) · [从源码构建](#从源码构建) · [全部版本与校验值](https://github.com/nonAbe1ian/FaceCapt/releases) · [FaceCapt 项目](https://github.com/users/nonAbe1ian/projects/1)

![模型导入入口和内置角色](FaceCapt.png)

## 可选模型 · 藤岛慈「苏打电波」

[下载模型 1.1.0](https://github.com/nonAbe1ian/FaceCapt/releases/download/megumi-v1.1.0/MegumiIris-Live2D.zip) · [12 秒分层演示](https://github.com/nonAbe1ian/FaceCapt/releases/download/megumi-v1.1.0/MegumiIris-Layers.mp4) · [16 秒动作演示](https://github.com/nonAbe1ian/FaceCapt/releases/download/megumi-v1.1.0/MegumiIris-Demo.mp4) · [105 层 PSD 与建模源码](https://github.com/nonAbe1ian/FaceCapt/releases/download/megumi-v1.1.0/MegumiIris-Editable.zip) · [版本与校验值](https://github.com/nonAbe1ian/FaceCapt/releases/tag/megumi-v1.1.0)

莲之空女学院学园偶像俱乐部藤岛慈的非官方同人模型。虹膜参考[官方角色页](https://www.lovelive-anime.jp/hasunosora/103-105/member/06/)的蓝紫与浅紫配色。默认闭口浅笑，上眼睑弧线更圆，眼尾稍稍下移。

1.1.0 把刘海、贴脸卷发、耳侧碎发和长鬓发分成 17 束。抬身时发尾和肩上的双层荷叶边会稍晚跟上，停下后轻轻回弹。双手始终握着手柄。浮游猫会跟着眨眼、动耳朵、抬爪和摆尾。

解压模型包，在「模型 → 导入 Live2D 模型文件夹」中选择 `MegumiIris`。在 FaceCapt 2.3.2 中保持平常的坐姿完成校准。稍微坐高或坐低，头、肩和手柄会一起升降。换坐姿后可以重新校准。按 ⌘D（Windows 按 Ctrl+D）试动作，无需打开摄像头。

<details>
<summary>查看藤岛慈的发束拆分与表情</summary>

![实际模型的全身、面部与 17 束前发](MegumiIris-Layers.png)

![藤岛慈与浮游猫的默认表情和六个动作示例](MegumiIris.png)

</details>

## 可选模型 · 莫宁「星轨针织」

[下载模型包](https://github.com/nonAbe1ian/FaceCapt/releases/download/mornye-v1.0.0/Mornye-Live2D.zip) · [12 秒动作演示](https://github.com/nonAbe1ian/FaceCapt/releases/download/mornye-v1.0.0/Mornye-Demo.mp4) · [90 层 PSD 与建模源码](https://github.com/nonAbe1ian/FaceCapt/releases/download/mornye-v1.0.0/Mornye-Editable.zip) · [版本与校验值](https://github.com/nonAbe1ian/FaceCapt/releases/tag/mornye-v1.0.0)

《鸣潮》莫宁的非官方常服二创，支持转头、眨眼、口型、手势与后发摆动。解压模型包，在「模型 → 导入 Live2D 模型文件夹」中选择 `Mornye` 即可。达妮娅仍是内置角色，可随时切换。

<details>
<summary>查看莫宁的常服和手势预览</summary>

![莫宁的正面、比耶、指尖心、比心、挥手与转脸](Mornye.png)

</details>

## 导入 Live2D 模型

1. 解压可信来源的模型包，保留 `.model3.json`、它引用的 `.moc3` 和所有 PNG 贴图的相对目录。无需把文件放进 FaceCapt 安装目录。
2. 在顶部选择「模型 → 导入 Live2D 模型文件夹」。Mac 可按 ⌘O，Windows 可按 Ctrl+O 打开模型菜单。如果文件夹内有多个模型，请选中要使用的清单。
3. 点「动作演示」检查转头、眼睛与口型，再点「启动面捕」。导入的数据仅保存在本机，重启会恢复上次角色。可以在「模型」里切回达妮娅，或移除自定义模型的本机副本。移除副本不会影响原始文件夹。

两端按 [Cubism 标准参数](https://docs.live2d.com/en/cubism-editor-manual/standard-parameter-list/) 自动适配头部、视线、眉眼、嘴型和身体转动，也会读取 EyeBlink 和 LipSync 组。没有匹配的通道保留模型默认值。面捕可用范围取决于角色绑定。内置手势和发丝摆动需要对应的参数。

支持常见 [Cubism 运行时模型](https://docs.live2d.com/en/cubism-sdk-manual/model/)，最多 16 张 PNG，每张最大 8192 × 8192，合计不超过 100,663,296 像素。支持普通、加色和正片叠底混合，以及多重和反向裁剪。暂不读取旧版 `.moc`、编辑工程 `.cmo3`、自带动作、表情和物理脚本，也不支持需要离屏合成或新版高级混合模式的效果。请使用同一目录或其子目录内的相对引用。

## 第一次使用

1. 点「动作演示」或按 Ctrl+D 先试画面，不需要开摄像头。Mac 上用 ⌘D。
2. 点「启动面捕」，允许相机访问。自然平视、轻合嘴唇约一秒，等到显示「追踪中」。开始时在说话的话，放松后点「重新校准」。
3. 点「表情」试九种预设。用「手势」试比耶、指尖心、张掌和双手比心。画面卡顿时可改选「省电 15」，按需关闭自动手势识别。

## 会议

- Windows 点「会议 → 打开会议画面」，在会议软件里共享独立角色窗口。需要作为摄像头设备时，可另装 OBS Studio，采集该窗口、开启虚拟摄像头，再选择 OBS Virtual Camera。
- Mac 版包内有可选的 VirtualCamera4Mac。启用相机扩展后，在 FaceCapt 中点「虚拟摄像头 → 开始输出」，再到会议软件中选择 VirtualCamera4Mac。

面捕本身不需要安装虚拟摄像头。开会时请保持主窗口展开，最小化会停止采集和输出。

## 启动说明

Windows 需要支持 WebGL 2 的图形环境。启动程序使用系统 WebView2，也可用 Edge 或 Chrome 打开 Runtime/index.html。Windows 版未签名，Mac 主程序使用本地临时签名，未做 Apple 公证。首次打开时系统可能提示确认来源。

## 从源码构建

两端都在 **Apple 芯片 Mac** 上构建。运行环境见上方下载表。如需编译 2.3.2，请下载本页配套源码 ZIP 并解压。也可以用 Git 获取主分支最新代码。

```sh
git clone https://github.com/nonAbe1ian/FaceCapt.git
cd FaceCapt
```

| 目标 | 从仓库根目录执行 | 产物 |
| --- | --- | --- |
| macOS 14+ | `./build.sh` | `FaceCapt.app`，内含 FaceCaptKit.framework |
| Windows x64 | `./Windows/build.sh` | `Delivery/FaceCapt-2.3.2-Windows-x64.zip` |
| macOS 便携包 | 编译 Mac 版后运行 `./Tools/Portable/mac.sh` | `Delivery/FaceCapt-2.3.2-macOS-arm64.zip` |

Mac 版需要 Apple Command Line Tools，已附 Core ML 模型，可离线编译。Windows 版还需要 Python 3.10+，首次交叉编译会下载并校验 Zig、WebView2 SDK、MediaPipe 和识别模型。Mac 便携包脚本会下载并校验可选的虚拟摄像头组件。两个压缩包都生成后可运行 `./Tools/Portable/checksums.sh`。

运行 `./Tools/test-import.sh` 可检查导入、绘制和恢复。可在命令后附加其他模型的 `.model3.json` 路径。外部测试模型不随仓库发布。

## 代码导览

- [macOS 程序入口](Sources/App/main.swift) · [摄像头与表情解算](Sources/Capture) · [Metal 渲染](Sources/Renderer) · [FaceCaptKit](Sources/Kit) · [SDK 示例](Samples)
- [Windows 构建与测试](Windows/README.md) · [Win32 窗口](Windows/host/FaceCapt.c) · [WebGL 界面和追踪](Windows/ui) · [WebAssembly 接口](Windows/rig.c)
- [动作和表情参数](Sources)由两端共用。[Windows 导出器](Windows/Export.swift)生成参数表、物理配置和演示帧。两端使用同一套[角色模型](Model/Denia)。
- [测试与复现](Tests/README.md) · [Windows 2.3.0 旧版启动测试](.github/workflows/windows.yml) · [第三方组件](ThirdParty) · [Windows 依赖说明](Windows/Notices.md)

### 重制角色模型

正常编译直接使用仓库中的模型。需要修改网格时，运行 `./Tools/make-model.sh --layers`，从 [8 张处理后的图像](Artwork)生成 `Editable/Denia.psd`、90 个透明图层和 `layers.json`。该命令也会重建 `Model/Denia`，请先保存自己的改动。将修改后的同名 PNG 放进 `MyLayers`，再运行 `./Tools/make-model.sh --edits MyLayers --layers EditedStack`，最后重新构建应用。

[模型制作工具](Tools/Artist)包含分层、网格、表情和物理导出代码。原始草图和未处理的绘图素材未随源码发布，只有可选的去噪预处理脚本需要这些输入。运行、编译和重建角色均可使用仓库中的资源。
