import SwiftUI

@MainActor
final class StrategyStore: ObservableObject {
    static let instruments: [Instrument] = [
        Instrument(id: "600519.SH", name: "贵州茅台", market: "A股", currency: "CNY", seed: 600_519, start: 1_360, drift: 0.00018, volatility: 0.018),
        Instrument(id: "AAPL", name: "Apple", market: "美股", currency: "USD", seed: 41_234, start: 148, drift: 0.00035, volatility: 0.019),
        Instrument(id: "00700.HK", name: "腾讯控股", market: "港股", currency: "HKD", seed: 700, start: 345, drift: 0.00012, volatility: 0.022),
        Instrument(id: "7203.T", name: "Toyota", market: "日股", currency: "JPY", seed: 7_203, start: 2_280, drift: 0.00020, volatility: 0.017),
        Instrument(id: "005930.KS", name: "三星电子", market: "韩股", currency: "KRW", seed: 5_930, start: 68_400, drift: 0.00008, volatility: 0.021)
    ]

    @Published var nodes: [StrategyNodeModel] = []
    @Published var edges: [StrategyEdgeModel] = []
    @Published var selectedNodeID: UUID?
    @Published var connectingFromID: UUID?
    @Published var connectionPoint: CGPoint?
    @Published var selectedInstrumentID = "600519.SH" {
        didSet { refreshMarket() }
    }
    @Published var period: MarketPeriod = .threeYears {
        didSet { refreshMarket() }
    }
    @Published var bars: [MarketBar] = []
    @Published var result: BacktestResult?
    @Published var parameterSweep: [ParameterSweepRow] = []
    @Published var isRunning = false
    @Published var capital = 1_000_000.0
    @Published var positionMode: PositionMode = .percent
    @Published var positionValue = 25.0
    @Published var commission = 0.03
    @Published var slippage = 0.05
    @Published var isInspectorPresented = true

    var instrument: Instrument {
        Self.instruments.first(where: { $0.id == selectedInstrumentID }) ?? Self.instruments[0]
    }

    var selectedNode: StrategyNodeModel? {
        guard let selectedNodeID else { return nil }
        return nodes.first(where: { $0.id == selectedNodeID })
    }

    init() {
        resetStrategy()
        refreshMarket()
        runBacktest()
    }

    func resetStrategy() {
        let market = StrategyNodeModel(kind: .market, position: CGPoint(x: 120, y: 190))
        let macd = StrategyNodeModel(kind: .macd, position: CGPoint(x: 365, y: 115))
        let rsi = StrategyNodeModel(kind: .rsi, position: CGPoint(x: 365, y: 265))
        let entry = StrategyNodeModel(kind: .entry, position: CGPoint(x: 620, y: 190))
        let stop = StrategyNodeModel(kind: .trailingStop, position: CGPoint(x: 865, y: 190))
        nodes = [market, macd, rsi, entry, stop]
        edges = [
            StrategyEdgeModel(source: market.id, target: macd.id),
            StrategyEdgeModel(source: market.id, target: rsi.id),
            StrategyEdgeModel(source: macd.id, target: entry.id),
            StrategyEdgeModel(source: rsi.id, target: entry.id),
            StrategyEdgeModel(source: entry.id, target: stop.id)
        ]
        selectedNodeID = nil
        result = nil
        parameterSweep = []
    }

    func refreshMarket() {
        bars = MarketEngine.generateBars(for: instrument, count: period.rawValue)
        result = nil
        parameterSweep = []
    }

    func addNode(_ kind: StrategyNodeKind) {
        let count = nodes.filter { $0.kind == kind }.count
        let offset = CGFloat(count % 4) * 34
        let node = StrategyNodeModel(kind: kind, position: CGPoint(x: 430 + offset, y: 155 + offset))
        nodes.append(node)
        selectedNodeID = node.id
    }

    func moveNode(id: UUID, to position: CGPoint) {
        guard let index = nodes.firstIndex(where: { $0.id == id }) else { return }
        nodes[index].position = CGPoint(x: max(95, position.x), y: max(75, position.y))
    }

    func selectNode(_ id: UUID?) {
        selectedNodeID = id
        if id != nil { isInspectorPresented = true }
    }

    func beginConnection(from id: UUID, at point: CGPoint) {
        connectingFromID = id
        connectionPoint = point
    }

    func updateConnection(to point: CGPoint) {
        connectionPoint = point
    }

    func finishConnection(from source: UUID, at point: CGPoint) {
        defer {
            connectingFromID = nil
            connectionPoint = nil
        }
        guard let target = nodes
            .filter({ $0.id != source && $0.kind.allowsInput })
            .min(by: { distance(from: inputPort(of: $0), to: point) < distance(from: inputPort(of: $1), to: point) }),
              distance(from: inputPort(of: target), to: point) < 58,
              !edges.contains(where: { $0.source == source && $0.target == target.id }) else { return }

        edges.append(StrategyEdgeModel(source: source, target: target.id))
    }

    func updateSelectedParameters(_ parameters: NodeParameters) {
        guard let selectedNodeID, let index = nodes.firstIndex(where: { $0.id == selectedNodeID }) else { return }
        nodes[index].parameters = parameters
        result = nil
        parameterSweep = []
    }

    func deleteSelectedNode() {
        guard let selectedNodeID else { return }
        nodes.removeAll { $0.id == selectedNodeID }
        edges.removeAll { $0.source == selectedNodeID || $0.target == selectedNodeID }
        self.selectedNodeID = nil
        result = nil
        parameterSweep = []
    }

    func deleteEdge(_ edgeID: UUID) {
        edges.removeAll { $0.id == edgeID }
    }

    func runBacktest() {
        guard !bars.isEmpty else { return }
        isRunning = true
        let request = BacktestRequest(
            bars: bars,
            nodes: nodes,
            edges: edges,
            capital: capital,
            positionMode: positionMode,
            positionValue: positionValue,
            commission: commission,
            slippage: slippage
        )
        let outcome = BacktestEngine.run(request)
        result = outcome
        parameterSweep = [4, 6, 8, 10, 12].map { stop in
            var scenarioNodes = nodes
            if let index = scenarioNodes.firstIndex(where: { $0.kind == .trailingStop }) {
                scenarioNodes[index].parameters.first = Double(stop)
            }
            let scenario = BacktestEngine.run(BacktestRequest(
                bars: bars,
                nodes: scenarioNodes,
                edges: edges,
                capital: capital,
                positionMode: positionMode,
                positionValue: positionValue,
                commission: commission,
                slippage: slippage
            ))
            return ParameterSweepRow(stop: Double(stop), metrics: scenario.metrics)
        }
        isRunning = false
    }

    func inputPort(of node: StrategyNodeModel) -> CGPoint {
        CGPoint(x: node.position.x - 88, y: node.position.y)
    }

    func outputPort(of node: StrategyNodeModel) -> CGPoint {
        CGPoint(x: node.position.x + 88, y: node.position.y)
    }

    private func distance(from a: CGPoint, to b: CGPoint) -> CGFloat {
        hypot(a.x - b.x, a.y - b.y)
    }
}

