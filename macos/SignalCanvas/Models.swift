import SwiftUI

enum NodeCategory: String, CaseIterable, Identifiable {
    case data = "数据"
    case trend = "趋势"
    case momentum = "动量"
    case risk = "风险"
    case timing = "择时"
    case execution = "执行"
    case protection = "风控"

    var id: String { rawValue }
}

enum StrategyNodeKind: String, CaseIterable, Identifiable, Hashable {
    case market
    case macd
    case rsi
    case kdj
    case volatility
    case sar
    case nineTurn
    case entry
    case exit
    case trailingStop

    var id: String { rawValue }

    var label: String {
        switch self {
        case .market: "行情数据"
        case .macd: "MACD"
        case .rsi: "RSI"
        case .kdj: "KDJ"
        case .volatility: "波动率"
        case .sar: "SAR"
        case .nineTurn: "神奇九转"
        case .entry: "进场"
        case .exit: "条件离场"
        case .trailingStop: "移动止损"
        }
    }

    var category: NodeCategory {
        switch self {
        case .market: .data
        case .macd, .sar: .trend
        case .rsi, .kdj: .momentum
        case .volatility: .risk
        case .nineTurn: .timing
        case .entry, .exit: .execution
        case .trailingStop: .protection
        }
    }

    var symbol: String {
        switch self {
        case .market: "chart.xyaxis.line"
        case .macd: "waveform.path.ecg"
        case .rsi: "gauge.with.dots.needle.50percent"
        case .kdj: "water.waves"
        case .volatility: "chart.bar.xaxis"
        case .sar: "arrow.up.right"
        case .nineTurn: "sparkles"
        case .entry: "scope"
        case .exit: "arrow.down.right"
        case .trailingStop: "shield.checkered"
        }
    }

    var tint: Color {
        switch self {
        case .market: .cyan
        case .macd: .purple
        case .rsi: .blue
        case .kdj: .orange
        case .volatility, .exit: .red
        case .sar, .entry: .green
        case .nineTurn: .pink
        case .trailingStop: Color(red: 0.95, green: 0.48, blue: 0.25)
        }
    }

    var description: String {
        switch self {
        case .market: "标准 OHLCV 日线输入"
        case .macd: "交叉与价格背离信号"
        case .rsi: "超买超卖与阈值穿越"
        case .kdj: "随机指标与交叉信号"
        case .volatility: "年化历史波动率过滤"
        case .sar: "抛物线转向信号"
        case .nineTurn: "九转买卖序列完成"
        case .entry: "输入条件共振后开仓"
        case .exit: "输入条件满足后平仓"
        case .trailingStop: "按高低点动态保护仓位"
        }
    }

    var allowsInput: Bool { self != .market }
    var allowsOutput: Bool { self != .exit && self != .trailingStop }

    var conditions: [(String, String)] {
        switch self {
        case .macd: [("bullish_cross", "金叉"), ("bearish_cross", "死叉"), ("bullish_divergence", "底背离"), ("bearish_divergence", "顶背离")]
        case .rsi: [("oversold", "低于阈值"), ("overbought", "高于阈值"), ("cross_up", "向上穿越"), ("cross_down", "向下穿越")]
        case .kdj: [("golden_cross", "金叉"), ("death_cross", "死叉"), ("oversold", "J值超卖"), ("overbought", "J值超买")]
        case .volatility: [("below", "低于阈值"), ("above", "高于阈值")]
        case .sar: [("bullish_flip", "多头反转"), ("bearish_flip", "空头反转"), ("above", "价格在上"), ("below", "价格在下")]
        case .nineTurn: [("buy_setup", "买入九转"), ("sell_setup", "卖出九转")]
        default: []
        }
    }

    var defaultParameters: NodeParameters {
        switch self {
        case .market: NodeParameters(condition: "1D")
        case .macd: NodeParameters(condition: "bullish_cross", first: 12, second: 26, third: 9, fourth: 20)
        case .rsi: NodeParameters(condition: "cross_up", first: 14, second: 35)
        case .kdj: NodeParameters(condition: "golden_cross", first: 9, second: 20)
        case .volatility: NodeParameters(condition: "below", first: 20, second: 32)
        case .sar: NodeParameters(condition: "bullish_flip", first: 0.02, second: 0.20)
        case .nineTurn: NodeParameters(condition: "buy_setup")
        case .entry: NodeParameters(condition: "long", first: 5)
        case .exit: NodeParameters(condition: "exit")
        case .trailingStop: NodeParameters(condition: "trail", first: 8, second: 80)
        }
    }
}

struct NodeParameters: Equatable {
    var condition: String
    var first: Double = 0
    var second: Double = 0
    var third: Double = 0
    var fourth: Double = 0
}

struct StrategyNodeModel: Identifiable, Equatable {
    let id: UUID
    var kind: StrategyNodeKind
    var position: CGPoint
    var parameters: NodeParameters

    init(id: UUID = UUID(), kind: StrategyNodeKind, position: CGPoint, parameters: NodeParameters? = nil) {
        self.id = id
        self.kind = kind
        self.position = position
        self.parameters = parameters ?? kind.defaultParameters
    }

    var detail: String {
        if kind == .entry { return parameters.condition == "short" ? "做空 · \(Int(parameters.first))日共振" : "做多 · \(Int(parameters.first))日共振" }
        if kind == .trailingStop { return "回撤 \(parameters.first.formatted(.number.precision(.fractionLength(0...1))))%" }
        if kind == .market { return parameters.condition }
        return kind.conditions.first(where: { $0.0 == parameters.condition })?.1 ?? parameters.condition
    }
}

struct StrategyEdgeModel: Identifiable, Equatable {
    let id: UUID
    let source: UUID
    let target: UUID

    init(id: UUID = UUID(), source: UUID, target: UUID) {
        self.id = id
        self.source = source
        self.target = target
    }
}

enum MarketPeriod: Int, CaseIterable, Identifiable {
    case oneYear = 260
    case twoYears = 520
    case threeYears = 780

    var id: Int { rawValue }
    var label: String {
        switch self {
        case .oneYear: "近1年"
        case .twoYears: "近2年"
        case .threeYears: "近3年"
        }
    }
}

enum PositionMode: String, CaseIterable, Identifiable {
    case percent = "权益比例"
    case fixed = "固定金额"
    var id: String { rawValue }
}

struct Instrument: Identifiable, Hashable {
    let id: String
    let name: String
    let market: String
    let currency: String
    let seed: UInt64
    let start: Double
    let drift: Double
    let volatility: Double
}

struct MarketBar: Identifiable {
    let date: Date
    let open: Double
    let high: Double
    let low: Double
    let close: Double
    let volume: Double
    var id: Date { date }
}

struct BacktestTrade: Identifiable {
    let id = UUID()
    let side: String
    let entryDate: Date
    let entryPrice: Double
    let exitDate: Date
    let exitPrice: Double
    let holdingDays: Int
    let reason: String
    let pnl: Double
    let returnPercent: Double
}

struct EquityPoint: Identifiable {
    let date: Date
    let value: Double
    var id: Date { date }
}

struct BacktestMetrics {
    let totalReturn: Double
    let annualizedReturn: Double
    let maxDrawdown: Double
    let winRate: Double
    let profitFactor: Double
    let tradeCount: Int
    let averageTrade: Double
}

struct BacktestResult {
    let metrics: BacktestMetrics
    let trades: [BacktestTrade]
    let equity: [EquityPoint]
    let finalCapital: Double
}

struct ParameterSweepRow: Identifiable {
    let stop: Double
    let metrics: BacktestMetrics
    var id: Double { stop }
}
