import SwiftUI
import RoomPlan

struct RoomPlanScannerView: View {
    @Environment(\.dismiss) private var dismiss
    let store: ProjectStore
    let onProjectSaved: (ScanProject) -> Void

    @State private var scanName: String = "Room Scan \(DateFormatter.shortStamp.string(from: Date()))"
    @State private var isScanning = false
    @State private var hasCapturedRoom = false
    @State private var wallCount = 0
    @State private var objectCount = 0
    @State private var statusText = "Point LiDAR at walls and sweep slowly"
    @State private var controller = RoomCaptureController()
    @State private var isSaving = false

    private var isSupported: Bool {
        RoomCaptureSession.isSupported
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if isSupported {
                RoomCaptureViewRepresentable(
                    controller: controller,
                    onUpdate: { walls, objects in
                        wallCount = walls
                        objectCount = objects
                    },
                    onFinished: { room in
                        hasCapturedRoom = (room != nil)
                        isScanning = false
                        statusText = room != nil ? "Scan complete — ready to save" : "Scan stopped"
                    }
                )
                .ignoresSafeArea()
            } else {
                unsupportedView
            }

            VStack {
                topHUD
                Spacer()
                bottomControls
            }
            .padding()
        }
        .preferredColorScheme(.dark)
    }

    private var topHUD: some View {
        HStack(spacing: 12) {
            Button {
                controller.stopSession()
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(.ultraThinMaterial, in: Circle())
            }

            VStack(alignment: .leading, spacing: 2) {
                Text("LIDAR ROOMPLAN")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(Theme.accent)
                Text(statusText)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.85))
                    .lineLimit(1)
            }

            Spacer()

            HStack(spacing: 10) {
                HUDStatBadge(label: "WALLS", value: "\(wallCount)")
                HUDStatBadge(label: "OBJS", value: "\(objectCount)")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var bottomControls: some View {
        VStack(spacing: 12) {
            if isSupported {
                HStack(spacing: 12) {
                    if !isScanning && !hasCapturedRoom {
                        Button {
                            isScanning = true
                            statusText = "Scanning room geometry..."
                            controller.startSession()
                        } label: {
                            Label("Start LiDAR Scan", systemImage: "viewfinder")
                                .font(.headline)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                                .background(Theme.accent, in: RoundedRectangle(cornerRadius: 14))
                                .foregroundStyle(.black)
                        }
                    } else if isScanning {
                        Button {
                            statusText = "Finalizing 3D room model..."
                            controller.stopSession()
                        } label: {
                            Label("Finish Scan", systemImage: "stop.fill")
                                .font(.headline)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                                .background(Color.red, in: RoundedRectangle(cornerRadius: 14))
                                .foregroundStyle(.white)
                        }
                    } else if hasCapturedRoom {
                        Button {
                            hasCapturedRoom = false
                            isScanning = true
                            controller.startSession()
                        } label: {
                            Text("Rescan")
                                .font(.headline)
                                .padding(.horizontal, 20)
                                .padding(.vertical, 14)
                                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))
                                .foregroundStyle(.white)
                        }

                        Button {
                            saveCapturedRoom()
                        } label: {
                            if isSaving {
                                ProgressView().tint(.black)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 14)
                                    .background(Theme.accent, in: RoundedRectangle(cornerRadius: 14))
                            } else {
                                Label("Save to CAD Studio", systemImage: "checkmark.circle.fill")
                                    .font(.headline)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 14)
                                    .background(Theme.accent, in: RoundedRectangle(cornerRadius: 14))
                                    .foregroundStyle(.black)
                            }
                        }
                        .disabled(isSaving)
                    }
                }
            }
        }
    }

    private var unsupportedView: some View {
        VStack(spacing: 18) {
            Image(systemName: "lidar.scanner")
                .font(.system(size: 56))
                .foregroundStyle(Theme.accent)
            Text("LiDAR Sensor Required")
                .font(.title2.bold())
                .foregroundStyle(.white)
            Text("RoomPlan requires an iPhone Pro or iPad Pro with a LiDAR scanner. On Simulator or non-LiDAR devices, you can generate a realistic architectural scan to test the 2D Floor Plan, 3D Drawing, and Export tools.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 28)

            Button {
                let demo = SampleDataFactory.makeModernLoftScan(customName: scanName)
                store.save(demo)
                onProjectSaved(demo)
                dismiss()
            } label: {
                Label("Generate Simulated Room Scan", systemImage: "sparkles")
                    .font(.headline)
                    .padding(.horizontal, 22)
                    .padding(.vertical, 14)
                    .background(Theme.accent, in: RoundedRectangle(cornerRadius: 14))
                    .foregroundStyle(.black)
            }
        }
    }

    private func saveCapturedRoom() {
        guard let room = controller.finalRoom else { return }
        isSaving = true

        var usdzFilename: String?
        let asset = store.newAssetURL(extension: "usdz")
        do {
            try room.export(to: asset.url, exportOptions: .parametric)
            usdzFilename = asset.filename
        } catch {
            usdzFilename = nil
        }

        let project = RoomPlanConverter.convert(room, name: scanName, usdzFilename: usdzFilename)
        store.save(project)
        isSaving = false
        onProjectSaved(project)
        dismiss()
    }
}

@MainActor
final class RoomCaptureController: NSObject, RoomCaptureViewDelegate, RoomCaptureSessionDelegate {
    weak var captureView: RoomCaptureView?
    var finalRoom: CapturedRoom?
    var onUpdate: ((Int, Int) -> Void)?
    var onFinished: ((CapturedRoom?) -> Void)?

    override init() {
        super.init()
    }

    nonisolated required init?(coder: NSCoder) {
        super.init()
    }

    nonisolated func encode(with coder: NSCoder) {}

    func startSession() {
        let config = RoomCaptureSession.Configuration()
        captureView?.captureSession.run(configuration: config)
    }

    func stopSession() {
        captureView?.captureSession.stop()
    }

    nonisolated func captureSession(_ session: RoomCaptureSession, didUpdate room: CapturedRoom) {
        let walls = room.walls.count
        let objs = room.objects.count
        Task { @MainActor in
            self.onUpdate?(walls, objs)
        }
    }

    nonisolated func captureView(shouldPresent roomDataForProcessing: CapturedRoomData, error: Error?) -> Bool {
        true
    }

    nonisolated func captureView(didPresent processedResult: CapturedRoom, error: Error?) {
        Task { @MainActor in
            self.finalRoom = processedResult
            self.onFinished?(processedResult)
        }
    }
}

struct RoomCaptureViewRepresentable: UIViewRepresentable {
    let controller: RoomCaptureController
    let onUpdate: (Int, Int) -> Void
    let onFinished: (CapturedRoom?) -> Void

    func makeUIView(context: Context) -> RoomCaptureView {
        let view = RoomCaptureView(frame: .zero)
        view.delegate = controller
        view.captureSession.delegate = controller
        controller.captureView = view
        controller.onUpdate = onUpdate
        controller.onFinished = onFinished
        return view
    }

    func updateUIView(_ uiView: RoomCaptureView, context: Context) {}
}

struct HUDStatBadge: View {
    let label: String
    let value: String

    var body: some View {
        VStack(spacing: 1) {
            Text(value)
                .font(.system(size: 15, weight: .bold, design: .monospaced))
                .foregroundStyle(.white)
            Text(label)
                .font(.system(size: 9, weight: .semibold, design: .monospaced))
                .foregroundStyle(Theme.accent)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
    }
}
