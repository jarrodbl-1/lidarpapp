import SwiftUI
import ARKit
import RealityKit

struct ARMeshScannerView: View {
    @Environment(\.dismiss) private var dismiss
    let store: ProjectStore
    let onProjectSaved: (ScanProject) -> Void

    @State private var scanName = "3D Mesh \(DateFormatter.shortStamp.string(from: Date()))"
    @State private var anchorCount = 0
    @State private var vertexCount = 0
    @State private var isMeshEnabled = true
    @State private var isSaving = false
    @State private var controller = ARMeshController()

    private var supportsLidarMesh: Bool {
        ARWorldTrackingConfiguration.supportsSceneReconstruction(.meshWithClassification) ||
        ARWorldTrackingConfiguration.supportsSceneReconstruction(.mesh)
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if supportsLidarMesh {
                ARMeshViewRepresentable(
                    controller: controller,
                    showMeshOverlay: $isMeshEnabled,
                    onStatsUpdate: { anchors, verts in
                        anchorCount = anchors
                        vertexCount = verts
                    }
                )
                .ignoresSafeArea()
            } else {
                unsupportedView
            }

            VStack {
                topHUD
                Spacer()
                if supportsLidarMesh {
                    bottomControls
                }
            }
            .padding()
        }
        .preferredColorScheme(.dark)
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
                Text("SCAN ANYTHING • 3D MESH")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(Theme.accent)
                Text("Move around object or space to reconstruct 3D mesh")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.85))
                    .lineLimit(1)
            }

            Spacer()

            HStack(spacing: 8) {
                HUDStatBadge(label: "MESHES", value: "\(anchorCount)")
                HUDStatBadge(label: "VERTS", value: formatCompact(vertexCount))
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var bottomControls: some View {
        HStack(spacing: 12) {
            Button {
                isMeshEnabled.toggle()
            } label: {
                Label(isMeshEnabled ? "Wireframe On" : "Wireframe Off", systemImage: "grid")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 14)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))
                    .foregroundStyle(isMeshEnabled ? Theme.accent : .white)
            }

            Button {
                saveMeshProject()
            } label: {
                if isSaving {
                    ProgressView().tint(.black)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Theme.accent, in: RoundedRectangle(cornerRadius: 14))
                } else {
                    Label("Save 3D Mesh (.OBJ)", systemImage: "cube.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Theme.accent, in: RoundedRectangle(cornerRadius: 14))
                        .foregroundStyle(.black)
                }
            }
            .disabled(isSaving || anchorCount == 0)
        }
    }

    private var unsupportedView: some View {
        VStack(spacing: 18) {
            Image(systemName: "cube.transparent")
                .font(.system(size: 56))
                .foregroundStyle(Theme.accent)
            Text("LiDAR Scene Reconstruction Unavailable")
                .font(.title3.bold())
                .foregroundStyle(.white)
            Text("Live 3D mesh scanning requires a LiDAR-equipped iPhone Pro or iPad Pro. You can generate a sample 3D object/workshop scan to test 3D viewing, measurement, and OBJ export.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 28)

            Button {
                let sample = SampleDataFactory.makeWorkshopObjectScan(customName: scanName)
                store.save(sample)
                onProjectSaved(sample)
                dismiss()
            } label: {
                Label("Create Sample 3D Scan", systemImage: "sparkles")
                    .font(.headline)
                    .padding(.horizontal, 22)
                    .padding(.vertical, 14)
                    .background(Theme.accent, in: RoundedRectangle(cornerRadius: 14))
                    .foregroundStyle(.black)
            }
        }
    }

    private func formatCompact(_ n: Int) -> String {
        if n >= 1000 {
            return String(format: "%.1fk", Double(n) / 1000.0)
        }
        return "\(n)"
    }

    private func saveMeshProject() {
        isSaving = true
        let asset = store.newAssetURL(extension: "obj")
        let result = controller.exportOBJ(to: asset.url)

        var project = ScanProject(
            name: scanName,
            scanMode: .lidarMesh,
            walls: result.boundingWalls,
            furniture: result.boundingObjects,
            objFilename: result.exported ? asset.filename : nil,
            notes: "Captured \(vertexCount) LiDAR vertices across \(anchorCount) mesh anchors."
        )
        project.annotations.append(
            AnnotationPin(
                position: .zero,
                title: "Mesh Origin",
                note: "\(vertexCount) vertices captured"
            )
        )
        store.save(project)
        controller.pause()
        isSaving = false
        onProjectSaved(project)
        dismiss()
    }
}

@MainActor
final class ARMeshController: NSObject, ARSessionDelegate {
    weak var arView: ARView?
    var meshAnchors: [UUID: ARMeshAnchor] = [:]
    var onStatsUpdate: ((Int, Int) -> Void)?

    func pause() {
        arView?.session.pause()
    }

    nonisolated func session(_ session: ARSession, didAdd anchors: [ARAnchor]) {
        updateAnchors(anchors)
    }

    nonisolated func session(_ session: ARSession, didUpdate anchors: [ARAnchor]) {
        updateAnchors(anchors)
    }

    nonisolated private func updateAnchors(_ anchors: [ARAnchor]) {
        let meshes = anchors.compactMap { $0 as? ARMeshAnchor }
        guard !meshes.isEmpty else { return }
        Task { @MainActor in
            for m in meshes {
                self.meshAnchors[m.identifier] = m
            }
            let totalVerts = self.meshAnchors.values.reduce(0) { $0 + $1.geometry.vertices.count }
            self.onStatsUpdate?(self.meshAnchors.count, totalVerts)
        }
    }

    func exportOBJ(to url: URL) -> (exported: Bool, boundingWalls: [WallSegment], boundingObjects: [FurnitureObject]) {
        guard !meshAnchors.isEmpty else { return (false, [], []) }

        var objString = "# LidarCAD Pro LiDAR Mesh Export\n"
        var vertexOffset = 1
        var minBounds = SIMD3<Float>(repeating: .greatestFiniteMagnitude)
        var maxBounds = SIMD3<Float>(repeating: -.greatestFiniteMagnitude)

        for anchor in meshAnchors.values {
            let geometry = anchor.geometry
            let vertices = geometry.vertices
            let faces = geometry.faces
            let transform = anchor.transform

            for i in 0..<vertices.count {
                let ptr = vertices.buffer.contents().advanced(by: vertices.offset + i * vertices.stride)
                let localPos = ptr.assumingMemoryBound(to: SIMD3<Float>.self).pointee
                let world4 = transform * SIMD4<Float>(localPos, 1.0)
                let wp = SIMD3<Float>(world4.x, world4.y, world4.z)
                minBounds = simd_min(minBounds, wp)
                maxBounds = simd_max(maxBounds, wp)
                objString += String(format: "v %.4f %.4f %.4f\n", wp.x, wp.y, wp.z)
            }

            let indicesPerFace = faces.indexCountPerPrimitive
            for f in 0..<faces.count {
                var faceIndices: [Int] = []
                for k in 0..<indicesPerFace {
                    let byteOffset = (f * indicesPerFace + k) * faces.bytesPerIndex
                    let idxPtr = faces.buffer.contents().advanced(by: byteOffset)
                    let idx: Int
                    if faces.bytesPerIndex == 4 {
                        idx = Int(idxPtr.assumingMemoryBound(to: UInt32.self).pointee)
                    } else {
                        idx = Int(idxPtr.assumingMemoryBound(to: UInt16.self).pointee)
                    }
                    faceIndices.append(idx + vertexOffset)
                }
                if faceIndices.count == 3 {
                    objString += "f \(faceIndices[0]) \(faceIndices[1]) \(faceIndices[2])\n"
                }
            }
            vertexOffset += vertices.count
        }

        do {
            try objString.write(to: url, atomically: true, encoding: .utf8)
        } catch {
            return (false, [], [])
        }

        // Generate footprint bounding walls & object summary from captured mesh extents
        let p1 = Point2D(x: minBounds.x, y: minBounds.z)
        let p2 = Point2D(x: maxBounds.x, y: minBounds.z)
        let p3 = Point2D(x: maxBounds.x, y: maxBounds.z)
        let p4 = Point2D(x: minBounds.x, y: maxBounds.z)
        let h = max(0.5, maxBounds.y - minBounds.y)
        let walls = [
            WallSegment(start: p1, end: p2, height: h, thickness: 0.08, label: "Extent N"),
            WallSegment(start: p2, end: p3, height: h, thickness: 0.08, label: "Extent E"),
            WallSegment(start: p3, end: p4, height: h, thickness: 0.08, label: "Extent S"),
            WallSegment(start: p4, end: p1, height: h, thickness: 0.08, label: "Extent W")
        ]
        let center = (minBounds + maxBounds) * 0.5
        let dims = maxBounds - minBounds
        let obj = FurnitureObject(
            category: "ScannedMesh",
            center: Point3D(center),
            dimensions: Point3D(dims),
            yawRadians: 0,
            label: "Captured 3D Mesh"
        )
        return (true, walls, [obj])
    }
}

struct ARMeshViewRepresentable: UIViewRepresentable {
    let controller: ARMeshController
    @Binding var showMeshOverlay: Bool
    let onStatsUpdate: (Int, Int) -> Void

    func makeUIView(context: Context) -> ARView {
        let arView = ARView(frame: .zero)
        arView.session.delegate = controller
        controller.arView = arView
        controller.onStatsUpdate = onStatsUpdate

        let config = ARWorldTrackingConfiguration()
        if ARWorldTrackingConfiguration.supportsSceneReconstruction(.meshWithClassification) {
            config.sceneReconstruction = .meshWithClassification
        } else if ARWorldTrackingConfiguration.supportsSceneReconstruction(.mesh) {
            config.sceneReconstruction = .mesh
        }
        config.planeDetection = [.horizontal, .vertical]
        arView.environment.sceneUnderstanding.options.insert([.occlusion, .receivesLighting])
        arView.debugOptions.insert(.showSceneUnderstanding)
        arView.session.run(config)
        return arView
    }

    func updateUIView(_ uiView: ARView, context: Context) {
        if showMeshOverlay {
            uiView.debugOptions.insert(.showSceneUnderstanding)
        } else {
            uiView.debugOptions.remove(.showSceneUnderstanding)
        }
    }
}
