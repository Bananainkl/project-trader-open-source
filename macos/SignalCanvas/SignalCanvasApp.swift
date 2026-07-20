import SwiftUI

@main
struct SignalCanvasApp: App {
    @StateObject private var store = StrategyStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .frame(minWidth: 900, minHeight: 680)
        }
        .windowStyle(.automatic)
        .windowToolbarStyle(.unified(showsTitle: false))
        .defaultSize(width: 1_180, height: 780)
        .commands {
            CommandGroup(after: .newItem) {
                Button("运行回测") { store.runBacktest() }
                    .keyboardShortcut("r", modifiers: .command)
                Button("重置策略") { store.resetStrategy() }
                    .keyboardShortcut("r", modifiers: [.command, .shift])
            }

            CommandMenu("策略") {
                Button("添加 MACD") { store.addNode(.macd) }
                Button("添加 RSI") { store.addNode(.rsi) }
                Button("添加 KDJ") { store.addNode(.kdj) }
                Divider()
                Button("删除所选模块") { store.deleteSelectedNode() }
                    .keyboardShortcut(.delete, modifiers: [])
                    .disabled(store.selectedNodeID == nil)
            }
        }

        Settings {
            AppSettingsView()
                .environmentObject(store)
        }
    }
}

struct AppSettingsView: View {
    @EnvironmentObject private var store: StrategyStore

    var body: some View {
        Form {
            Section("回测默认值") {
                TextField("初始资金", value: $store.capital, format: .number)
                LabeledContent("默认周期", value: store.period.label)
            }
            Section("数据") {
                Text("当前版本使用内置 DEMO 日线，用于验证策略搭建与回测流程。")
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 460, height: 300)
        .padding()
    }
}
