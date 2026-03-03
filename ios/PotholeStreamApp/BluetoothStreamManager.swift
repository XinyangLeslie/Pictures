import CoreBluetooth
import Foundation
import UIKit

/// BLE payload protocol:
/// - first 4 bytes: big-endian UInt32 frame length
/// - remaining bytes: JPEG frame payload
/// Frames can be split across multiple notifications.
final class BluetoothStreamManager: NSObject, ObservableObject {
    enum StreamState: String {
        case idle = "未连接"
        case scanning = "扫描中"
        case connecting = "连接中"
        case connected = "已连接"
        case streaming = "正在接收视频"
        case failed = "连接失败"
    }

    // Replace with your service/characteristic UUIDs from Raspberry Pi.
    private let streamServiceUUID = CBUUID(string: "A0F1D201-7B06-4F7D-AC4C-7B4E43F20001")
    private let frameCharacteristicUUID = CBUUID(string: "A0F1D202-7B06-4F7D-AC4C-7B4E43F20001")

    @Published var streamState: StreamState = .idle
    @Published var statusMessage: String = "点击开始扫描树莓派"
    @Published var frameImage: UIImage?
    @Published var receivedFrames: Int = 0

    private var centralManager: CBCentralManager?
    private var targetPeripheral: CBPeripheral?
    private var frameCharacteristic: CBCharacteristic?

    private var expectedFrameLength: UInt32?
    private var frameBuffer = Data()

    override init() {
        super.init()
        centralManager = CBCentralManager(delegate: self, queue: DispatchQueue.main)
    }

    func startScan() {
        guard let centralManager else { return }
        guard centralManager.state == .poweredOn else {
            statusMessage = "蓝牙不可用，请在设置里开启蓝牙"
            streamState = .failed
            return
        }

        streamState = .scanning
        statusMessage = "正在搜索树莓派设备..."
        centralManager.scanForPeripherals(withServices: [streamServiceUUID], options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
    }

    func stop() {
        if let targetPeripheral, let frameCharacteristic {
            targetPeripheral.setNotifyValue(false, for: frameCharacteristic)
        }

        if let targetPeripheral {
            centralManager?.cancelPeripheralConnection(targetPeripheral)
        }

        centralManager?.stopScan()
        targetPeripheral = nil
        frameCharacteristic = nil
        streamState = .idle
        statusMessage = "已停止"
        expectedFrameLength = nil
        frameBuffer.removeAll(keepingCapacity: false)
    }

    private func handleIncomingData(_ data: Data) {
        frameBuffer.append(data)

        while true {
            if expectedFrameLength == nil {
                guard frameBuffer.count >= 4 else { return }
                let lengthData = frameBuffer.prefix(4)
                frameBuffer.removeFirst(4)
                expectedFrameLength = lengthData.withUnsafeBytes { ptr in
                    ptr.load(as: UInt32.self).bigEndian
                }
            }

            guard let expectedFrameLength else { return }
            guard frameBuffer.count >= Int(expectedFrameLength) else { return }

            let frameData = frameBuffer.prefix(Int(expectedFrameLength))
            frameBuffer.removeFirst(Int(expectedFrameLength))
            self.expectedFrameLength = nil

            if let image = UIImage(data: frameData) {
                frameImage = image
                receivedFrames += 1
                streamState = .streaming
                statusMessage = "已接收帧数: \(receivedFrames)"
            }
        }
    }
}

extension BluetoothStreamManager: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            statusMessage = "蓝牙已就绪，可开始扫描"
        case .poweredOff:
            streamState = .failed
            statusMessage = "蓝牙已关闭"
        case .unsupported:
            streamState = .failed
            statusMessage = "当前设备不支持 BLE"
        case .unauthorized:
            streamState = .failed
            statusMessage = "缺少蓝牙权限"
        case .resetting:
            streamState = .idle
            statusMessage = "蓝牙重置中"
        case .unknown:
            streamState = .idle
            statusMessage = "蓝牙状态未知"
        @unknown default:
            streamState = .idle
            statusMessage = "未知蓝牙状态"
        }
    }

    func centralManager(_ central: CBCentralManager,
                        didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any],
                        rssi RSSI: NSNumber) {
        central.stopScan()
        targetPeripheral = peripheral
        peripheral.delegate = self
        streamState = .connecting
        statusMessage = "发现设备 \(peripheral.name ?? "RaspberryPi")，连接中..."
        central.connect(peripheral, options: nil)
    }

    func centralManager(_ central: CBCentralManager,
                        didConnect peripheral: CBPeripheral) {
        streamState = .connected
        statusMessage = "已连接，正在发现服务..."
        peripheral.discoverServices([streamServiceUUID])
    }

    func centralManager(_ central: CBCentralManager,
                        didFailToConnect peripheral: CBPeripheral,
                        error: Error?) {
        streamState = .failed
        statusMessage = "连接失败: \(error?.localizedDescription ?? "未知错误")"
    }

    func centralManager(_ central: CBCentralManager,
                        didDisconnectPeripheral peripheral: CBPeripheral,
                        error: Error?) {
        streamState = .idle
        statusMessage = "连接断开"
        frameCharacteristic = nil
    }
}

extension BluetoothStreamManager: CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        if let error {
            streamState = .failed
            statusMessage = "服务发现失败: \(error.localizedDescription)"
            return
        }

        guard let services = peripheral.services else { return }
        for service in services where service.uuid == streamServiceUUID {
            peripheral.discoverCharacteristics([frameCharacteristicUUID], for: service)
        }
    }

    func peripheral(_ peripheral: CBPeripheral,
                    didDiscoverCharacteristicsFor service: CBService,
                    error: Error?) {
        if let error {
            streamState = .failed
            statusMessage = "特征发现失败: \(error.localizedDescription)"
            return
        }

        guard let characteristics = service.characteristics else { return }
        for characteristic in characteristics where characteristic.uuid == frameCharacteristicUUID {
            frameCharacteristic = characteristic
            peripheral.setNotifyValue(true, for: characteristic)
            statusMessage = "已订阅视频流通知"
            streamState = .streaming
        }
    }

    func peripheral(_ peripheral: CBPeripheral,
                    didUpdateValueFor characteristic: CBCharacteristic,
                    error: Error?) {
        if let error {
            statusMessage = "接收数据失败: \(error.localizedDescription)"
            streamState = .failed
            return
        }

        guard characteristic.uuid == frameCharacteristicUUID,
              let data = characteristic.value,
              !data.isEmpty else {
            return
        }

        handleIncomingData(data)
    }
}
