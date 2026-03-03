import SwiftUI

struct ContentView: View {
    @StateObject private var streamManager = BluetoothStreamManager()

    var body: some View {
        VStack(spacing: 20) {
            Text("Pothole BLE Stream")
                .font(.title2)
                .bold()

            Text("状态：\(streamManager.streamState.rawValue)")
                .font(.headline)

            Text(streamManager.statusMessage)
                .font(.subheadline)
                .foregroundStyle(.secondary)

            Group {
                if let image = streamManager.frameImage {
                    Image(uiImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(maxHeight: 300)
                        .cornerRadius(10)
                        .overlay(alignment: .topTrailing) {
                            Text("Frames: \(streamManager.receivedFrames)")
                                .font(.caption)
                                .padding(6)
                                .background(.black.opacity(0.7))
                                .foregroundStyle(.white)
                                .clipShape(Capsule())
                                .padding(8)
                        }
                } else {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color.gray.opacity(0.15))
                        .frame(maxWidth: .infinity, maxHeight: 260)
                        .overlay {
                            Text("等待树莓派视频流...")
                                .foregroundStyle(.secondary)
                        }
                }
            }

            HStack(spacing: 12) {
                Button("开始扫描") {
                    streamManager.startScan()
                }
                .buttonStyle(.borderedProminent)

                Button("停止") {
                    streamManager.stop()
                }
                .buttonStyle(.bordered)
            }

            Spacer()
        }
        .padding()
    }
}

#Preview {
    ContentView()
}
