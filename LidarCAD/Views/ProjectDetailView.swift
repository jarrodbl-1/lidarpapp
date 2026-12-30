import SwiftUI

enum StudioTab: String, CaseIterable, Identifiable {
    case floorPlan2D = "2D Floor Plan"
    case drawing3D = "3D Studio"
    case schedule = "Dimensions"

    var id: String { rawValue }
}

struct ProjectDetailView: View {
    @State var project: ScanProject
    @Bindable var store: ProjectStore

    @State private var activeTab: StudioTab = .floorPlan2D
    @State private var showARMeasure = false
    @State private var exportURL: URL?
    @State private var showShareSheet = false
    @State private var isEditingName = false

    var body: some View {
        VStack(spacing: 0) {
            Picker("Studio", selection: $activeTab) {
                ForEach(StudioTab.allCases) { tab in
                    Text(tab.rawValue).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(Theme.bg)

            Group {
                switch activeTab {
                case .floorPlan2D:
                    FloorPlan2DEditorView(project: $project, unit: store.unit) {
                        store.save(project)
                    }
                case .drawing3D:
                    Drawing3DStudioView(project: $project, store: store) {
                        store.save(project)
                    }
                case .schedule:
                    scheduleView
                }
            }
        }
        .background(Theme.bg)
        .navigationTitle(project.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    store.unit = store.unit == .imperial ? .metric : .imperial
                } label: {
                    Text(store.unit.shortLabel)
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(Theme.accent)
                }

                Button {
                    showARMeasure = true
                } label: {
                    Image(systemName: "ruler")
                }

                Menu {
                    Button {
                        if let url = ExportService.exportPDF(project: project, unit: store.unit) {
                            exportURL = url
                            showShareSheet = true
                        }
                    } label: {
                        Label("Export Architectural PDF", systemImage: "doc.richtext")
                    }

                    Button {
                        if let url = ExportService.exportDXF(project: project) {
                            exportURL = url
                            showShareSheet = true
                        }
                    } label: {
                        Label("Export 2D CAD (.DXF)", systemImage: "square.grid.3x3")
                    }

                    Button {
                        if let url = ExportService.exportOBJ(project: project, store: store) {
                            exportURL = url
                            showShareSheet = true
                        }
                    } label: {
                        Label("Export 3D Model (.OBJ)", systemImage: "cube")
                    }

                    if let usdzURL = store.assetURL(for: project.usdzFilename) {
                        Button {
                            exportURL = usdzURL
                            showShareSheet = true
                        } label: {
                            Label("Export Apple 3D (.USDZ)", systemImage: "arkit")
                        }
                    }
                } label: {
                    Image(systemName: "square.and.arrow.up")
                }
            }
        }
        .fullScreenCover(isPresented: $showARMeasure) {
            ARMeasureView(store: store, targetProject: project) { updated in
                project = updated
            }
        }
        .sheet(isPresented: $showShareSheet) {
            if let exportURL {
                ShareSheet(activityItems: [exportURL])
            }
        }
    }

    private var scheduleView: some View {
        List {
            Section("Summary") {
                LabeledContent("Estimated Area", value: store.unit.formatArea(project.estimatedAreaSqMeters))
                LabeledContent("Total Wall Length", value: store.unit.formatLength(project.totalWallLengthMeters))
                LabeledContent("Ceiling Height", value: store.unit.formatLength(project.ceilingHeight))
                LabeledContent("Scan Mode", value: project.scanMode.rawValue)
            }

            if !project.walls.isEmpty {
                Section("Walls (\(project.walls.count))") {
                    ForEach(Array(project.walls.enumerated()), id: \.element.id) { idx, wall in
                        HStack {
                            Text(wall.label ?? "Wall \(idx + 1)")
                            Spacer()
                            Text("\(store.unit.formatLength(wall.length)) × \(store.unit.formatLength(wall.height))")
                                .font(.system(.subheadline, design: .monospaced))
                                .foregroundStyle(Theme.accent)
                        }
                    }
                }
            }

            if !project.openings.isEmpty {
                Section("Doors & Windows (\(project.openings.count))") {
                    ForEach(project.openings) { op in
                        HStack {
                            Text(op.kind.displayName)
                            Spacer()
                            Text("\(store.unit.formatLength(op.width)) × \(store.unit.formatLength(op.height))")
                                .font(.system(.subheadline, design: .monospaced))
                                .foregroundStyle(.orange)
                        }
                    }
                }
            }

            if !project.measurements.isEmpty {
                Section("Measurements (\(project.measurements.count))") {
                    ForEach(Array(project.measurements.enumerated()), id: \.element.id) { idx, m in
                        HStack {
                            Text(m.label ?? "Measure \(idx + 1)")
                            Spacer()
                            Text(store.unit.formatLength(m.distanceMeters))
                                .font(.system(.subheadline, design: .monospaced))
                                .foregroundStyle(.green)
                        }
                    }
                }
            }

            if !project.furniture.isEmpty {
                Section("Detected Objects (\(project.furniture.count))") {
                    ForEach(project.furniture) { obj in
                        HStack {
                            Text(obj.label)
                            Spacer()
                            Text("\(store.unit.formatLength(obj.dimensions.x)) × \(store.unit.formatLength(obj.dimensions.z))")
                                .font(.system(.caption, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.bg)
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let activityItems: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: activityItems, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
