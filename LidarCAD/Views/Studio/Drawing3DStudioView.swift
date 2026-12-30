import SwiftUI
import SceneKit
import ModelIO
import SceneKit.ModelIO

enum Studio3DTool: String, CaseIterable, Identifiable {
    case orbit = "Orbit"
    case drawLine = "3D Draw"
    case extrudeBox = "3D Block"
    case measure = "3D Measure"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .orbit: return "rotate.3d"
        case .drawLine: return "scribble.variable"
        case .extrudeBox: return "cube"
        case .measure: return "ruler"
        }
    }
}

enum Studio3DRenderStyle: String, CaseIterable, Identifiable {
    case architectural = "Architectural"
    case wireframe = "Blueprint Wire"
    case clay = "Clay Model"

    var id: String { rawValue }
}

struct Drawing3DStudioView: View {
    @Binding var project: ScanProject
    let store: ProjectStore
    let onSave: () -> Void

    @State private var activeTool: Studio3DTool = .orbit
    @State private var renderStyle: Studio3DRenderStyle = .architectural
    @State private var activeStrokePoints: [Point3D] = []
    @State private var lastMeasureText: String?

    var body: some View {
        ZStack {
            Scene3DRepresentable(
                project: project,
                meshURL: store.assetURL(for: project.objFilename),
                renderStyle: renderStyle,
                activeTool: activeTool,
                activeStrokePoints: activeStrokePoints,
                onFloorTap: handle3DTap
            )
            .ignoresSafeArea()

            VStack {
                topBar
                Spacer()
                if let lastMeasureText {
                    Text(lastMeasureText)
                        .font(.system(size: 14, weight: .bold, design: .monospaced))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .background(Theme.accent, in: Capsule())
                }
                bottomDock
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
        }
    }

    private var topBar: some View {
        HStack {
            Menu {
                ForEach(Studio3DRenderStyle.allCases) { style in
                    Button {
                        renderStyle = style
                    } label: {
                        Label(style.rawValue, systemImage: renderStyle == style ? "checkmark" : "cube")
                    }
                }
            } label: {
                Label(renderStyle.rawValue, systemImage: "cube.transparent")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(.ultraThinMaterial, in: Capsule())
            }

            Spacer()

            if !activeStrokePoints.isEmpty {
                Button("Finish 3D Stroke") {
                    finalizeStroke()
                }
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(.black)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Theme.accent, in: Capsule())
            }
        }
    }

    private var bottomDock: some View {
        HStack(spacing: 8) {
            ForEach(Studio3DTool.allCases) { tool in
                Button {
                    if activeTool != tool {
                        activeStrokePoints.removeAll()
                        activeTool = tool
                    }
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: tool.icon)
                            .font(.system(size: 16, weight: .semibold))
                        Text(tool.rawValue)
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(
                        activeTool == tool ? Theme.accent : Color.white.opacity(0.1),
                        in: RoundedRectangle(cornerRadius: 12)
                    )
                    .foregroundStyle(activeTool == tool ? .black : .white)
                }
            }
        }
        .padding(6)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
    }

    private func handle3DTap(at point: Point3D) {
        switch activeTool {
        case .orbit:
            break
        case .drawLine:
            activeStrokePoints.append(point)
        case .extrudeBox:
            let stroke = Drawing3DStroke(
                kind: .extrudedBox,
                points: [point],
                height: 0.9,
                colorHex: "#00E5FF",
                label: "3D Block"
            )
            project.drawings3D.append(stroke)
            onSave()
        case .measure:
            activeStrokePoints.append(point)
            if activeStrokePoints.count == 2 {
                let a = activeStrokePoints[0]
                let b = activeStrokePoints[1]
                let line = MeasurementLine(start: a, end: b)
                project.measurements.append(line)
                lastMeasureText = "3D Distance: \(store.unit.formatLength(line.distanceMeters))"
                activeStrokePoints.removeAll()
                onSave()
            }
        }
    }

    private func finalizeStroke() {
        guard activeStrokePoints.count >= 2 else {
            activeStrokePoints.removeAll()
            return
        }
        project.drawings3D.append(
            Drawing3DStroke(kind: .polyline, points: activeStrokePoints)
        )
        activeStrokePoints.removeAll()
        onSave()
    }
}

struct Scene3DRepresentable: UIViewRepresentable {
    let project: ScanProject
    let meshURL: URL?
    let renderStyle: Studio3DRenderStyle
    let activeTool: Studio3DTool
    let activeStrokePoints: [Point3D]
    let onFloorTap: (Point3D) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onFloorTap: onFloorTap)
    }

    func makeUIView(context: Context) -> SCNView {
        let scnView = SCNView()
        scnView.backgroundColor = UIColor(red: 0.04, green: 0.06, blue: 0.09, alpha: 1.0)
        scnView.allowsCameraControl = true
        scnView.autoenablesDefaultLighting = true
        scnView.antialiasingMode = .multisampling4X

        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap(_:)))
        scnView.addGestureRecognizer(tap)
        context.coordinator.scnView = scnView

        let scene = buildScene()
        scnView.scene = scene
        return scnView
    }

    func updateUIView(_ uiView: SCNView, context: Context) {
        context.coordinator.onFloorTap = onFloorTap
        context.coordinator.activeTool = activeTool
        uiView.allowsCameraControl = (activeTool == .orbit)
        uiView.scene = buildScene()
    }

    private func buildScene() -> SCNScene {
        let scene = SCNScene()

        // Camera
        let cameraNode = SCNNode()
        cameraNode.camera = SCNCamera()
        cameraNode.camera?.zNear = 0.05
        cameraNode.camera?.zFar = 200
        let bounds = project.boundingBox2D()
        let cx = (bounds.min.x + bounds.max.x) * 0.5
        let cz = (bounds.min.y + bounds.max.y) * 0.5
        let span = max(4.0, max(bounds.max.x - bounds.min.x, bounds.max.y - bounds.min.y))
        cameraNode.position = SCNVector3(cx + span * 0.7, span * 0.85, cz + span * 0.9)
        cameraNode.look(at: SCNVector3(cx, 0.8, cz))
        scene.rootNode.addChildNode(cameraNode)

        // Floor Grid Plane
        let floorGeo = SCNFloor()
        floorGeo.reflectivity = 0.05
        let floorMat = SCNMaterial()
        floorMat.diffuse.contents = UIColor(red: 0.07, green: 0.10, blue: 0.15, alpha: 1.0)
        floorGeo.materials = [floorMat]
        let floorNode = SCNNode(geometry: floorGeo)
        floorNode.name = "CAD_FLOOR"
        scene.rootNode.addChildNode(floorNode)

        let wireframe = (renderStyle == .wireframe)

        // Walls
        for wall in project.walls {
            let len = CGFloat(wall.length)
            guard len > 0.05 else { continue }
            let box = SCNBox(
                width: len,
                height: CGFloat(wall.height),
                length: CGFloat(wall.thickness),
                chamferRadius: 0.005
            )
            let mat = SCNMaterial()
            switch renderStyle {
            case .architectural:
                mat.diffuse.contents = UIColor(white: 0.88, alpha: 0.92)
            case .wireframe:
                mat.diffuse.contents = UIColor.cyan.withAlphaComponent(0.35)
                mat.fillMode = .lines
            case .clay:
                mat.diffuse.contents = UIColor(white: 0.96, alpha: 1.0)
            }
            box.materials = [mat]
            let node = SCNNode(geometry: box)
            let mid = wall.midpoint
            node.position = SCNVector3(mid.x, wall.height * 0.5, mid.y)
            node.eulerAngles.y = -wall.angleRadians
            scene.rootNode.addChildNode(node)
        }

        // Openings (Doors & Windows)
        for item in project.openings {
            let box = SCNBox(
                width: CGFloat(item.width),
                height: CGFloat(item.height),
                length: 0.18,
                chamferRadius: 0
            )
            let mat = SCNMaterial()
            if item.kind == .door {
                mat.diffuse.contents = UIColor.systemOrange.withAlphaComponent(0.75)
            } else {
                mat.diffuse.contents = UIColor.cyan.withAlphaComponent(0.45)
            }
            if wireframe { mat.fillMode = .lines }
            box.materials = [mat]
            let node = SCNNode(geometry: box)
            node.position = SCNVector3(item.center.x, item.sillHeight + item.height * 0.5, item.center.y)
            node.eulerAngles.y = -item.angleRadians
            scene.rootNode.addChildNode(node)
        }

        // Furniture
        for obj in project.furniture {
            let box = SCNBox(
                width: CGFloat(max(0.2, obj.dimensions.x)),
                height: CGFloat(max(0.2, obj.dimensions.y)),
                length: CGFloat(max(0.2, obj.dimensions.z)),
                chamferRadius: 0.02
            )
            let mat = SCNMaterial()
            mat.diffuse.contents = UIColor(red: 0.0, green: 0.85, blue: 1.0, alpha: 0.28)
            if wireframe { mat.fillMode = .lines }
            box.materials = [mat]
            let node = SCNNode(geometry: box)
            node.position = SCNVector3(obj.center.x, max(obj.dimensions.y * 0.5, obj.center.y), obj.center.z)
            node.eulerAngles.y = -obj.yawRadians
            scene.rootNode.addChildNode(node)
        }

        // Captured OBJ Mesh if available
        if let meshURL, let assetScene = try? SCNScene(url: meshURL, options: nil) {
            for child in assetScene.rootNode.childNodes {
                if wireframe {
                    child.geometry?.materials.forEach { $0.fillMode = .lines }
                }
                scene.rootNode.addChildNode(child.clone())
            }
        }

        // Custom 3D Drawings
        for stroke in project.drawings3D {
            switch stroke.kind {
            case .extrudedBox:
                if let p = stroke.points.first {
                    let box = SCNBox(width: 0.6, height: CGFloat(stroke.height), length: 0.6, chamferRadius: 0.02)
                    let mat = SCNMaterial()
                    mat.diffuse.contents = UIColor.cyan.withAlphaComponent(0.65)
                    box.materials = [mat]
                    let node = SCNNode(geometry: box)
                    node.position = SCNVector3(p.x, stroke.height * 0.5, p.z)
                    scene.rootNode.addChildNode(node)
                }
            case .polyline, .polygon:
                addPolylineNode(points: stroke.points, color: .cyan, to: scene.rootNode)
            }
        }

        if activeStrokePoints.count >= 2 {
            addPolylineNode(points: activeStrokePoints, color: .yellow, to: scene.rootNode)
        }

        // 3D Measurements
        for m in project.measurements {
            addPolylineNode(points: [m.start, m.end], color: .systemGreen, to: scene.rootNode)
        }

        return scene
    }

    private func addPolylineNode(points: [Point3D], color: UIColor, to root: SCNNode) {
        guard points.count >= 2 else { return }
        for i in 0..<(points.count - 1) {
            let a = points[i].simd
            let b = points[i + 1].simd
            let dist = simd_distance(a, b)
            guard dist > 0.01 else { continue }
            let cyl = SCNCylinder(radius: 0.018, height: CGFloat(dist))
            let mat = SCNMaterial()
            mat.diffuse.contents = color
            cyl.materials = [mat]
            let node = SCNNode(geometry: cyl)
            let mid = (a + b) * 0.5
            node.position = SCNVector3(mid.x, mid.y + 0.03, mid.z)
            node.simdOrientation = simd_quatf(from: SIMD3<Float>(0, 1, 0), to: simd_normalize(b - a))
            root.addChildNode(node)
        }
    }

    @MainActor
    final class Coordinator: NSObject {
        weak var scnView: SCNView?
        var activeTool: Studio3DTool = .orbit
        var onFloorTap: (Point3D) -> Void

        init(onFloorTap: @escaping (Point3D) -> Void) {
            self.onFloorTap = onFloorTap
        }

        @objc func handleTap(_ gesture: UITapGestureRecognizer) {
            guard activeTool != .orbit, let scnView else { return }
            let loc = gesture.location(in: scnView)
            let hits = scnView.hitTest(loc, options: [.searchMode: SCNHitTestSearchMode.all.rawValue])
            if let hit = hits.first {
                let c = hit.worldCoordinates
                onFloorTap(Point3D(x: c.x, y: max(0, c.y), z: c.z))
            }
        }
    }
}
