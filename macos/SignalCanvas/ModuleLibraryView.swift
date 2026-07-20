import SwiftUI

struct ModuleLibraryView: View {
    @EnvironmentObject private var store: StrategyStore
    @State private var searchText = ""

    private var filteredKinds: [StrategyNodeKind] {
        if searchText.isEmpty { return StrategyNodeKind.allCases }
        return StrategyNodeKind.allCases.filter {
            $0.label.localizedStandardContains(searchText) || $0.description.localizedStandardContains(searchText)
        }
    }

    var body: some View {
        List {
            Section {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Signal Canvas")
                            .font(.headline)
                        Text("原生策略实验室")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } icon: {
                    Image(systemName: "point.3.connected.trianglepath.dotted")
                        .font(.title2)
                        .foregroundStyle(.green)
                        .symbolRenderingMode(.hierarchical)
                }
                .padding(.vertical, 6)
            }

            ForEach(NodeCategory.allCases) { category in
                let kinds = filteredKinds.filter { $0.category == category }
                if !kinds.isEmpty {
                    Section(category.rawValue) {
                        ForEach(kinds) { kind in
                            ModuleRow(kind: kind) {
                                store.addNode(kind)
                            }
                        }
                    }
                }
            }

            Section("数据状态") {
                LabeledContent {
                    Text("DEMO")
                        .font(.caption.bold())
                        .foregroundStyle(.orange)
                } label: {
                    Label("行情来源", systemImage: "database")
                }

                LabeledContent("最后交易日", value: store.bars.last?.date.formatted(date: .abbreviated, time: .omitted) ?? "—")
            }
        }
        .listStyle(.sidebar)
        .searchable(text: $searchText, placement: .sidebar, prompt: "搜索模块")
        .navigationTitle("模块库")
    }
}

private struct ModuleRow: View {
    let kind: StrategyNodeKind
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: kind.symbol)
                    .frame(width: 26, height: 26)
                    .foregroundStyle(kind.tint)
                    .background(kind.tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 7, style: .continuous))

                VStack(alignment: .leading, spacing: 1) {
                    Text(kind.label)
                        .font(.subheadline.weight(.medium))
                    Text(kind.description)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)
                Image(systemName: "plus.circle")
                    .foregroundStyle(.tertiary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("添加 \(kind.label) 模块")
    }
}
