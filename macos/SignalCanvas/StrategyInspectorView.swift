import SwiftUI

struct StrategyInspectorView: View {
    @EnvironmentObject private var store: StrategyStore

    var body: some View {
        Group {
            if let node = store.selectedNode {
                inspector(for: node)
            } else {
                emptyInspector
            }
        }
    }

    private var emptyInspector: some View {
        VStack(spacing: 12) {
            Image(systemName: "sidebar.trailing")
                .font(.system(size: 32, weight: .light))
                .foregroundStyle(.secondary)
            Text("选择一个模块")
                .font(.headline)
            Text("点击策略画布中的模块，调整触发条件和计算参数。")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 190)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func inspector(for node: StrategyNodeModel) -> some View {
        Form {
            Section {
                HStack(spacing: 11) {
                    Image(systemName: node.kind.symbol)
                        .font(.title3)
                        .foregroundStyle(node.kind.tint)
                        .frame(width: 38, height: 38)
                        .background(node.kind.tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(node.kind.label)
                            .font(.headline)
                        Text(node.kind.description)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)
            }

            if !node.kind.conditions.isEmpty {
                Section("触发条件") {
                    Picker("条件", selection: conditionBinding(for: node)) {
                        ForEach(node.kind.conditions, id: \.0) { value, label in
                            Text(label).tag(value)
                        }
                    }
                }
            }

            parameterSection(for: node)

            let incoming = store.edges.filter { $0.target == node.id }
            if !incoming.isEmpty {
                Section("输入连接") {
                    ForEach(incoming) { edge in
                        if let source = store.nodes.first(where: { $0.id == edge.source }) {
                            HStack {
                                Label(source.kind.label, systemImage: source.kind.symbol)
                                Spacer()
                                Button("断开", systemImage: "xmark", role: .destructive) {
                                    store.deleteEdge(edge.id)
                                }
                                .labelStyle(.iconOnly)
                                .buttonStyle(.borderless)
                            }
                        }
                    }
                }
            }

            if node.kind != .market {
                Section {
                    Button("删除模块", systemImage: "trash", role: .destructive) {
                        store.deleteSelectedNode()
                    }
                }
            }
        }
        .formStyle(.grouped)
    }

    @ViewBuilder
    private func parameterSection(for node: StrategyNodeModel) -> some View {
        switch node.kind {
        case .macd:
            Section("计算参数") {
                NumericParameterField("快线", binding: numberBinding(node, \.first), range: 2...50, step: 1)
                NumericParameterField("慢线", binding: numberBinding(node, \.second), range: 3...100, step: 1)
                NumericParameterField("信号线", binding: numberBinding(node, \.third), range: 2...30, step: 1)
                NumericParameterField("背离窗口", binding: numberBinding(node, \.fourth), range: 5...100, step: 1)
            }
        case .rsi:
            Section("计算参数") {
                NumericParameterField("周期", binding: numberBinding(node, \.first), range: 2...100, step: 1)
                NumericParameterField("阈值", binding: numberBinding(node, \.second), range: 1...99, step: 1, suffix: "%")
            }
        case .kdj:
            Section("计算参数") {
                NumericParameterField("周期", binding: numberBinding(node, \.first), range: 2...100, step: 1)
                NumericParameterField("阈值", binding: numberBinding(node, \.second), range: -50...150, step: 1)
            }
        case .volatility:
            Section("计算参数") {
                NumericParameterField("周期", binding: numberBinding(node, \.first), range: 5...252, step: 1)
                NumericParameterField("年化阈值", binding: numberBinding(node, \.second), range: 1...200, step: 1, suffix: "%")
            }
        case .sar:
            Section("计算参数") {
                NumericParameterField("步长", binding: numberBinding(node, \.first), range: 0.01...0.20, step: 0.01)
                NumericParameterField("最大步长", binding: numberBinding(node, \.second), range: 0.05...1.0, step: 0.01)
            }
        case .entry:
            Section("交易执行") {
                Picker("方向", selection: conditionBinding(for: node)) {
                    Text("做多").tag("long")
                    Text("做空").tag("short")
                }
                .pickerStyle(.segmented)
                NumericParameterField("信号共振窗口", binding: numberBinding(node, \.first), range: 0...30, step: 1, suffix: "交易日")
            }
        case .trailingStop:
            Section("风险控制") {
                NumericParameterField("回撤止损", binding: numberBinding(node, \.first), range: 0.5...50, step: 0.5, suffix: "%")
                NumericParameterField("最长持仓", binding: numberBinding(node, \.second), range: 1...500, step: 1, suffix: "交易日")
            }
        default:
            EmptyView()
        }
    }

    private func conditionBinding(for node: StrategyNodeModel) -> Binding<String> {
        Binding(
            get: { store.selectedNode?.parameters.condition ?? node.parameters.condition },
            set: { newValue in
                var parameters = store.selectedNode?.parameters ?? node.parameters
                parameters.condition = newValue
                store.updateSelectedParameters(parameters)
            }
        )
    }

    private func numberBinding(_ node: StrategyNodeModel, _ keyPath: WritableKeyPath<NodeParameters, Double>) -> Binding<Double> {
        Binding(
            get: { (store.selectedNode?.parameters ?? node.parameters)[keyPath: keyPath] },
            set: { newValue in
                var parameters = store.selectedNode?.parameters ?? node.parameters
                parameters[keyPath: keyPath] = newValue
                store.updateSelectedParameters(parameters)
            }
        )
    }
}

private struct NumericParameterField: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    let suffix: String?

    init(_ title: String, binding: Binding<Double>, range: ClosedRange<Double>, step: Double, suffix: String? = nil) {
        self.title = title
        self._value = binding
        self.range = range
        self.step = step
        self.suffix = suffix
    }

    var body: some View {
        LabeledContent(title) {
            HStack(spacing: 6) {
                TextField(title, value: $value, format: .number.precision(.fractionLength(step < 1 ? 2 : 0)))
                    .multilineTextAlignment(.trailing)
                    .frame(width: 64)
                if let suffix {
                    Text(suffix)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Stepper(title, value: $value, in: range, step: step)
                    .labelsHidden()
            }
        }
    }
}
