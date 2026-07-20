import SwiftUI

private enum ResultTab: String, CaseIterable, Identifiable {
    case overview = "总览"
    case trades = "交易明细"
    case parameters = "参数分析"
    var id: String { rawValue }
}

struct BacktestDashboardView: View {
    @EnvironmentObject private var store: StrategyStore
    @State private var tab: ResultTab = .overview
    @State private var showsCapitalSettings = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("回测结果")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text("\(store.instrument.name) · \(dateRange)")
                        .font(.subheadline.weight(.semibold))
                }

                Spacer()

                Picker("结果", selection: $tab) {
                    ForEach(ResultTab.allCases) { item in Text(item.rawValue).tag(item) }
                }
                .pickerStyle(.segmented)
                .frame(width: 260)

                Button("资金设置", systemImage: "banknote") {
                    showsCapitalSettings.toggle()
                }
                .popover(isPresented: $showsCapitalSettings, arrowEdge: .top) {
                    CapitalSettingsPanel()
                        .environmentObject(store)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)

            Divider()

            Group {
                switch tab {
                case .overview: overview
                case .trades: trades
                case .parameters: parameters
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var overview: some View {
        ScrollView {
            VStack(spacing: 10) {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 6), spacing: 8) {
                    MetricTile(title: "累计收益", value: percent(store.result?.metrics.totalReturn), symbol: "chart.line.uptrend.xyaxis", tint: valueColor(store.result?.metrics.totalReturn))
                    MetricTile(title: "年化收益", value: percent(store.result?.metrics.annualizedReturn), symbol: "bolt.fill", tint: valueColor(store.result?.metrics.annualizedReturn))
                    MetricTile(title: "最大回撤", value: percent(store.result?.metrics.maxDrawdown), symbol: "arrow.down.right", tint: .red)
                    MetricTile(title: "胜率", value: unsignedPercent(store.result?.metrics.winRate), symbol: "scope", tint: .blue)
                    MetricTile(title: "盈亏比", value: profitFactor, symbol: "dollarsign.circle", tint: .orange)
                    MetricTile(title: "交易次数", value: store.result.map { String($0.metrics.tradeCount) } ?? "—", symbol: "waveform.path.ecg", tint: .secondary)
                }

                HStack(spacing: 10) {
                    ChartContainer(title: "资金曲线", subtitle: store.result.map { "期末 \(money($0.finalCapital))" } ?? "等待运行") {
                        EquityCurveView(points: store.result?.equity ?? [])
                    }

                    ChartContainer(title: "价格与交易信号", subtitle: "最近 105 个交易日 · MA20") {
                        CandlestickChartView(bars: Array(store.bars.suffix(105)), trades: store.result?.trades ?? [])
                    }
                }
                .frame(height: 162)
            }
            .padding(12)
        }
    }

    private var trades: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                SummaryPill(label: "完成交易", value: store.result.map { String($0.trades.count) } ?? "—")
                SummaryPill(label: "平均单笔", value: percent(store.result?.metrics.averageTrade))
                SummaryPill(label: "期末资金", value: store.result.map { money($0.finalCapital) } ?? "—")
                Spacer()
            }

            Table(store.result?.trades ?? []) {
                TableColumn("方向") { trade in Text(trade.side == "long" ? "做多" : "做空") }.width(48)
                TableColumn("进场日期") { trade in Text(trade.entryDate.formatted(date: .numeric, time: .omitted)) }
                TableColumn("进场价") { trade in Text(trade.entryPrice.formatted(.number.precision(.fractionLength(2)))) }
                TableColumn("离场日期") { trade in Text(trade.exitDate.formatted(date: .numeric, time: .omitted)) }
                TableColumn("离场价") { trade in Text(trade.exitPrice.formatted(.number.precision(.fractionLength(2)))) }
                TableColumn("持仓") { trade in Text("\(trade.holdingDays) 日") }.width(50)
                TableColumn("原因") { trade in Text(trade.reason) }
                TableColumn("收益率") { trade in Text(percent(trade.returnPercent)).foregroundStyle(valueColor(trade.returnPercent)) }
                TableColumn("盈亏") { trade in Text(money(trade.pnl)).foregroundStyle(valueColor(trade.pnl)) }
            }
            .overlay {
                if store.result?.trades.isEmpty != false {
                    ContentUnavailableView("暂无交易", systemImage: "tray", description: Text("运行回测或放宽指标共振窗口。"))
                }
            }
        }
        .padding(12)
    }

    private var parameters: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("移动止损敏感性测试")
                            .font(.subheadline.weight(.semibold))
                        Text("保持其他条件一致，比较不同回撤阈值。最优累计收益使用绿色标记。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } icon: {
                    Image(systemName: "slider.horizontal.3")
                        .foregroundStyle(.blue)
                }

                HStack(spacing: 10) {
                    ForEach(store.parameterSweep) { row in
                        ParameterCard(row: row, isBest: row.metrics.totalReturn == store.parameterSweep.map(\.metrics.totalReturn).max())
                    }
                }
            }
            .padding(16)
        }
    }

    private var dateRange: String {
        guard let first = store.bars.first?.date, let last = store.bars.last?.date else { return "—" }
        return "\(first.formatted(.dateTime.year().month().day())) – \(last.formatted(.dateTime.year().month().day()))"
    }

    private var profitFactor: String {
        guard let value = store.result?.metrics.profitFactor else { return "—" }
        return value.isFinite ? value.formatted(.number.precision(.fractionLength(2))) : "∞"
    }

    private func money(_ value: Double) -> String {
        value.formatted(.currency(code: store.instrument.currency).precision(.fractionLength(0)))
    }
}

private struct CapitalSettingsPanel: View {
    @EnvironmentObject private var store: StrategyStore

    var body: some View {
        Form {
            Section("资金") {
                TextField("初始资金 · \(store.instrument.currency)", value: $store.capital, format: .number)
                Picker("仓位方式", selection: $store.positionMode) {
                    ForEach(PositionMode.allCases) { mode in Text(mode.rawValue).tag(mode) }
                }
                .pickerStyle(.segmented)
                LabeledContent(store.positionMode == .percent ? "单次仓位" : "单次投入") {
                    TextField("仓位", value: $store.positionValue, format: .number)
                        .frame(width: 80)
                    Text(store.positionMode == .percent ? "%" : store.instrument.currency)
                        .foregroundStyle(.secondary)
                }
            }

            Section("交易成本") {
                LabeledContent("佣金") {
                    TextField("佣金", value: $store.commission, format: .number)
                        .frame(width: 65)
                    Text("%").foregroundStyle(.secondary)
                }
                LabeledContent("滑点") {
                    TextField("滑点", value: $store.slippage, format: .number)
                        .frame(width: 65)
                    Text("%").foregroundStyle(.secondary)
                }
            }

            Button("应用并运行", systemImage: "play.fill") {
                store.runBacktest()
            }
            .buttonStyle(.glassProminent)
        }
        .formStyle(.grouped)
        .frame(width: 330, height: 330)
        .padding(6)
    }
}

private struct MetricTile: View {
    let title: String
    let value: String
    let symbol: String
    let tint: Color

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(tint)
                .frame(width: 30, height: 30)
                .background(tint.opacity(0.10), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.caption2).foregroundStyle(.secondary)
                Text(value).font(.system(size: 14, weight: .semibold, design: .rounded)).foregroundStyle(tint)
            }
            Spacer(minLength: 0)
        }
        .padding(9)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Color.secondary.opacity(0.13)))
    }
}

private struct SummaryPill: View {
    let label: String
    let value: String

    var body: some View {
        HStack(spacing: 10) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.subheadline.weight(.semibold))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(Color(nsColor: .controlBackgroundColor), in: Capsule())
    }
}

private struct ChartContainer<Content: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder let content: Content

    init(title: String, subtitle: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.subtitle = subtitle
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title).font(.caption.weight(.semibold))
                Text(subtitle).font(.caption2).foregroundStyle(.secondary)
                Spacer()
            }
            content
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Color.secondary.opacity(0.13)))
    }
}

private struct ParameterCard: View {
    let row: ParameterSweepRow
    let isBest: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("移动止损").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Text("\(row.stop.formatted(.number.precision(.fractionLength(0))))%")
                    .font(.headline)
            }
            Divider()
            ParameterLine(label: "累计收益", value: percent(row.metrics.totalReturn), tint: valueColor(row.metrics.totalReturn))
            ParameterLine(label: "胜率", value: unsignedPercent(row.metrics.winRate), tint: .primary)
            ParameterLine(label: "最大回撤", value: percent(row.metrics.maxDrawdown), tint: .red)
            ParameterLine(label: "交易次数", value: String(row.metrics.tradeCount), tint: .primary)
        }
        .padding(12)
        .frame(maxWidth: .infinity)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(isBest ? Color.green.opacity(0.8) : Color.secondary.opacity(0.14), lineWidth: isBest ? 1.5 : 1))
        .overlay(alignment: .topTrailing) {
            if isBest {
                Text("本组最优")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.green)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(.regularMaterial, in: Capsule())
                    .offset(x: -8, y: -9)
            }
        }
    }
}

private struct ParameterLine: View {
    let label: String
    let value: String
    let tint: Color

    var body: some View {
        HStack {
            Text(label).font(.caption2).foregroundStyle(.secondary)
            Spacer()
            Text(value).font(.caption.weight(.semibold)).foregroundStyle(tint)
        }
    }
}

private struct EquityCurveView: View {
    let points: [EquityPoint]

    var body: some View {
        Canvas { context, size in
            guard points.count > 1 else { return }
            let values = points.map(\.value)
            let minimum = values.min() ?? 0
            let maximum = values.max() ?? 1
            let range = max(1, maximum - minimum)
            func point(_ index: Int) -> CGPoint {
                CGPoint(x: Double(index) / Double(points.count - 1) * size.width, y: size.height - (values[index] - minimum) / range * size.height)
            }
            var path = Path()
            path.move(to: point(0))
            for index in 1..<points.count { path.addLine(to: point(index)) }
            context.stroke(path, with: .color(.green), style: StrokeStyle(lineWidth: 1.7, lineCap: .round, lineJoin: .round))
        }
    }
}

private struct CandlestickChartView: View {
    let bars: [MarketBar]
    let trades: [BacktestTrade]

    var body: some View {
        Canvas { context, size in
            guard bars.count > 2 else { return }
            let minimum = bars.map(\.low).min() ?? 0
            let maximum = bars.map(\.high).max() ?? 1
            let range = max(0.001, maximum - minimum)
            let step = size.width / CGFloat(bars.count)
            let bodyWidth = max(1.5, step * 0.55)
            func x(_ index: Int) -> CGFloat { CGFloat(index) * step + step / 2 }
            func y(_ value: Double) -> CGFloat { size.height - CGFloat((value - minimum) / range) * size.height }

            for (index, bar) in bars.enumerated() {
                let color = bar.close >= bar.open ? Color.green : Color.red
                var wick = Path()
                wick.move(to: CGPoint(x: x(index), y: y(bar.high)))
                wick.addLine(to: CGPoint(x: x(index), y: y(bar.low)))
                context.stroke(wick, with: .color(color.opacity(0.9)), lineWidth: 0.8)
                let top = min(y(bar.open), y(bar.close))
                let height = max(1, abs(y(bar.open) - y(bar.close)))
                context.fill(Path(CGRect(x: x(index) - bodyWidth / 2, y: top, width: bodyWidth, height: height)), with: .color(color))
            }

            let average = BacktestEngine.simpleMovingAverage(bars.map(\.close), period: 20)
            var ma = Path()
            var started = false
            for index in average.indices {
                guard let value = average[index] else { continue }
                let chartPoint = CGPoint(x: x(index), y: y(value))
                if started { ma.addLine(to: chartPoint) } else { ma.move(to: chartPoint); started = true }
            }
            context.stroke(ma, with: .color(.orange.opacity(0.9)), lineWidth: 1.1)

            let dates = Dictionary(uniqueKeysWithValues: bars.enumerated().map { ($0.element.date, $0.offset) })
            for trade in trades {
                if let index = dates[trade.entryDate] {
                    let center = CGPoint(x: x(index), y: y(trade.entryPrice) + 7)
                    var marker = Path()
                    marker.move(to: CGPoint(x: center.x, y: center.y - 5))
                    marker.addLine(to: CGPoint(x: center.x - 4, y: center.y + 3))
                    marker.addLine(to: CGPoint(x: center.x + 4, y: center.y + 3))
                    marker.closeSubpath()
                    context.fill(marker, with: .color(.green))
                }
                if let index = dates[trade.exitDate] {
                    let center = CGPoint(x: x(index), y: y(trade.exitPrice) - 7)
                    var marker = Path()
                    marker.move(to: CGPoint(x: center.x, y: center.y + 5))
                    marker.addLine(to: CGPoint(x: center.x - 4, y: center.y - 3))
                    marker.addLine(to: CGPoint(x: center.x + 4, y: center.y - 3))
                    marker.closeSubpath()
                    context.fill(marker, with: .color(.red))
                }
            }
        }
    }
}

private func percent(_ value: Double?) -> String {
    guard let value else { return "—" }
    return value.formatted(.percent.precision(.fractionLength(1)).sign(strategy: .always()))
}

private func unsignedPercent(_ value: Double?) -> String {
    guard let value else { return "—" }
    return value.formatted(.percent.precision(.fractionLength(1)))
}

private func valueColor(_ value: Double?) -> Color {
    guard let value else { return .secondary }
    return value >= 0 ? .green : .red
}
