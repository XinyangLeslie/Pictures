# iOS + 树莓派 BLE 视频流方案（YOLO pothole）

这个仓库现在包含一个最小可行方案：
- iOS 端（SwiftUI）扫描并连接树莓派 BLE 服务。
- 接收树莓派发送的分片 JPEG 帧并实时显示。
- 树莓派端提供 Python 示例脚本，展示如何把 YOLO 标注帧编码后通过 BLE 推送。

## 目录

- `ios/PotholeStreamApp/`：iOS 客户端核心代码（可直接放入 Xcode 项目）。
- `raspberry_pi/stream_ble_server.py`：树莓派端推流协议示例。

## BLE 传输协议（本仓库实现）

每一帧采用如下结构：
1. 4 字节大端 `UInt32`，表示 JPEG 帧长度。
2. 后续为 JPEG 二进制。
3. 按 `MTU_PAYLOAD`（示例 180 字节）切分成多次 Notification 发送。

iOS 端会自动拼包并在凑齐完整帧后解码展示。

## iOS 端接入步骤

1. 在 Xcode 新建 `App`（SwiftUI）项目，例如 `PotholeStreamApp`。
2. 将 `ios/PotholeStreamApp/*.swift` 拖入项目。
3. 在 `Info.plist` 增加蓝牙权限说明：
   - `Privacy - Bluetooth Always Usage Description`
4. 根据树莓派侧真实 UUID，修改 `BluetoothStreamManager.swift` 里的：
   - `streamServiceUUID`
   - `frameCharacteristicUUID`

## 树莓派端接入建议

1. 保留 `encode_frame` + `split_for_ble` 协议不变。
2. 将 `DummyBleNotifier` 替换为 BlueZ GATT Notify 实现。
3. 将 `yolo_annotated_frames()` 替换为真实 YOLO pothole 推理流水线（建议先降分辨率与 FPS）。

## 重要提醒（务实）

BLE 带宽有限，传视频流不是其强项。建议：
- 分辨率控制在 `320x240` 或更低。
- 帧率控制在 `2~5 FPS`。
- JPEG 质量 40~60。

如果你希望更流畅（如 15~30 FPS），推荐架构：
- 视频流走 Wi‑Fi（RTSP/WebRTC/MJPEG）
- BLE 只传控制指令与状态（例如开始/停止检测、报警）。
