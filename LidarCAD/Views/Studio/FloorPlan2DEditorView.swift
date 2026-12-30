import SwiftUI

enum CAD2DTool: String, CaseIterable, Identifiable {
    case panSelect = "Pan / Inspect"
    case drawWall = "Draw Wall"
    case addDoor = "Add Door"
    case addWindow = "Add Window"
    case measure = "Measure"
    case annotate = "Pin Note"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .panSelect: return "hand.draw"
        case .drawWall: return "line.diagonal"
        case .addDoor: return "door.left.hand.open"
        case .addWindow: return "window.vertical.closed"
        case .measure: return "ruler"
        case .annotate: return "mappin.and.ellipse"
        }
    }
}

struct FloorPlan2DEditorView: View {
    @Binding var project: ScanProject
    let unit: MeasurementUnit
    let onSave: () -> Void

    @State private var activeTool: CAD2DTool = .panSelect
    @State private var scale: CGFloat = 46.0
    @State private var lastScale: CGFloat = 46.0
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero
    @State private var draftStart: Point2D?
    @State private var draftEnd: Point2D?
    @State private var showGrid = true
    @State private var showDimensions = true
    @State private var showFurniture = true
    @State private var blueprintMode = true
    @State private var selectedWallID: UUID?
    @State private var undoStack: [ScanProject] = []

    var body: some View {
        ZStack {
            (blueprintMode ? Theme.blueprintBg : Color(white: 0.97))
                .ignoresSafeArea()

            GeometryReader { geo in
                let center = CGPoint(x: geo.size.width * 0.5, y: geo.size.height * 0.5)

                Canvas { ctx, size in
                    if showGrid {
                        drawGrid(ctx: &ctx, size: size, center: center)
                    }
                    drawFloorFill(ctx: &ctx, center: center)
                    if showFurniture {
                        drawFurniture(ctx: &ctx, center: center)
                    }
                    drawWalls(ctx: &ctx, center: center)
                    drawOpenings(ctx: &ctx, center: center)
                    if showDimensions {
                        drawMeasurements(ctx: &ctx, center: center)
                    }
                    drawAnnotations(ctx: &ctx, center: center)
                    drawDraft(ctx: &ctx, center: center)
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            handleDragChanged(value, center: center)
                        }
                        .onEnded { value in
                            handleDragEnded(value, center: center)
                        }
                )
                .simultaneousGesture(
                    MagnificationGesture()
                        .onChanged { val in
                            scale = max(14, min(220, lastScale * val))
                        }
                        .onEnded { _ in
                            lastScale = scale
                        }
                )
                .onAppear {
                    fitToScreen(size: geo.size)
                }
            }

            VStack {
                topStatusBar
                Spacer()
                if let wall = project.walls.first(where: { $0.id == selectedWallID }) {
                    selectedWallBanner(wall)
                }
                toolDock
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
        }
    }

    // MARK: - Top & Bottom HUD

    private var topStatusBar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 12) {
                Label(unit.formatArea(project.estimatedAreaSqMeters), systemImage: "square.dashed")
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                Divider().frame(height: 14)
                Text("\(project.walls.count) walls")
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
            }
            .foregroundStyle(blueprintMode ? .white : .black)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(.ultraThinMaterial, in: Capsule())

            Spacer()

            HStack(spacing: 6) {
                Button {
                    if let prev = undoStack.popLast() {
                        project = prev
                        onSave()
                    }
                } label: {
                    Image(systemName: "arrow.uturn.backward")
                        .font(.system(size: 14, weight: .semibold))
                        .frame(width: 34, height: 34)
                        .background(.ultraThinMaterial, in: Circle())
                }
                .disabled(undoStack.isEmpty)

                Menu {
                    Button { showGrid.toggle() } label: {
                        Label("CAD Grid", systemImage: showGrid ? "checkmark" : "grid")
                    }
                    Button { showDimensions.toggle() } label: {
                        Label("Dimensions", systemImage: showDimensions ? "checkmark" : "ruler")
                    }
                    Button { showFurniture.toggle() } label: {
                        Label("Furniture", systemImage: showFurniture ? "checkmark" : "sofa")
                    }
                    Button { blueprintMode.toggle() } label: {
                        Label("Dark Blueprint", systemImage: blueprintMode ? "checkmark" : "moon")
                    }
                    Divider()
                    Button("Reset Zoom") {
                        scale = 46
                        lastScale = 46
                        offset = .zero
                        lastOffset = .zero
                    }
                } label: {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 14, weight: .semibold))
                        .frame(width: 34, height: 34)
                        .background(.ultraThinMaterial, in: Circle())
                }
            }
            .foregroundStyle(blueprintMode ? .white : .black)
        }
    }

    private func selectedWallBanner(_ wall: WallSegment) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(wall.label ?? "WALL SEGMENT")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(Theme.accent)
                Text("L: \(unit.formatLength(wall.length))  •  H: \(unit.formatLength(wall.height))")
                    .font(.system(size: 13, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.white)
            }
            Spacer()
            Button(role: .destructive) {
                pushUndo()
                project.walls.removeAll { $0.id == wall.id }
                selectedWallID = nil
                onSave()
            } label: {
                Image(systemName: "trash")
                    .font(.subheadline)
                    .foregroundStyle(.red)
                    .padding(8)
                    .background(Color.red.opacity(0.15), in: Circle())
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))
    }

    private var toolDock: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(CAD2DTool.allCases) { tool in
                    Button {
                        activeTool = tool
                        draftStart = nil
                        draftEnd = nil
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: tool.icon)
                                .font(.system(size: 16, weight: .semibold))
                            Text(tool.rawValue)
                                .font(.system(size: 10, weight: .semibold))
                        }
                        .frame(minWidth: 68)
                        .padding(.vertical, 8)
                        .padding(.horizontal, 8)
                        .background(
                            activeTool == tool ? Theme.accent : Color.white.opacity(0.1),
                            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                        )
                        .foregroundStyle(activeTool == tool ? .black : .white)
                    }
                }
            }
            .padding(6)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }

    // MARK: - Coordinate Mapping

    private func toScreen(_ pt: Point2D, center: CGPoint) -> CGPoint {
        CGPoint(
            x: center.x + offset.width + CGFloat(pt.x) * scale,
            y: center.y + offset.height + CGFloat(pt.y) * scale
        )
    }

    private func toWorld(_ screen: CGPoint, center: CGPoint) -> Point2D {
        Point2D(
            x: Float((screen.x - center.x - offset.width) / scale),
            y: Float((screen.y - center.y - offset.height) / scale)
        )
    }

    private func snappedWorld(_ screen: CGPoint, center: CGPoint) -> Point2D {
        let raw = toWorld(screen, center: center)
        let vertices = project.walls.flatMap { [$0.start, $0.end] }
        let snapped = GeometryMath.snapPoint(raw, to: vertices, threshold: 0.25)
        if snapped != raw { return snapped }
        return Point2D(x: GeometryMath.snapToGrid(raw.x, step: 0.05), y: GeometryMath.snapToGrid(raw.y, step: 0.05))
    }

    private func fitToScreen(size: CGSize) {
        let bounds = project.boundingBox2D()
        let spanX = max(1.0, CGFloat(bounds.max.x - bounds.min.x))
        let spanY = max(1.0, CGFloat(bounds.max.y - bounds.min.y))
        let fitScale = min((size.width * 0.65) / spanX, (size.height * 0.55) / spanY)
        scale = max(20, min(140, fitScale))
        lastScale = scale

        let midX = CGFloat(bounds.min.x + bounds.max.x) * 0.5
        let midY = CGFloat(bounds.min.y + bounds.max.y) * 0.5
        offset = CGSize(width: -midX * scale, height: -midY * scale)
        lastOffset = offset
    }

    // MARK: - Gestures

    private func handleDragChanged(_ value: DragGesture.Value, center: CGPoint) {
        switch activeTool {
        case .panSelect:
            offset = CGSize(
                width: lastOffset.width + value.translation.width,
                height: lastOffset.height + value.translation.height
            )
        case .drawWall, .measure:
            if draftStart == nil {
                draftStart = snappedWorld(value.startLocation, center: center)
            }
            draftEnd = snappedWorld(value.location, center: center)
        case .addDoor, .addWindow, .annotate:
            break
        }
    }

    private func handleDragEnded(_ value: DragGesture.Value, center: CGPoint) {
        switch activeTool {
        case .panSelect:
            lastOffset = offset
            let distMoved = hypot(value.translation.width, value.translation.height)
            if distMoved < 6 {
                let tapWorld = toWorld(value.location, center: center)
                selectedWallID = nearestWall(to: tapWorld, maxDist: 0.35)?.id
            }
        case .drawWall:
            if let s = draftStart, let e = draftEnd, s.distance(to: e) > 0.15 {
                pushUndo()
                project.walls.append(WallSegment(start: s, end: e, height: project.ceilingHeight))
                onSave()
            }
            draftStart = nil
            draftEnd = nil
        case .measure:
            if let s = draftStart, let e = draftEnd, s.distance(to: e) > 0.10 {
                pushUndo()
                project.measurements.append(
                    MeasurementLine(
                        start: Point3D(x: s.x, y: 0, z: s.y),
                        end: Point3D(x: e.x, y: 0, z: e.y)
                    )
                )
                onSave()
            }
            draftStart = nil
            draftEnd = nil
        case .addDoor:
            placeOpening(kind: .door, at: value.location, center: center)
        case .addWindow:
            placeOpening(kind: .window, at: value.location, center: center)
        case .annotate:
            let pt = toWorld(value.location, center: center)
            pushUndo()
            project.annotations.append(
                AnnotationPin(
                    position: Point3D(x: pt.x, y: 0, z: pt.y),
                    title: "Note \(project.annotations.count + 1)",
                    note: "CAD Pin"
                )
            )
            onSave()
        }
    }

    private func placeOpening(kind: OpeningKind, at screenPoint: CGPoint, center: CGPoint) {
        let pt = toWorld(screenPoint, center: center)
        let wall = nearestWall(to: pt, maxDist: 0.6)
        let angle = wall?.angleRadians ?? 0
        let width: Float = (kind == .door) ? 0.90 : 1.20
        let height: Float = (kind == .door) ? 2.10 : 1.10
        pushUndo()
        project.openings.append(
            OpeningItem(kind: kind, center: pt, width: width, height: height, angleRadians: angle)
        )
        onSave()
    }

    private func nearestWall(to point: Point2D, maxDist: Float) -> WallSegment? {
        var best: (WallSegment, Float)?
        for wall in project.walls {
            let d = pointToSegmentDistance(point, wall.start, wall.end)
            if d <= maxDist && (best == nil || d < best!.1) {
                best = (wall, d)
            }
        }
        return best?.0
    }

    private func pointToSegmentDistance(_ p: Point2D, _ a: Point2D, _ b: Point2D) -> Float {
        let dx = b.x - a.x
        let dy = b.y - a.y
        let lenSq = dx * dx + dy * dy
        if lenSq == 0 { return p.distance(to: a) }
        let t = max(0, min(1, ((p.x - a.x) * dx + (p.y - a.y) * dy) / lenSq))
        let proj = Point2D(x: a.x + t * dx, y: a.y + t * dy)
        return p.distance(to: proj)
    }

    private func pushUndo() {
        undoStack.append(project)
        if undoStack.count > 20 { undoStack.removeFirst() }
    }

    // MARK: - Canvas Drawing

    private func drawGrid(ctx: inout GraphicsContext, size: CGSize, center: CGPoint) {
        let minorColor = blueprintMode ? Color.white.opacity(0.06) : Color.black.opacity(0.06)
        let majorColor = blueprintMode ? Color.white.opacity(0.14) : Color.black.opacity(0.14)
        let stepMeters: CGFloat = 0.5
        let stepPx = stepMeters * scale
        guard stepPx >= 6 else { return }

        let originX = (center.x + offset.width).truncatingRemainder(dividingBy: stepPx)
        let originY = (center.y + offset.height).truncatingRemainder(dividingBy: stepPx)

        var x = originX
        var idx = 0
        while x < size.width {
            var path = Path()
            path.move(to: CGPoint(x: x, y: 0))
            path.addLine(to: CGPoint(x: x, y: size.height))
            ctx.stroke(path, with: .color(idx % 2 == 0 ? majorColor : minorColor), lineWidth: 0.75)
            x += stepPx
            idx += 1
        }

        var y = originY
        idx = 0
        while y < size.height {
            var path = Path()
            path.move(to: CGPoint(x: 0, y: y))
            path.addLine(to: CGPoint(x: size.width, y: y))
            ctx.stroke(path, with: .color(idx % 2 == 0 ? majorColor : minorColor), lineWidth: 0.75)
            y += stepPx
            idx += 1
        }
    }

    private func drawFloorFill(ctx: inout GraphicsContext, center: CGPoint) {
        guard project.walls.count >= 3 else { return }
        var vertices: [Point2D] = []
        for wall in project.walls {
            if !vertices.contains(where: { $0.distance(to: wall.start) < 0.15 }) { vertices.append(wall.start) }
            if !vertices.contains(where: { $0.distance(to: wall.end) < 0.15 }) { vertices.append(wall.end) }
        }
        guard vertices.count >= 3 else { return }
        let cx = vertices.map(\.x).reduce(0, +) / Float(vertices.count)
        let cy = vertices.map(\.y).reduce(0, +) / Float(vertices.count)
        let sorted = vertices.sorted { atan2($0.y - cy, $0.x - cx) < atan2($1.y - cy, $1.x - cx) }

        var path = Path()
        for (i, v) in sorted.enumerated() {
            let sp = toScreen(v, center: center)
            if i == 0 { path.move(to: sp) } else { path.addLine(to: sp) }
        }
        path.closeSubpath()
        ctx.fill(path, with: .color(blueprintMode ? Theme.accent.opacity(0.06) : Color.blue.opacity(0.05)))
    }

    private func drawWalls(ctx: inout GraphicsContext, center: CGPoint) {
        for wall in project.walls {
            let p1 = toScreen(wall.start, center: center)
            let p2 = toScreen(wall.end, center: center)
            var path = Path()
            path.move(to: p1)
            path.addLine(to: p2)

            let isSelected = wall.id == selectedWallID
            let strokeWidth = max(4, CGFloat(wall.thickness) * scale)
            let wallColor: Color = isSelected ? .yellow : (blueprintMode ? .white : .black)
            ctx.stroke(path, with: .color(wallColor), style: StrokeStyle(lineWidth: strokeWidth, lineCap: .square))

            // Endpoints
            for pt in [p1, p2] {
                let rect = CGRect(x: pt.x - 3.5, y: pt.y - 3.5, width: 7, height: 7)
                ctx.fill(Path(ellipseIn: rect), with: .color(Theme.accent))
            }

            if showDimensions && wall.length > 0.25 {
                let mid = CGPoint(x: (p1.x + p2.x) * 0.5, y: (p1.y + p2.y) * 0.5)
                let label = Text(unit.formatLength(wall.length))
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundColor(blueprintMode ? Theme.accent : .blue)
                ctx.draw(label, at: CGPoint(x: mid.x, y: mid.y - 12))
            }
        }
    }

    private func drawOpenings(ctx: inout GraphicsContext, center: CGPoint) {
        for item in project.openings {
            let c = toScreen(item.center, center: center)
            let halfW = CGFloat(item.width) * scale * 0.5
            let dx = cos(CGFloat(item.angleRadians)) * halfW
            let dy = sin(CGFloat(item.angleRadians)) * halfW
            let p1 = CGPoint(x: c.x - dx, y: c.y - dy)
            let p2 = CGPoint(x: c.x + dx, y: c.y + dy)

            var gap = Path()
            gap.move(to: p1)
            gap.addLine(to: p2)
            ctx.stroke(gap, with: .color(blueprintMode ? Theme.blueprintBg : .white), lineWidth: 8)

            switch item.kind {
            case .door:
                // Door leaf + swing arc
                let normalX = -sin(CGFloat(item.angleRadians)) * (halfW * 2)
                let normalY = cos(CGFloat(item.angleRadians)) * (halfW * 2)
                let swingTip = CGPoint(x: p1.x + normalX, y: p1.y + normalY)
                var leaf = Path()
                leaf.move(to: p1)
                leaf.addLine(to: swingTip)
                ctx.stroke(leaf, with: .color(Color.orange), lineWidth: 2)

                var arc = Path()
                arc.addArc(
                    center: p1,
                    radius: halfW * 2,
                    startAngle: .radians(Double(item.angleRadians)),
                    endAngle: .radians(Double(item.angleRadians) + .pi * 0.5),
                    clockwise: false
                )
                ctx.stroke(arc, with: .color(Color.orange.opacity(0.65)), style: StrokeStyle(lineWidth: 1.2, dash: [4, 3]))
            case .window:
                ctx.stroke(gap, with: .color(Theme.accent), lineWidth: 3)
            case .opening, .stair:
                ctx.stroke(gap, with: .color(Color.gray), style: StrokeStyle(lineWidth: 2, dash: [4, 4]))
            }
        }
    }

    private func drawFurniture(ctx: inout GraphicsContext, center: CGPoint) {
        for item in project.furniture {
            let c = toScreen(item.center.floorPlan2D, center: center)
            let w = CGFloat(item.dimensions.x) * scale
            let h = CGFloat(item.dimensions.z) * scale
            var rectPath = Path(CGRect(x: -w * 0.5, y: -h * 0.5, width: w, height: h))
            let transform = CGAffineTransform(translationX: c.x, y: c.y)
                .rotated(by: CGFloat(item.yawRadians))
            rectPath = rectPath.applying(transform)

            ctx.fill(rectPath, with: .color(Theme.accent.opacity(0.12)))
            ctx.stroke(rectPath, with: .color(Theme.accent.opacity(0.55)), lineWidth: 1.2)

            let text = Text(item.label)
                .font(.system(size: 9, weight: .medium, design: .monospaced))
                .foregroundColor(blueprintMode ? .white.opacity(0.7) : .black.opacity(0.7))
            ctx.draw(text, at: c)
        }
    }

    private func drawMeasurements(ctx: inout GraphicsContext, center: CGPoint) {
        for m in project.measurements {
            let p1 = toScreen(m.start.floorPlan2D, center: center)
            let p2 = toScreen(m.end.floorPlan2D, center: center)
            var path = Path()
            path.move(to: p1)
            path.addLine(to: p2)
            ctx.stroke(path, with: .color(.green), style: StrokeStyle(lineWidth: 2, dash: [5, 3]))

            let mid = CGPoint(x: (p1.x + p2.x) * 0.5, y: (p1.y + p2.y) * 0.5)
            let label = Text(unit.formatLength(m.distanceMeters))
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundColor(.green)
            ctx.draw(label, at: CGPoint(x: mid.x, y: mid.y - 10))
        }
    }

    private func drawAnnotations(ctx: inout GraphicsContext, center: CGPoint) {
        for pin in project.annotations {
            let p = toScreen(pin.position.floorPlan2D, center: center)
            let circle = Path(ellipseIn: CGRect(x: p.x - 5, y: p.y - 5, width: 10, height: 10))
            ctx.fill(circle, with: .color(.orange))
            let txt = Text(pin.title)
                .font(.system(size: 10, weight: .semibold))
                .foregroundColor(.orange)
            ctx.draw(txt, at: CGPoint(x: p.x, y: p.y - 14))
        }
    }

    private func drawDraft(ctx: inout GraphicsContext, center: CGPoint) {
        guard let s = draftStart, let e = draftEnd else { return }
        let p1 = toScreen(s, center: center)
        let p2 = toScreen(e, center: center)
        var path = Path()
        path.move(to: p1)
        path.addLine(to: p2)
        ctx.stroke(path, with: .color(Theme.accent), style: StrokeStyle(lineWidth: 3, dash: [6, 4]))

        let dist = s.distance(to: e)
        let mid = CGPoint(x: (p1.x + p2.x) * 0.5, y: (p1.y + p2.y) * 0.5)
        let label = Text(unit.formatLength(dist))
            .font(.system(size: 12, weight: .bold, design: .monospaced))
            .foregroundColor(.yellow)
        ctx.draw(label, at: CGPoint(x: mid.x, y: mid.y - 16))
    }
}
