import SwiftUI

struct RootView: View {
    var body: some View {
        TabView {
            HomeView()
                .tabItem {
                    Label("信息", systemImage: "gauge")
                }
            BluetoothView()
                .tabItem {
                    Label("蓝牙", systemImage: "dot.radiowaves.left.and.right")
                }
            ChartsView()
                .tabItem {
                    Label("图表", systemImage: "chart.xyaxis.line")
                }
            SettingsView()
                .tabItem {
                    Label("设置", systemImage: "gearshape")
                }
        }
        .tint(Theme.accent)
    }
}

@main
struct JKBMSApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .environmentObject(model.settings)
                .environmentObject(model.ble)
                .environmentObject(model.energy)
                .environmentObject(model.location)
                .preferredColorScheme(model.settings.themeMode.colorScheme)
        }
    }
}
