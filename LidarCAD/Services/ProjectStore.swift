import Foundation
import Observation

@MainActor
@Observable
final class ProjectStore {
    var projects: [ScanProject] = []
    var unit: MeasurementUnit = .imperial

    private let fileManager = FileManager.default
    private let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        e.dateEncodingStrategy = .iso8601
        return e
    }()
    private let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    var projectsDirectory: URL {
        let docs = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first!
        let dir = docs.appendingPathComponent("LidarCADProjects", isDirectory: true)
        if !fileManager.fileExists(atPath: dir.path) {
            try? fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    var assetsDirectory: URL {
        let dir = projectsDirectory.appendingPathComponent("Assets", isDirectory: true)
        if !fileManager.fileExists(atPath: dir.path) {
            try? fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    init() {
        loadAll()
        if projects.isEmpty {
            seedSampleProjects()
        }
    }

    func assetURL(for filename: String?) -> URL? {
        guard let filename, !filename.isEmpty else { return nil }
        let url = assetsDirectory.appendingPathComponent(filename)
        return fileManager.fileExists(atPath: url.path) ? url : nil
    }

    func newAssetURL(extension ext: String) -> (filename: String, url: URL) {
        let filename = "\(UUID().uuidString).\(ext)"
        return (filename, assetsDirectory.appendingPathComponent(filename))
    }

    func loadAll() {
        guard let files = try? fileManager.contentsOfDirectory(
            at: projectsDirectory,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ) else { return }

        var loaded: [ScanProject] = []
        for url in files where url.pathExtension == "json" {
            if let data = try? Data(contentsOf: url),
               let project = try? decoder.decode(ScanProject.self, from: data) {
                loaded.append(project)
            }
        }
        projects = loaded.sorted { $0.updatedAt > $1.updatedAt }
    }

    func save(_ project: ScanProject) {
        var updated = project
        updated.updatedAt = Date()
        if let idx = projects.firstIndex(where: { $0.id == updated.id }) {
            projects[idx] = updated
        } else {
            projects.insert(updated, at: 0)
        }
        projects.sort { $0.updatedAt > $1.updatedAt }

        let url = projectsDirectory.appendingPathComponent("\(updated.id.uuidString).json")
        if let data = try? encoder.encode(updated) {
            try? data.write(to: url, options: .atomic)
        }
    }

    func delete(_ project: ScanProject) {
        projects.removeAll { $0.id == project.id }
        let jsonURL = projectsDirectory.appendingPathComponent("\(project.id.uuidString).json")
        try? fileManager.removeItem(at: jsonURL)
        if let usdz = project.usdzFilename {
            try? fileManager.removeItem(at: assetsDirectory.appendingPathComponent(usdz))
        }
        if let obj = project.objFilename {
            try? fileManager.removeItem(at: assetsDirectory.appendingPathComponent(obj))
        }
    }

    func seedSampleProjects() {
        let demo = SampleDataFactory.makeModernLoftScan()
        let workshop = SampleDataFactory.makeWorkshopObjectScan()
        save(workshop)
        save(demo)
    }
}
