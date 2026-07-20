import SwiftUI

struct RootView: View {
    @EnvironmentObject private var store: StrategyStore
    @State private var columnVisibility: NavigationSplitViewVisibility = .all

    var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            ModuleLibraryView()
                .navigationSplitViewColumnWidth(min: 190, ideal: 210, max: 250)
        } detail: {
            VSplitView {
                StrategyCanvasView()
                    .frame(minHeight: 330, idealHeight: 440)

                BacktestDashboardView()
                    .frame(minHeight: 300)
            }
            .background(Color(nsColor: .windowBackgroundColor))
            .inspector(isPresented: $store.isInspectorPresented) {
                StrategyInspectorView()
                    .inspectorColumnWidth(min: 240, ideal: 270, max: 330)
            }
            .navigationTitle("动量共振策略")
            .toolbar {
                ToolbarItemGroup(placement: .primaryAction) {
                    Picker("标的", selection: $store.selectedInstrumentID) {
                        ForEach(StrategyStore.instruments) { instrument in
                            Text("\(instrument.id) · \(instrument.name)").tag(instrument.id)
                        }
                    }
                    .frame(width: 190)

                    Picker("周期", selection: $store.period) {
                        ForEach(MarketPeriod.allCases) { period in
                            Text(period.label).tag(period)
                        }
                    }
                    .frame(width: 88)

                    Button("运行回测", systemImage: "play.fill") {
                        store.runBacktest()
                    }
                    .buttonStyle(.glassProminent)
                    .keyboardShortcut("r", modifiers: .command)
                    .help("运行回测（⌘R）")
                }

                ToolbarItemGroup(placement: .secondaryAction) {
                    Button("重置策略", systemImage: "arrow.counterclockwise") {
                        store.resetStrategy()
                    }
                    .help("恢复默认策略")

                    Button("检查器", systemImage: "sidebar.trailing") {
                        store.isInspectorPresented.toggle()
                    }
                    .help("显示或隐藏检查器")
                }
            }
        }
        .navigationSplitViewStyle(.balanced)
    }
}
