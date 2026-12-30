import Foundation
import simd

enum MeasurementUnit: String, Codable, CaseIterable, Identifiable {
    case imperial
    case metric

    var id: String { rawValue }

    var label: String {
        switch self {
        case .imperial: return "Imperial (ft / in)"
        case .metric: return "Metric (m / cm)"
        }
    }

    var shortLabel: String {
        switch self {
        case .imperial: return "FT/IN"
        case .metric: return "METRIC"
        }
    }

    func formatLength(_ meters: Float) -> String {
        let absM = abs(meters)
        switch self {
        case .metric:
            if absM < 1.0 {
                return String(format: "%.1f cm", meters * 100.0)
            }
            return String(format: "%.2f m", meters)
        case .imperial:
            let totalInches = Double(meters) * 39.37007874
            let feet = Int(totalInches / 12.0)
            let inches = totalInches.truncatingRemainder(dividingBy: 12.0)
            if feet == 0 {
                return String(format: "%.1f\"", inches)
            }
            return String(format: "%d' %.1f\"", feet, inches)
        }
    }

    func formatArea(_ sqMeters: Float) -> String {
        switch self {
        case .metric:
            return String(format: "%.1f m²", sqMeters)
        case .imperial:
            let sqFeet = sqMeters * 10.7639104
            return String(format: "%.1f sq ft", sqFeet)
        }
    }
}

struct Point2D: Codable, Hashable, Sendable {
    var x: Float
    var y: Float

    static let zero = Point2D(x: 0, y: 0)

    func distance(to other: Point2D) -> Float {
        hypot(other.x - x, other.y - y)
    }

    func midpoint(to other: Point2D) -> Point2D {
        Point2D(x: (x + other.x) * 0.5, y: (y + other.y) * 0.5)
    }

    var simd: SIMD2<Float> { SIMD2<Float>(x, y) }
}

struct Point3D: Codable, Hashable, Sendable {
    var x: Float
    var y: Float
    var z: Float

    static let zero = Point3D(x: 0, y: 0, z: 0)

    init(x: Float, y: Float, z: Float) {
        self.x = x
        self.y = y
        self.z = z
    }

    init(_ v: SIMD3<Float>) {
        self.x = v.x
        self.y = v.y
        self.z = v.z
    }

    var simd: SIMD3<Float> { SIMD3<Float>(x, y, z) }

    /// Projects top-down (X, Z) into 2D floor plan coordinates.
    var floorPlan2D: Point2D { Point2D(x: x, y: z) }

    func distance(to other: Point3D) -> Float {
        simd_distance(simd, other.simd)
    }
}

struct WallSegment: Codable, Identifiable, Hashable, Sendable {
    var id: UUID = UUID()
    var start: Point2D
    var end: Point2D
    var height: Float = 2.74
    var thickness: Float = 0.14
    var label: String?

    var length: Float { start.distance(to: end) }

    var angleRadians: Float {
        atan2(end.y - start.y, end.x - start.x)
    }

    var midpoint: Point2D { start.midpoint(to: end) }
}

enum OpeningKind: String, Codable, CaseIterable, Sendable {
    case door
    case window
    case opening
    case stair

    var displayName: String {
        switch self {
        case .door: return "Door"
        case .window: return "Window"
        case .opening: return "Opening"
        case .stair: return "Stair"
        }
    }
}

struct OpeningItem: Codable, Identifiable, Hashable, Sendable {
    var id: UUID = UUID()
    var kind: OpeningKind
    var center: Point2D
    var width: Float
    var height: Float
    var angleRadians: Float
    var sillHeight: Float = 0
}

struct FurnitureObject: Codable, Identifiable, Hashable, Sendable {
    var id: UUID = UUID()
    var category: String
    var center: Point3D
    var dimensions: Point3D
    var yawRadians: Float
    var label: String
}

struct MeasurementLine: Codable, Identifiable, Hashable, Sendable {
    var id: UUID = UUID()
    var start: Point3D
    var end: Point3D
    var label: String?
    var createdAt: Date = Date()

    var distanceMeters: Float { start.distance(to: end) }
}

enum Drawing3DKind: String, Codable, CaseIterable, Sendable {
    case polyline
    case polygon
    case extrudedBox
}

struct Drawing3DStroke: Codable, Identifiable, Hashable, Sendable {
    var id: UUID = UUID()
    var kind: Drawing3DKind
    var points: [Point3D]
    var height: Float = 0.8
    var colorHex: String = "#00E5FF"
    var lineWidth: Float = 0.03
    var label: String?
}

struct AnnotationPin: Codable, Identifiable, Hashable, Sendable {
    var id: UUID = UUID()
    var position: Point3D
    var title: String
    var note: String
    var colorHex: String = "#FFB300"
}

enum ScanMode: String, Codable, CaseIterable, Sendable {
    case roomPlan = "RoomPlan"
    case lidarMesh = "LiDAR 3D Mesh"
    case arMeasure = "AR Measure"
    case manualCAD = "CAD Studio"

    var iconName: String {
        switch self {
        case .roomPlan: return "square.split.bottomrightquarter"
        case .lidarMesh: return "cube.transparent"
        case .arMeasure: return "ruler"
        case .manualCAD: return "pencil.and.ruler"
        }
    }
}

struct ScanProject: Codable, Identifiable, Hashable, Sendable {
    var id: UUID = UUID()
    var name: String
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
    var scanMode: ScanMode
    var walls: [WallSegment] = []
    var openings: [OpeningItem] = []
    var furniture: [FurnitureObject] = []
    var measurements: [MeasurementLine] = []
    var drawings3D: [Drawing3DStroke] = []
    var annotations: [AnnotationPin] = []
    var ceilingHeight: Float = 2.74
    var usdzFilename: String?
    var objFilename: String?
    var notes: String = ""

    /// Computes approximate enclosed floor area in square meters from wall bounding/loop.
    var estimatedAreaSqMeters: Float {
        guard !walls.isEmpty else { return 0 }
        let polygon = orderedFloorPolygon()
        if polygon.count >= 3 {
            let area = abs(GeometryMath.polygonArea(polygon))
            if area > 0.2 { return area }
        }
        let xs = walls.flatMap { [$0.start.x, $0.end.x] }
        let ys = walls.flatMap { [$0.start.y, $0.end.y] }
        guard let minX = xs.min(), let maxX = xs.max(), let minY = ys.min(), let maxY = ys.max() else {
            return 0
        }
        return max(0, (maxX - minX) * (maxY - minY))
    }

    var totalWallLengthMeters: Float {
        walls.reduce(0) { $0 + $1.length }
    }

    func boundingBox2D() -> (min: Point2D, max: Point2D) {
        var pts = walls.flatMap { [$0.start, $0.end] }
        pts.append(contentsOf: openings.map { $0.center })
        pts.append(contentsOf: furniture.map { $0.center.floorPlan2D })
        pts.append(contentsOf: measurements.flatMap { [$0.start.floorPlan2D, $0.end.floorPlan2D] })
        pts.append(contentsOf: drawings3D.flatMap { $0.points.map { $0.floorPlan2D } })
        guard !pts.isEmpty else {
            return (Point2D(x: -3, y: -3), Point2D(x: 3, y: 3))
        }
        let minX = pts.map(\.x).min() ?? -3
        let maxX = pts.map(\.x).max() ?? 3
        let minY = pts.map(\.y).min() ?? -3
        let maxY = pts.map(\.y).max() ?? 3
        return (Point2D(x: minX, y: minY), Point2D(x: maxX, y: maxY))
    }

    private func orderedFloorPolygon() -> [Point2D] {
        // Deduplicate vertices and sort around centroid for a clean area estimate.
        var vertices: [Point2D] = []
        for wall in walls {
            if !vertices.contains(where: { $0.distance(to: wall.start) < 0.15 }) {
                vertices.append(wall.start)
            }
            if !vertices.contains(where: { $0.distance(to: wall.end) < 0.15 }) {
                vertices.append(wall.end)
            }
        }
        guard vertices.count >= 3 else { return [] }
        let cx = vertices.map(\.x).reduce(0, +) / Float(vertices.count)
        let cy = vertices.map(\.y).reduce(0, +) / Float(vertices.count)
        return vertices.sorted {
            atan2($0.y - cy, $0.x - cx) < atan2($1.y - cy, $1.x - cx)
        }
    }
}

enum GeometryMath {
    static func polygonArea(_ points: [Point2D]) -> Float {
        guard points.count >= 3 else { return 0 }
        var sum: Float = 0
        for i in 0..<points.count {
            let j = (i + 1) % points.count
            sum += points[i].x * points[j].y
            sum -= points[j].x * points[i].y
        }
        return abs(sum) * 0.5
    }

    static func snapToGrid(_ value: Float, step: Float = 0.05) -> Float {
        (value / step).rounded() * step
    }

    static func snapPoint(_ point: Point2D, to existing: [Point2D], threshold: Float = 0.25) -> Point2D {
        if let nearest = existing.min(by: { $0.distance(to: point) < $1.distance(to: point) }),
           nearest.distance(to: point) <= threshold {
            return nearest
        }
        return point
    }
}
