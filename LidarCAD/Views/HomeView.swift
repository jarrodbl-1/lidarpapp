import SwiftUI

struct HomeView: View {
    @State private var store = ProjectStore()
    @State private var navigationPath: [ScanProject] = []

    @State private var showRoomPlan = false
    @State private var showMeshScanner = false
    @State private var showARMeasure = false

    private let columns = [
        GridItem(.adaptive(minimum: 165), spacing: 14)
    ]

    var body: some View {
        NavigationStack(path: $navigationPath) {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    headerSection
                    scannerActionsSection
                    projectsSection
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .background(Theme.bg.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    HStack(spacing: 8) {
                        Image(systemName: "viewfinder.rectangular")
                            .foregroundStyle(Theme.accent)
                            .font(.title3.bold())
                        Text("LidarCAD")
                            .font(.title3.bold())
                            .foregroundStyle(.white)
                        Text("PRO")
                            .font(.system(size: 10, weight: .black, design: .monospaced))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Theme.accent, in: Capsule())
                            .foregroundStyle(.black)
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        store.unit = store.unit == .imperial ? .metric : .imperial
                    } label: {
                        Text(store.unit.shortLabel)
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundStyle(Theme.accent)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Theme.surfaceElevated, in: Capsule())
                    }
                }
            }
            .navigationDestination(for: ScanProject.self) { project in
                ProjectDetailView(project: project, store: store)
            }
            .fullScreenCover(isPresented: $showRoomPlan) {
                RoomPlanScannerView(store: store) { saved in
                    navigationPath.append(saved)
                }
            }
            .fullScreenCover(isPresented: $showMeshScanner) {
                ARMeshScannerView(store: store) { saved in
                    navigationPath.append(saved)
                }
            }
            .fullScreenCover(isPresented: $showARMeasure) {
                ARMeasureView(store: store, targetProject: nil) { saved in
                    navigationPath.append(saved)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private var headerSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("PRECISION SCANNING & CAD")
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundStyle(Theme.accent)
            Text("Scan rooms, objects, or draw in 2D & 3D")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    private var scannerActionsSection: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            ScanActionCard(
                title: "Home & Room",
                subtitle: "LiDAR Floor Plan",
                icon: "square.split.bottomrightquarter",
                accent: Theme.accent
            ) {
                showRoomPlan = true
            }

            ScanActionCard(
                title: "Scan Anything",
                subtitle: "3D LiDAR Mesh",
                icon: "cube.transparent",
                accent: Color(red: 0.35, green: 0.95, blue: 0.72)
            ) {
                showMeshScanner = true
            }

            ScanActionCard(
                title: "AR Measure",
                subtitle: "Laser Tape Tool",
                icon: "ruler",
                accent: Color.orange
            ) {
                showARMeasure = true
            }

            ScanActionCard(
                title: "New CAD Plan",
                subtitle: "2D & 3D Drawing",
                icon: "pencil.and.ruler",
                accent: Color.purple
            ) {
                let blank = ScanProject(
                    name: "CAD Drawing \(DateFormatter.shortStamp.string(from: Date()))",
                    scanMode: .manualCAD
                )
                store.save(blank)
                navigationPath.append(blank)
            }
        }
    }

    private var projectsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("PROJECTS (\(store.projects.count))")
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundStyle(.secondary)
                Spacer()
            }

            LazyVGrid(columns: columns, spacing: 14) {
                ForEach(store.projects) { project in
                    NavigationLink(value: project) {
                        ProjectCardView(project: project, unit: store.unit)
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button(role: .destructive) {
                            store.delete(project)
                        } label: {
                            Label("Delete Project", systemImage: "trash")
                        }
                    }
                }
            }
        }
    }
}

struct ScanActionCard: View {
    let title: String
    let subtitle: String
    let icon: String
    let accent: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(accent)
                    .frame(width: 40, height: 40)
                    .background(accent.opacity(0.15), in: RoundedRectangle(cornerRadius: 10))

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.subheadline.bold())
                        .foregroundStyle(.white)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}

struct ProjectCardView: View {
    let project: ScanProject
    let unit: MeasurementUnit

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            FloorPlanThumbnailView(project: project)
                .frame(height: 112)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            VStack(alignment: .leading, spacing: 4) {
                Text(project.name)
                    .font(.subheadline.bold())
                    .foregroundStyle(.white)
                    .lineLimit(1)

                HStack {
                    Text(unit.formatArea(project.estimatedAreaSqMeters))
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(Theme.accent)
                    Spacer()
                    Text("\(project.walls.count)w")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.secondary)
                }

                Text(project.scanMode.rawValue)
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(10)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.white.opacity(0.07), lineWidth: 1)
        )
    }
}

struct FloorPlanThumbnailView: View {
    let project: ScanProject

    var body: some View {
        ZStack {
            Theme.blueprintBg
            Canvas { ctx, size in
                let bounds = project.boundingBox2D()
                let spanX = max(1.0, CGFloat(bounds.max.x - bounds.min.x))
                let spanY = max(1.0, CGFloat(bounds.max.y - bounds.min.y))
                let scale = min((size.width * 0.75) / spanX, (size.height * 0.75) / spanY)
                let midX = CGFloat(bounds.min.x + bounds.max.x) * 0.5
                let midY = CGFloat(bounds.min.y + bounds.max.y) * 0.5

                func pt(_ p: Point2D) -> CGPoint {
                    CGPoint(
                        x: size.width * 0.5 + (CGFloat(p.x) - midX) * scale,
                        y: size.height * 0.5 + (CGFloat(p.y) - midY) * scale
                    )
                }

                for wall in project.walls {
                    var path = Path()
                    path.move(to: pt(wall.start))
                    path.addLine(to: pt(wall.end))
                    ctx.stroke(path, with: .color(.white), lineWidth: 2.5)
                }

                for obj in project.furniture {
                    let c = pt(obj.center.floorPlan2D)
                    let w = max(4, CGFloat(obj.dimensions.x) * scale)
                    let h = max(4, CGFloat(obj.dimensions.z) * scale)
                    let rect = CGRect(x: c.x - w * 0.5, y: c.y - h * 0.5, width: w, height: h)
                    ctx.stroke(Path(rect), with: .color(Theme.accent.opacity(0.7)), lineWidth: 1)
                }
            }
        }
    }
}
