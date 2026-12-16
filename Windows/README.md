# FaceCapt for Windows

[下载已构建的 ZIP](https://github.com/nonAbe1ian/FaceCapt/releases/download/megumi-v1.1.0/FaceCapt-2.3.2-Windows-x64.zip) · [快速使用说明](Guide.txt) · [依赖来源](Notices.md)

目标环境为 Windows 10 22H2 或 Windows 11 x64，支持 WebGL 2 和相机访问。解压完整文件夹后双击 FaceCapt.exe。系统 WebView2 不可用时会尝试用默认浏览器打开本地页面，也可以直接用 Edge 或 Chrome 打开 Runtime/index.html。

## 实现与平台差异

- Win32 主机用 WebView2 将 Runtime 映射到本地虚拟域名。应用不启动 HTTP 服务。角色、模型和 MediaPipe 资源在包内。启动面捕才申请视频权限，识别在 Worker 中执行，同时只处理一帧。停止采集会终止 Worker 并释放相机。主窗口最小化或关闭会同时停止采集和会议输出。浏览器备用模式会在主页面隐藏时停止。
- 使用与 Mac 版相同的 Denia.moc3、两张纹理和 Purism Core。WASM 提供网格和参数访问，由 WebGL 2 使用预乘透明度和模板遮罩绘制。也可读取用户选择的模型文件夹。仅保存本机运行所需的网格、贴图和分组。在 WebView2 内将模型保存在 IndexedDB，与浏览器备用模式的模型库相互独立。表情、演示序列、物理关节及通道表由 Export.swift 从 Swift 版本导出。solver.js 和 motion.js 移植实时解算逻辑，使用 MediaPipe Face Landmarker 与 Hand Landmarker。
- Windows 的「会议」会打开独立角色画面，只接收姿态参数、缩放和本机角色编号。直接共享该画面无需安装 OBS。用作系统摄像头时需在 OBS 中采集窗口并启动 OBS 虚拟摄像头。Mac 的 FaceCaptKit SDK、Metal 渲染器和相机扩展只在 Mac 使用。
- 面捕、手势识别和演示无需联网。Windows 使用本机 WebView2 运行时，保存帧率、镜像、手势和灵敏度偏好。Windows 主程序未作 Authenticode 签名。

## 在 Apple 芯片 Mac 上重新构建

从根目录运行以下命令，需要 Apple Command Line Tools、Python 3.10+、curl 和系统解压工具。首次运行会下载 Zig 0.14.1、WebView2 SDK、MediaPipe Tasks Vision 及两份模型，按 deps.py 里的 SHA-256 校验后缓存于 Build。无全局安装。仅在发行版本号变更时，需同步更新应用信息、Windows 资源版本、说明文件及压缩包名。

```sh
Windows/build.sh
# 同时制作 Mac 便携包时
./build.sh
Tools/Portable/mac.sh
Tools/Portable/checksums.sh
```

Windows/build.sh 生成 Delivery/FaceCapt-2.3.2-Windows-x64.zip。Tools/Portable/mac.sh 使用已签名的 FaceCapt.app 并附带独立的上游扩展，重新解包并验证两个签名和模型。两个平台的[完整源码](https://github.com/nonAbe1ian/FaceCapt/releases/download/megumi-v1.1.0/FaceCapt-2.3.2-Source.zip)随版本一起发布。

## 从发行归档复测

安装 Node、Playwright、Edge 与 ffmpeg 后，在 Mac 上可用已有公开回放模拟摄像头。Windows/test.cjs 默认检查本机 Edge 路径，可通过 EDGE_BIN 改写。该检查覆盖不授权、三个帧率档位、校准、停止和两窗口输出。浏览器测试不覆盖 Win32 主机。

```sh
Tools/get-fixtures.sh
ffmpeg -loglevel error -i Build/ExpressionFixtures/default.wmv -t 18 -vf 'scale=640:480,fps=15' -pix_fmt yuv420p -y Build/Windows/camera.y4m
python3 -m zipfile -e Delivery/FaceCapt-2.3.2-Windows-x64.zip Build/PortableCheck/Windows
node Windows/test.cjs Build/PortableCheck/Windows/FaceCapt/Runtime
node Windows/import-test.cjs Build/PortableCheck/Windows/FaceCapt/Runtime
```

[手动 Windows 启动检查](https://github.com/nonAbe1ian/FaceCapt/actions/workflows/windows.yml)固定到本次发布的 ZIP 哈希。只在隔离的 GitHub Windows 测试机上验证已发布的程序及两个窗口，不访问物理摄像头。每次重打包后，若要检查新的发布文件，需同步更新下载地址和哈希。

运行 `Windows/signals.sh` 可把 FaceCaptKit 和 Windows 实时解算器用同一批合成输入逐帧比较。覆盖 15、20、30 FPS，每档分别启用和停用表情系数，包括镜像、转头、丢帧回正等过程。这里只比较 15 个脸部参数，未测真人识别准确率。
