# FaceCapt 2.3 测试说明

## Live2D 导入

请先运行 ./build.sh 和 ./Windows/build.sh。运行 ./Tools/test-import.sh 可检查 Metal 的绘制、复制、参数变动和异常引用。可在命令后追加其他模型的 .model3.json 路径。Windows 导入测试详见[构建文档](../Windows/README.md)。在第二个参数传入模型目录，可检查额外角色的参数绑定、重载和会议输出同步。测试不会启用摄像头。

下列 JSON 资料为 2.2 系列的基准记录，保留用于回归比较。

## 表情跟随

面捕回放 `Review/LiveExpressions.mp4`使用 [OpenFace 的 default.wmv](https://github.com/TadasBaltrusaitis/OpenFace/tree/master/samples)。每帧经 Vision 定位、Core ML 推理、个人校准与实时求解器生成模型参数，按 15 FPS 依次渲染，未套表情预设。回放无原视频、原音频或真人脸部。对照图 `Review/LiveExpressions.png` 的第一排对应从零计数的 156、187、51、261 帧。下两排来自合成输入，单独测试撇嘴、皱眉、眉头内侧上提、单侧嘴角、圆唇、抬眉张口、单眼与双眼闭合。

[视频输入报告](../Review/ExpressionTracking.json)包含三段公开测试输入。按 640 × 480、15 FPS 解码，共 798 帧，均检测到人脸。这个数量衡量检出情况，不能当作表情准确率。下表的观察区间在程序内固定，编号从零开始，嘴角范围为 −1 到 +1。它们是对这批样本的回归检查，不能代替用个人摄像头测试。

| 样本 | 观察窗口 | 结果 |
| --- | --- | --- |
| default.wmv | 36–55，闭嘴笑 | 嘴角上扬中位数约 0.68 |
| default.wmv | 144–159，放松 | 嘴角变化为 0 |
| default.wmv | 160–217，嘴唇开合 | 张口最大约 0.20，嘴角没有正向抬升 |
| default.wmv | 231–272，张嘴笑 | 嘴角上扬中位数约 1.00 |
| changeLighting.wmv | 13–87，照明变化 | 嘴角偏移绝对值低于 0.08 |
| 2015-10-15-15-14.avi | 190–333，转头和俯仰 | 嘴角偏移绝对值低于 0.07 |

[动作控制报告](../Review/ExpressionControls.json)使用 [FaceSignals.swift](FaceSignals.swift) 构造 478 点运动轨迹。在 15、20、30 FPS 下分别带和不带 52 项系数，覆盖 12 种动作，还测试原生上扬嘴角、镜像、重新校准、眨眼干扰、纯转头、丢帧和回正。各模式通过不意味着每种真人动作都能识别。额外用 [Icerko（Lýdia）的七表情图](https://commons.wikimedia.org/wiki/File:Universal_emotions7.JPG)（CC BY 3.0）和 [Kuiperbharat 的九格图](https://commons.wikimedia.org/wiki/File:Human_Expressions.jpg)（CC BY-SA 4.0）检查 16 个面板的关键点和系数变化。这两组图片没有同一姿态的中性标定，仅检查信号范围。

## 画面、手臂与会议

- [手部输入](../Review/Hands.json)将 [MediaPipe 测试素材](https://github.com/google-ai-edge/mediapipe/tree/master/mediapipe/tasks/testdata/vision)组成动态离线序列。每种格式 204 帧，覆盖 420v、420f、BGRA。验证画面镜像、21 个手部点、单臂锁定、手势保持、放下、关闭识别和交叉手臂误触。该组共 612 帧，不能代表所有肤色、光照和遮挡场景。
- [切换和绑定](../Review/Controls.json)覆盖 11 个样本与 300 次打断表情渐变。单手、双手测试中包含立绘手型，具体列表见 [Controls.swift](Controls.swift)。[肘部检查](../Review/ArmMotion.json)对每侧扫过 289 个位置，最大关节偏差约 0.83 像素，另一侧袖子无位移。它测量的是网格连接，不衡量解剖精度。
- [几何检查](../Review/Geometry.json)在 360 帧演示与 512 个附加姿势下检查反折。[脸部标记](../Review/Shape.json)扫描 1181 个姿势。[物理报告](../Review/Physics.json)比较 15、20、30 FPS 与高频积分的差异。中间帧 `Review/Inbetweens.png`及[覆盖率](../Review/Frames.json)在脸部和躯干的内部采样，不覆盖全部轮廓。
- [渲染计时](../Review/Rendering.json)只包括绘图。M2 上的 1280 × 1400 离屏 GPU 平均耗时约 0.35 毫秒，未计摄像头、推理、合成、窗口显示和会议客户端。应用窗口及手势、表情面板图来自离屏 AppKit 测试。
- [虚拟设备报告](../Review/Meeting.json)区分本次写入和先前回读。在 macOS 26.7.3 上，2.2 验证四张完全不透明的 1280 × 720 纹理并向空闲的 VirtualCamera4Mac 写入 101 帧，静止时重复 5 次，停止后不再写入。重编译的独立接收端没有现成相机授权，已跳过回读。相同传输路径在 2.1 的独立 AVFoundation 接收测试中读到 142 帧、匹配四个姿势。未进入真人会议。

## 本机复现

仓库只收录 JSON 测试记录。下列命令可在本地生成图层、对照图和视频。手部样本测试、图层检查和开发资料打包需要先重建图层。

构建与控制测试使用 Apple Command Line Tools。公开样本仅用于本机开发，应用和发布包不含样本。下列命令从项目根目录运行。下载脚本仅从指定公开来源获取样本并核验 SHA-256。已有样本时可改用 `Tools/get-fixtures.sh --check`。视频相关步骤需要 ffmpeg。macOS 可能要求允许本机图形或模型运行。

```sh
./build.sh
Tools/make-model.sh --layers
Tools/expressions.sh
Tools/get-fixtures.sh
Tools/face-stream.sh --run
Tools/hand-test.sh --run
Tools/test-client.sh
Build/Controls
Build/VerifyCurrent
Build/WindowCheck FaceCapt.app/Contents/Resources
Tools/shape.sh
swiftc -O -assert-config Debug -module-cache-path Build/SwiftCache Sources/*.swift Tests/Physics.swift -o Build/Physics
Build/Physics
Tools/continuity.sh
Build/Continuity
Tools/inspect-render.sh
Build/InspectRender
Tools/proofs.sh --upper --moods --gestures --elbows --compare --turn --sweep --stress --tracking
Tools/boards.sh
Tools/film.sh --tracking
Build/Film "$(command -v ffmpeg)" --moods
Build/Film "$(command -v ffmpeg)" --arms
Build/Film "$(command -v ffmpeg)"
Tools/meeting-test.sh
Build/MeetingCheck
```

默认会议测试只渲染离屏纹理。需要确认虚拟设备空闲后，才使用 `Build/MeetingCheck --send` 进行本机写入。需要独立回读时可运行 `Tools/meeting-test.sh --probe` 后打开生成的测试程序。它只会连接名称和 UID 均匹配的虚拟设备，系统可能单独请求相机授权。

安装 psd-tools 后可用 `python3 Tests/validate_asset.py` 检查 PSD、PNG、模型和表情文件的对应关系。运行 `Tools/release.sh` 会组装当前发布包、解压、核验签名和模型一致性，并链接 SDK 示例。运行时无需执行这些开发工具。

## 藤岛慈 · 上下跟随与回弹

使用合成的 478 点数据检查抬升、回落、丢失追踪、重新校准、镜像和俯仰。第二条命令生成同时供 Windows 测试读取的轨迹。先构建 Windows 播放器以生成配置表。

~~~sh
swiftc -O -whole-module-optimization -module-cache-path Build/SwiftCache Sources/*.swift Sources/Capture/{FaceFrame,Measurements,Solver}.swift Tests/{FaceSignals,VerticalFollow}.swift -o Build/TestHeight
Build/TestHeight Build/Height.json
node Windows/vertical-test.cjs Build/Windows/config.json Build/Height.json
~~~
