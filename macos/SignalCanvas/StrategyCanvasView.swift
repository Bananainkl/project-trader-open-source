import SwiftUI

struct StrategyCanvasView: View {
    @EnvironmentObject private var store: StrategyStore

    var body: some View {
        GeometryReader { _ in
            ZStack(alignment: .topLeading) {
                Canvas { context, size in
                    drawGrid(context: context, size: size)
                    for edge in store.edges {
                        guard let source = store.nodes.first(where: { $0.id == edge.source }),
                              let target = store.nodes.first(where: { $0.id == edge.target }) else { continue }
                        drawConnection(from: store.outputPort(of: source), to: store.inputPort(of: target), context: context, color: .secondary.opacity(0.62))
                    }

                    if let sourceID = store.connectingFromID,
                       let source = store.nodes.first(where: { $0.id == sourceID }),
                       let point = store.connectionPoint {
                        drawConnection(from: store.outputPort(of: source), to: point, context: context, color: source.kind.tint.opacity(0.85))
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture { store.selectNode(nil) }

                ForEach(store.nodes) { node in
                    StrategyNodeCard(node: node)
                        .position(node.position)
                }

                HStack(spacing: 10) {
                    Label("策略画布", systemImage: "point.3.connected.trianglepath.dotted")
                        .font(.caption.weight(.semibold))
                    Text("拖动右侧端口连接模块；所有连入进场的条件按 AND 共振")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 13)
                .padding(.vertical, 8)
                .glassEffect(.regular, in: .capsule)
                .padding(14)

                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        Label("\(store.nodes.count) 个模块 · \(store.edges.count) 条连接", systemImage: "info.circle")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(.thinMaterial, in: Capsule())
                            .padding(12)
                    }
                }
            }
            .coordinateSpace(name: "strategyCanvas")
            .background {
                LinearGradient(
                    colors: [Color(nsColor: .controlBackgroundColor), Color.accentColor.opacity(0.025)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
            .clipped()
        }
    }

    private func drawGrid(context: GraphicsContext, size: CGSize) {
        let spacing: CGFloat = 22
        var path = Path()
        var x: CGFloat = 0
        while x <= size.width {
            var y: CGFloat = 0
            while y <= size.height {
                path.addEllipse(in: CGRect(x: x, y: y, width: 1.15, height: 1.15))
                y += spacing
            }
            x += spacing
        }
        context.fill(path, with: .color(Color.secondary.opacity(0.12)))
    }

    private func drawConnection(from start: CGPoint, to end: CGPoint, context: GraphicsContext, color: Color) {
        let control = max(46, abs(end.x - start.x) * 0.45)
        var path = Path()
        path.move(to: start)
        path.addCurve(to: end, control1: CGPoint(x: start.x + control, y: start.y), control2: CGPoint(x: end.x - control, y: end.y))
        context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))

        let arrow = Path { path in
            path.move(to: CGPoint(x: end.x - 7, y: end.y - 4))
            path.addLine(to: end)
            path.addLine(to: CGPoint(x: end.x - 7, y: end.y + 4))
        }
        context.stroke(arrow, with: .color(color), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
    }
}

private struct StrategyNodeCard: View {
    @EnvironmentObject private var store: StrategyStore
    let node: StrategyNodeModel
    @State private var dragOrigin: CGPoint?

    private var isSelected: Bool { store.selectedNodeID == node.id }

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: node.kind.symbol)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(node.kind.tint)
                .frame(width: 34, height: 34)
                .background(node.kind.tint.opacity(0.13), in: RoundedRectangle(cornerRadius: 9, style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                Text(node.kind.label)
                    .font(.system(size: 12, weight: .semibold))
                Text(node.detail)
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)
        }
        .padding(.horizontal, 12)
        .frame(width: 176, height: 60)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(isSelected ? node.kind.tint.opacity(0.85) : Color.secondary.opacity(0.18), lineWidth: isSelected ? 1.6 : 1)
        }
        .shadow(color: .black.opacity(0.12), radius: 10, y: 5)
        .overlay(alignment: .leading) {
            if node.kind.allowsInput {
                Circle()
                    .fill(Color.secondary)
                    .frame(width: 9, height: 9)
                    .overlay(Circle().stroke(Color(nsColor: .windowBackgroundColor), lineWidth: 2))
                    .offset(x: -4)
            }
        }
        .overlay(alignment: .trailing) {
            if node.kind.allowsOutput {
                Circle()
                    .fill(node.kind.tint)
                    .frame(width: 11, height: 11)
                    .overlay(Circle().stroke(Color(nsColor: .windowBackgroundColor), lineWidth: 2))
                    .offset(x: 5)
                    .contentShape(Circle().inset(by: -8))
                    .gesture(connectionGesture)
                    .help("拖动以连接模块")
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .onTapGesture { store.selectNode(node.id) }
        .gesture(nodeDragGesture)
        .contextMenu {
            Button("检查模块", systemImage: "slider.horizontal.3") { store.selectNode(node.id) }
            if node.kind != .market {
                Divider()
                Button("删除模块", systemImage: "trash", role: .destructive) {
                    store.selectNode(node.id)
                    store.deleteSelectedNode()
                }
            }
        }
        .accessibilityLabel("\(node.kind.label)模块，\(node.detail)")
    }

    private var nodeDragGesture: some Gesture {
        DragGesture(coordinateSpace: .named("strategyCanvas"))
            .onChanged { value in
                if dragOrigin == nil { dragOrigin = node.position }
                guard let origin = dragOrigin else { return }
                store.moveNode(id: node.id, to: CGPoint(x: origin.x + value.translation.width, y: origin.y + value.translation.height))
            }
            .onEnded { _ in dragOrigin = nil }
    }

    private var connectionGesture: some Gesture {
        DragGesture(minimumDistance: 1, coordinateSpace: .named("strategyCanvas"))
            .onChanged { value in
                if store.connectingFromID == nil { store.beginConnection(from: node.id, at: value.location) }
                store.updateConnection(to: value.location)
            }
            .onEnded { value in
                store.finishConnection(from: node.id, at: value.location)
            }
    }
}
