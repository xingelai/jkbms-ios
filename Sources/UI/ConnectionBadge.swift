import SwiftUI

/// 首页右上角的连接胶囊：点一下连接 / 断开，连接走上次的设备。
struct ConnectionBadge: View {
    @EnvironmentObject private var ble: BLEManager

    private var live: Bool {
        ble.phase == .ready || ble.phase == .handshake || ble.phase == .connecting || ble.phase == .scanning
    }

    private var dotColor: Color {
        switch ble.phase {
        case .ready: return Theme.success
        case .connecting, .handshake, .scanning: return Theme.warning
        case .failed: return Theme.danger
        default: return Theme.track
        }
    }

    private var text: String {
        switch ble.phase {
        case .ready: return "\(JKFormat.number(ble.framesPerSecond, digits: 1)) fps"
        case .connecting: return "连接中"
        case .handshake: return "握手中"
        case .scanning: return "扫描中"
        case .failed: return "重试"
        default: return "连接"
        }
    }

    var body: some View {
        Button {
            if live {
                ble.disconnect()
            } else {
                ble.reconnectSavedDevice()
            }
        } label: {
            HStack(spacing: 6) {
                Circle()
                    .fill(dotColor)
                    .frame(width: 8, height: 8)
                Text(text)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(Theme.secondaryLabel)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Theme.track.opacity(0.45), in: Capsule())
        }
        .buttonStyle(.plain)
    }
}
