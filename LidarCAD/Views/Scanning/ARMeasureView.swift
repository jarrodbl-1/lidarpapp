import SwiftUI
import ARKit
import RealityKit

struct ARMeasureView: View {
    @Environment(\.dismiss) private var dismiss
    let store: ProjectStore
    var targetProject: ScanProject?
    let onMeasurementsSaved: (ScanProject) -> Void

    @State private var controller = ARMeasureController()
    @State private var placedPoints: [Point3D] = []
    @State private var completedLines: [MeasurementLine] = []
    @State private var liveDistance: Float?
    @State private var isAreaMode = false
    @State private var isSupported = ARWorldTrackingConfiguration.isSupported

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if isSupported {
                ARMeasureRepresentable(controller: controller)
                    .ignoresSafeArea()

                // Precision Center Reticle
                Circle()
                    .strokeBorder(Theme.accent, lineWidth: 2)
                    .frame(width: 26, height: 26)
                    .overlay(
                        Circle()
                            .fill(Theme.accent)
                            .frame(width: 5, height: 5)
                    )
            } else {
                unsupportedView
            }

            VStack {
                topHUD
                Spacer()
                if let live = liveDistance {
                    Text(store.unit.formatLength(live))
                        .font(.system(size: 28, weight: .bold, design: .monospaced))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 8)
                        .background(Theme.accent, in: Capsule())
                        .shadow(color: Theme.accent.opacity(0.45), radius: 12)
                }
                Spacer()
                bottomControls
            }
            .padding()
        }
        .preferredColorScheme(.dark)
        .onAppear {
            controller.onLiveDistance = { dist in
                liveDistance = dist
            }
        }
    }

    private var topHUD: some View {
        HStack(spacing: 12) {
            Button {
                controller.pause()
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(.ultraThinMaterial, in: Circle())
            }

            VStack(alignment: .leading, spacing: 2) {
                Text("AR LASER MEASURE")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(Theme.accent)
                Text(placedPoints.isEmpty ? "Aim reticle and tap + to drop start pin" : "Aim at target and tap + to measure")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.85))
            }

            Spacer()

            Button {
                store.unit = store.unit == .imperial ? .metric : .imperial
            } label: {
                Text(store.unit.shortLabel)
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(Theme.accent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.white.opacity(0.1), in: Capsule())
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var bottomControls: some View {
        VStack(spacing: 10) {
            if !completedLines.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(completedLines) { line in
                            Text(store.unit.formatLength(line.distanceMeters))
                                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(Color.white.opacity(0.12), in: Capsule())
                        }
                    }
                }
            }

            HStack(spacing: 12) {
                Button {
                    placedPoints.removeAll()
                    completedLines.removeAll()
                    liveDistance = nil
                    controller.reset()
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.headline)
                        .frame(width: 50, height: 50)
                        .background(.ultraThinMaterial, in: Circle())
                        .foregroundStyle(.white)
                }

                if isSupported {
                    Button {
                        dropPin()
                    } label: {
                        Label(placedPoints.count % 2 == 0 ? "Drop Start Pin" : "Drop End Pin", systemImage: "plus.circle.fill")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(Theme.accent, in: RoundedRectangle(cornerRadius: 14))
                            .foregroundStyle(.black)
                    }
                }

                Button {
                    saveMeasurements()
                } label: {
                    Label("Save", systemImage: "checkmark")
                        .font(.headline)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 14)
                        .background(completedLines.isEmpty ? Color.white.opacity(0.15) : Color.green, in: RoundedRectangle(cornerRadius: 14))
                        .foregroundStyle(completedLines.isEmpty ? .white.opacity(0.5) : .black)
                }
                .disabled(completedLines.isEmpty)
            }
        }
    }

    private var unsupportedView: some View {
        VStack(spacing: 16) {
            Image(systemName: "ruler")
                .font(.system(size: 52))
                .foregroundStyle(Theme.accent)
            Text("ARKit Camera Unavailable")
                .font(.title3.bold())
                .foregroundStyle(.white)
            Text("AR Laser Measure requires a physical iOS device camera. You can still measure any distance in the 2D Floor Plan and 3D CAD Studio.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 28)
        }
    }

    private func dropPin() {
        guard let hit = controller.raycastCenter() else { return }
        let pt = Point3D(hit)
        placedPoints.append(pt)
        controller.addVisualPin(at: hit)

        if placedPoints.count % 2 == 0 {
            let start = placedPoints[placedPoints.count - 2]
            let end = placedPoints[placedPoints.count - 1]
            let line = MeasurementLine(start: start, end: end)
            completedLines.append(line)
            controller.addVisualLine(from: start.simd, to: end.simd)
            controller.activeStartPoint = nil
            liveDistance = nil
        } else {
            controller.activeStartPoint = hit
        }
    }

    private func saveMeasurements() {
        var project = targetProject ?? ScanProject(
            name: "AR Measure \(DateFormatter.shortStamp.string(from: Date()))",
            scanMode: .arMeasure
        )
        project.measurements.append(contentsOf: completedLines)
        // Also convert measurements into guide walls if project had no walls
        if project.walls.isEmpty {
            for (idx, m) in completedLines.enumerated() {
                project.walls.append(
                    WallSegment(
                        start: m.start.floorPlan2D,
                        end: m.end.floorPlan2D,
                        height: 2.6,
                        thickness: 0.10,
                        label: "M\(idx + 1)"
                    )
                )
            }
        }
        store.save(project)
        controller.pause()
        onMeasurementsSaved(project)
        dismiss()
    }
}

@MainActor
final class ARMeasureController: NSObject, ARSessionDelegate {
    weak var arView: ARView?
    var activeStartPoint: SIMD3<Float>?
    var onLiveDistance: ((Float?) -> Void)?
    private var rootAnchor = AnchorEntity(world: .zero)

    func pause() {
        arView?.session.pause()
    }

    func reset() {
        rootAnchor.children.removeAll()
        activeStartPoint = nil
    }

    func raycastCenter() -> SIMD3<Float>? {
        guard let arView else { return nil }
        let center = CGPoint(x: arView.bounds.midX, y: arView.bounds.midY)
        if let hit = arView.raycast(from: center, allowing: .estimatedPlane, alignment: .any).first {
            let col = hit.worldTransform.columns.3
            return SIMD3<Float>(col.x, col.y, col.z)
        }
        return nil
    }

    func addVisualPin(at position: SIMD3<Float>) {
        guard let arView else { return }
        if rootAnchor.parent == nil {
            arView.scene.addAnchor(rootAnchor)
        }
        let sphere = ModelEntity(
            mesh: .generateSphere(radius: 0.015),
            materials: [SimpleMaterial(color: .cyan, isMetallic: false)]
        )
        sphere.position = position
        rootAnchor.addChild(sphere)
    }

    func addVisualLine(from start: SIMD3<Float>, to end: SIMD3<Float>) {
        let dist = simd_distance(start, end)
        guard dist > 0.005 else { return }
        let mid = (start + end) * 0.5
        let box = ModelEntity(
            mesh: .generateBox(size: [0.008, 0.008, dist]),
            materials: [SimpleMaterial(color: .cyan, isMetallic: false)]
        )
        box.position = mid
        box.look(at: end, from: mid, relativeTo: nil)
        rootAnchor.addChild(box)
    }

    nonisolated func session(_ session: ARSession, didUpdate frame: ARFrame) {
        Task { @MainActor in
            guard let start = self.activeStartPoint, let current = self.raycastCenter() else {
                return
            }
            self.onLiveDistance?(simd_distance(start, current))
        }
    }
}

struct ARMeasureRepresentable: UIViewRepresentable {
    let controller: ARMeasureController

    func makeUIView(context: Context) -> ARView {
        let arView = ARView(frame: .zero)
        arView.session.delegate = controller
        controller.arView = arView

        let config = ARWorldTrackingConfiguration()
        config.planeDetection = [.horizontal, .vertical]
        if ARWorldTrackingConfiguration.supportsSceneReconstruction(.mesh) {
            config.sceneReconstruction = .mesh
        }
        arView.session.run(config)
        return arView
    }

    func updateUIView(_ uiView: ARView, context: Context) {}
}
