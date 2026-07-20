import Foundation

enum MarketEngine {
    private struct SeededGenerator {
        var state: UInt64

        mutating func next() -> Double {
            state &+= 0x9E3779B97F4A7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
            z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
            z ^= z >> 31
            return Double(z) / Double(UInt64.max)
        }

        mutating func normal() -> Double {
            let u = max(next(), 1e-12)
            let v = next()
            return sqrt(-2 * log(u)) * cos(2 * .pi * v)
        }
    }

    static func generateBars(for instrument: Instrument, count: Int) -> [MarketBar] {
        var generator = SeededGenerator(state: instrument.seed)
        var dates: [Date] = []
        var cursor = Calendar.current.date(from: DateComponents(year: 2026, month: 7, day: 17)) ?? Date()
        while dates.count < count {
            let weekday = Calendar.current.component(.weekday, from: cursor)
            if weekday != 1 && weekday != 7 { dates.insert(cursor, at: 0) }
            cursor = Calendar.current.date(byAdding: .day, value: -1, to: cursor) ?? cursor
        }

        var previous = instrument.start
        return dates.enumerated().map { index, date in
            let regime = sin(Double(index) / 63) * 0.0008 + sin(Double(index) / 151) * 0.0005
            let shock = generator.normal() * instrument.volatility
            let gap = generator.normal() * instrument.volatility * 0.22
            let open = previous * (1 + gap)
            let close = max(0.01, previous * exp(instrument.drift + regime + shock))
            let spread = abs(generator.normal()) * instrument.volatility * 0.65 + 0.003
            let high = max(open, close) * (1 + spread)
            let low = min(open, close) * (1 - spread * 0.9)
            let volume = 5_000_000 * (0.45 + generator.next() * 1.4) * (1 + abs(shock) * 9)
            previous = close
            return MarketBar(date: date, open: open, high: high, low: low, close: close, volume: volume)
        }
    }
}

struct BacktestRequest {
    let bars: [MarketBar]
    let nodes: [StrategyNodeModel]
    let edges: [StrategyEdgeModel]
    let capital: Double
    let positionMode: PositionMode
    let positionValue: Double
    let commission: Double
    let slippage: Double
}

enum BacktestEngine {
    private struct OpenPosition {
        let side: String
        let entryIndex: Int
        let entryDate: Date
        let entryPrice: Double
        let quantity: Double
        let budget: Double
        let entryFee: Double
        var peak: Double
        var trough: Double
    }

    static func run(_ request: BacktestRequest) -> BacktestResult {
        let bars = request.bars
        guard bars.count > 2 else { return emptyResult(capital: request.capital) }
        let entryNode = request.nodes.first(where: { $0.kind == .entry })
        let exitNode = request.nodes.first(where: { $0.kind == .exit })
        let stopNode = request.nodes.first(where: { $0.kind == .trailingStop })
        let entryAncestors = entryNode.map { ancestors(of: $0.id, nodes: request.nodes, edges: request.edges) } ?? []
        let exitAncestors = exitNode.map { ancestors(of: $0.id, nodes: request.nodes, edges: request.edges) } ?? []
        let entrySeries = entryAncestors.compactMap { evaluate(node: $0, bars: bars) }
        let exitSeries = exitAncestors.compactMap { evaluate(node: $0, bars: bars) }
        let syncWindow = Int(entryNode?.parameters.first ?? 0)
        let entries = conjunction(entrySeries, count: bars.count, window: syncWindow)
        let exits = conjunction(exitSeries, count: bars.count, window: 0)
        let side = entryNode?.parameters.condition ?? "long"
        let trail = (stopNode?.parameters.first ?? 8) / 100
        let maxHolding = Int(stopNode?.parameters.second ?? 80)
        let commission = request.commission / 100
        let slippage = request.slippage / 100

        var cash = request.capital
        var position: OpenPosition?
        var trades: [BacktestTrade] = []
        var equity: [EquityPoint] = []

        for index in 1..<bars.count {
            let bar = bars[index]
            if position == nil && entries[index] {
                let budget = min(cash, request.positionMode == .percent ? cash * request.positionValue / 100 : request.positionValue)
                if budget > 0 {
                    let entryPrice = bar.open * (1 + (side == "long" ? slippage : -slippage))
                    let fee = budget * commission
                    cash -= budget + fee
                    position = OpenPosition(side: side, entryIndex: index, entryDate: bar.date, entryPrice: entryPrice, quantity: budget / entryPrice, budget: budget, entryFee: fee, peak: entryPrice, trough: entryPrice)
                }
            }

            if var current = position {
                current.peak = max(current.peak, bar.high)
                current.trough = min(current.trough, bar.low)
                position = current
                let held = index - current.entryIndex
                let hitStop = current.side == "long" ? bar.low <= current.peak * (1 - trail) : bar.high >= current.trough * (1 + trail)
                let graphExit = exitNode != nil && !exitSeries.isEmpty && exits[index]
                if graphExit || hitStop || held >= maxHolding {
                    let reason = graphExit ? "条件离场" : (held >= maxHolding ? "到期离场" : "移动止损")
                    let stopPrice = current.side == "long" ? current.peak * (1 - trail) : current.trough * (1 + trail)
                    let rawExit = hitStop && !graphExit && held < maxHolding ? stopPrice : bar.close
                    let exitPrice = rawExit * (1 + (current.side == "long" ? -slippage : slippage))
                    let direction = current.side == "long" ? 1.0 : -1.0
                    let grossValue = current.budget + (exitPrice - current.entryPrice) * current.quantity * direction
                    let exitFee = max(0, grossValue) * commission
                    let pnl = grossValue - current.budget - current.entryFee - exitFee
                    cash += grossValue - exitFee
                    trades.append(BacktestTrade(side: current.side, entryDate: current.entryDate, entryPrice: current.entryPrice, exitDate: bar.date, exitPrice: exitPrice, holdingDays: held, reason: reason, pnl: pnl, returnPercent: pnl / current.budget))
                    position = nil
                }
            }

            var marked = cash
            if let current = position {
                let direction = current.side == "long" ? 1.0 : -1.0
                marked += current.budget + (bar.close - current.entryPrice) * current.quantity * direction
            }
            equity.append(EquityPoint(date: bar.date, value: marked))
        }

        if let current = position, let bar = bars.last {
            let direction = current.side == "long" ? 1.0 : -1.0
            let grossValue = current.budget + (bar.close - current.entryPrice) * current.quantity * direction
            let exitFee = grossValue * commission
            let pnl = grossValue - current.budget - current.entryFee - exitFee
            cash += grossValue - exitFee
            trades.append(BacktestTrade(side: current.side, entryDate: current.entryDate, entryPrice: current.entryPrice, exitDate: bar.date, exitPrice: bar.close, holdingDays: bars.count - 1 - current.entryIndex, reason: "回测结束", pnl: pnl, returnPercent: pnl / current.budget))
            if !equity.isEmpty { equity[equity.count - 1] = EquityPoint(date: bar.date, value: cash) }
        }

        let wins = trades.filter { $0.pnl > 0 }
        let losses = trades.filter { $0.pnl < 0 }
        let grossProfit = wins.reduce(0) { $0 + $1.pnl }
        let grossLoss = abs(losses.reduce(0) { $0 + $1.pnl })
        let years = max(1.0 / 252.0, Double(bars.count) / 252.0)
        let totalReturn = cash / request.capital - 1
        let metrics = BacktestMetrics(
            totalReturn: totalReturn,
            annualizedReturn: pow(cash / request.capital, 1 / years) - 1,
            maxDrawdown: maximumDrawdown(equity),
            winRate: trades.isEmpty ? 0 : Double(wins.count) / Double(trades.count),
            profitFactor: grossLoss > 0 ? grossProfit / grossLoss : (grossProfit > 0 ? .infinity : 0),
            tradeCount: trades.count,
            averageTrade: trades.isEmpty ? 0 : trades.reduce(0) { $0 + $1.returnPercent } / Double(trades.count)
        )
        return BacktestResult(metrics: metrics, trades: trades, equity: equity, finalCapital: cash)
    }

    private static func emptyResult(capital: Double) -> BacktestResult {
        BacktestResult(metrics: BacktestMetrics(totalReturn: 0, annualizedReturn: 0, maxDrawdown: 0, winRate: 0, profitFactor: 0, tradeCount: 0, averageTrade: 0), trades: [], equity: [], finalCapital: capital)
    }

    private static func ancestors(of target: UUID, nodes: [StrategyNodeModel], edges: [StrategyEdgeModel]) -> [StrategyNodeModel] {
        var found = Set<UUID>()
        func visit(_ id: UUID) {
            for edge in edges where edge.target == id {
                if found.insert(edge.source).inserted { visit(edge.source) }
            }
        }
        visit(target)
        return nodes.filter { found.contains($0.id) }
    }

    private static func conjunction(_ series: [[Bool]], count: Int, window: Int) -> [Bool] {
        guard !series.isEmpty else { return Array(repeating: false, count: count) }
        return (0..<count).map { index in
            series.allSatisfy { signal in
                let start = max(0, index - window)
                return signal[start...index].contains(true)
            }
        }
    }

    private static func evaluate(node: StrategyNodeModel, bars: [MarketBar]) -> [Bool]? {
        let closes = bars.map(\.close)
        let p = node.parameters
        var signal = Array(repeating: false, count: bars.count)
        switch node.kind {
        case .macd:
            let result = macd(closes, fast: Int(p.first), slow: Int(p.second), signal: Int(p.third))
            let start = max(Int(p.second), Int(p.fourth))
            guard start < bars.count else { return signal }
            for index in start..<bars.count {
                switch p.condition {
                case "bullish_cross": signal[index] = result.line[index] > result.signal[index] && result.line[index - 1] <= result.signal[index - 1]
                case "bearish_cross": signal[index] = result.line[index] < result.signal[index] && result.line[index - 1] >= result.signal[index - 1]
                case "bullish_divergence":
                    let range = (index - Int(p.fourth))..<(index - 2)
                    signal[index] = closes[index] < range.map { closes[$0] }.min()! && result.histogram[index] > range.map { result.histogram[$0] }.min()!
                case "bearish_divergence":
                    let range = (index - Int(p.fourth))..<(index - 2)
                    signal[index] = closes[index] > range.map { closes[$0] }.max()! && result.histogram[index] < range.map { result.histogram[$0] }.max()!
                default: break
                }
            }
        case .rsi:
            let values = rsi(closes, period: Int(p.first))
            guard Int(p.first) + 1 < bars.count else { return signal }
            for index in (Int(p.first) + 1)..<bars.count {
                switch p.condition {
                case "oversold": signal[index] = values[index] <= p.second
                case "overbought": signal[index] = values[index] >= p.second
                case "cross_up": signal[index] = values[index] > p.second && values[index - 1] <= p.second
                case "cross_down": signal[index] = values[index] < p.second && values[index - 1] >= p.second
                default: break
                }
            }
        case .kdj:
            let result = kdj(bars, period: Int(p.first))
            guard Int(p.first) + 1 < bars.count else { return signal }
            for index in (Int(p.first) + 1)..<bars.count {
                switch p.condition {
                case "golden_cross": signal[index] = result.k[index] > result.d[index] && result.k[index - 1] <= result.d[index - 1]
                case "death_cross": signal[index] = result.k[index] < result.d[index] && result.k[index - 1] >= result.d[index - 1]
                case "oversold": signal[index] = result.j[index] <= p.second
                case "overbought": signal[index] = result.j[index] >= p.second
                default: break
                }
            }
        case .volatility:
            let values = volatility(closes, period: Int(p.first))
            for index in values.indices where values[index].isFinite {
                signal[index] = p.condition == "below" ? values[index] <= p.second : values[index] >= p.second
            }
        case .sar:
            let values = parabolicSAR(bars, step: p.first, maxStep: p.second)
            for index in 2..<bars.count {
                switch p.condition {
                case "bullish_flip": signal[index] = closes[index] > values[index] && closes[index - 1] <= values[index - 1]
                case "bearish_flip": signal[index] = closes[index] < values[index] && closes[index - 1] >= values[index - 1]
                case "above": signal[index] = closes[index] > values[index]
                case "below": signal[index] = closes[index] < values[index]
                default: break
                }
            }
        case .nineTurn:
            guard bars.count > 13 else { return signal }
            for index in 12..<bars.count {
                let buy = (0..<9).allSatisfy { closes[index - $0] < closes[index - $0 - 4] }
                let sell = (0..<9).allSatisfy { closes[index - $0] > closes[index - $0 - 4] }
                signal[index] = p.condition == "buy_setup" ? buy : sell
            }
        default:
            return nil
        }
        return signal
    }

    static func simpleMovingAverage(_ values: [Double], period: Int) -> [Double?] {
        var output = Array<Double?>(repeating: nil, count: values.count)
        var sum = 0.0
        for index in values.indices {
            sum += values[index]
            if index >= period { sum -= values[index - period] }
            if index >= period - 1 { output[index] = sum / Double(period) }
        }
        return output
    }

    private static func ema(_ values: [Double], period: Int) -> [Double] {
        guard let first = values.first else { return [] }
        let alpha = 2 / Double(period + 1)
        var output = Array(repeating: first, count: values.count)
        for index in 1..<values.count { output[index] = alpha * values[index] + (1 - alpha) * output[index - 1] }
        return output
    }

    private static func macd(_ values: [Double], fast: Int, slow: Int, signal: Int) -> (line: [Double], signal: [Double], histogram: [Double]) {
        let fastLine = ema(values, period: fast)
        let slowLine = ema(values, period: slow)
        let line = zip(fastLine, slowLine).map(-)
        let signalLine = ema(line, period: signal)
        return (line, signalLine, zip(line, signalLine).map(-))
    }

    private static func rsi(_ values: [Double], period: Int) -> [Double] {
        var output = Array(repeating: Double.nan, count: values.count)
        guard values.count > period else { return output }
        var gains = 0.0
        var losses = 0.0
        for index in 1...period {
            let delta = values[index] - values[index - 1]
            gains += max(delta, 0)
            losses += max(-delta, 0)
        }
        var averageGain = gains / Double(period)
        var averageLoss = losses / Double(period)
        output[period] = averageLoss == 0 ? 100 : 100 - 100 / (1 + averageGain / averageLoss)
        guard period + 1 < values.count else { return output }
        for index in (period + 1)..<values.count {
            let delta = values[index] - values[index - 1]
            averageGain = (averageGain * Double(period - 1) + max(delta, 0)) / Double(period)
            averageLoss = (averageLoss * Double(period - 1) + max(-delta, 0)) / Double(period)
            output[index] = averageLoss == 0 ? 100 : 100 - 100 / (1 + averageGain / averageLoss)
        }
        return output
    }

    private static func kdj(_ bars: [MarketBar], period: Int) -> (k: [Double], d: [Double], j: [Double]) {
        var k = Array(repeating: Double.nan, count: bars.count)
        var d = Array(repeating: Double.nan, count: bars.count)
        var j = Array(repeating: Double.nan, count: bars.count)
        var previousK = 50.0
        var previousD = 50.0
        guard period > 0, period <= bars.count else { return (k, d, j) }
        for index in (period - 1)..<bars.count {
            let window = bars[(index - period + 1)...index]
            let high = window.map(\.high).max()!
            let low = window.map(\.low).min()!
            let rsv = high == low ? 50 : (bars[index].close - low) / (high - low) * 100
            previousK = (2 * previousK + rsv) / 3
            previousD = (2 * previousD + previousK) / 3
            k[index] = previousK
            d[index] = previousD
            j[index] = 3 * previousK - 2 * previousD
        }
        return (k, d, j)
    }

    private static func volatility(_ values: [Double], period: Int) -> [Double] {
        var returns = Array(repeating: 0.0, count: values.count)
        for index in 1..<values.count { returns[index] = log(values[index] / values[index - 1]) }
        var output = Array(repeating: Double.nan, count: values.count)
        guard period < values.count else { return output }
        for index in period..<values.count {
            let window = Array(returns[(index - period + 1)...index])
            let mean = window.reduce(0, +) / Double(period)
            let variance = window.reduce(0) { $0 + pow($1 - mean, 2) } / Double(max(1, period - 1))
            output[index] = sqrt(variance) * sqrt(252) * 100
        }
        return output
    }

    private static func parabolicSAR(_ bars: [MarketBar], step: Double, maxStep: Double) -> [Double] {
        guard bars.count > 1 else { return Array(repeating: .nan, count: bars.count) }
        var output = Array(repeating: Double.nan, count: bars.count)
        var uptrend = bars[1].close >= bars[0].close
        var extreme = uptrend ? bars[0].high : bars[0].low
        var sar = uptrend ? bars[0].low : bars[0].high
        var acceleration = step
        output[0] = sar
        for index in 1..<bars.count {
            sar += acceleration * (extreme - sar)
            if uptrend {
                sar = min(sar, bars[index - 1].low, index > 1 ? bars[index - 2].low : bars[index - 1].low)
                if bars[index].low < sar { uptrend = false; sar = extreme; extreme = bars[index].low; acceleration = step }
                else if bars[index].high > extreme { extreme = bars[index].high; acceleration = min(maxStep, acceleration + step) }
            } else {
                sar = max(sar, bars[index - 1].high, index > 1 ? bars[index - 2].high : bars[index - 1].high)
                if bars[index].high > sar { uptrend = true; sar = extreme; extreme = bars[index].high; acceleration = step }
                else if bars[index].low < extreme { extreme = bars[index].low; acceleration = min(maxStep, acceleration + step) }
            }
            output[index] = sar
        }
        return output
    }

    private static func maximumDrawdown(_ equity: [EquityPoint]) -> Double {
        var peak = -Double.infinity
        var drawdown = 0.0
        for point in equity {
            peak = max(peak, point.value)
            if peak > 0 { drawdown = min(drawdown, point.value / peak - 1) }
        }
        return drawdown
    }
}
