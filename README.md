# FaceCapt · 达妮娅

用普通摄像头驱动达妮娅的转头、视线、口型、表情和手臂。识别在本机运行，模型已随包提供，不录音、不上传相机画面。

| 系统 | 下载便携包 | 解压后启动 |
| --- | --- | --- |
| Windows 10 / 11 x64 | [Windows 版](https://github.com/nonAbe1ian/FaceCapt/releases/download/v2.2.0/FaceCapt-2.2.0-Windows-x64.zip) | 选择「全部解压」，保留 Runtime 文件夹，双击 FaceCapt.exe |
| macOS 14 起，Apple 芯片 | [Mac 版](https://github.com/nonAbe1ian/FaceCapt/releases/download/v2.2.0/FaceCapt-2.2.0-macOS-arm64.zip) | 将 FaceCapt.app 拖到「应用程序」后打开 |

[全部版本与校验值](https://github.com/nonAbe1ian/FaceCapt/releases) · [FaceCapt 项目](https://github.com/users/nonAbe1ian/projects/1)

![在动作演示中叠加大笑表情](FaceCapt.png)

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

本仓库用于分发可运行版本。请下载上表中的 ZIP。GitHub 自动生成的 Source code 压缩包只包含此仓库的文件。
