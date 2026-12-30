import Foundation

enum SampleDataFactory {
    static func makeModernLoftScan(customName: String? = nil) -> ScanProject {
        // L-shaped architectural loft: ~6.4m x 5.2m
        let p0 = Point2D(x: -3.2, y: -2.6)
        let p1 = Point2D(x: 3.2, y: -2.6)
        let p2 = Point2D(x: 3.2, y: 0.4)
        let p3 = Point2D(x: 0.6, y: 0.4)
        let p4 = Point2D(x: 0.6, y: 2.6)
        let p5 = Point2D(x: -3.2, y: 2.6)

        let walls: [WallSegment] = [
            WallSegment(start: p0, end: p1, height: 2.85, thickness: 0.16, label: "North Facade"),
            WallSegment(start: p1, end: p2, height: 2.85, thickness: 0.16, label: "East Kitchen"),
            WallSegment(start: p2, end: p3, height: 2.85, thickness: 0.14, label: "Alcove South"),
            WallSegment(start: p3, end: p4, height: 2.85, thickness: 0.14, label: "Alcove West"),
            WallSegment(start: p4, end: p5, height: 2.85, thickness: 0.16, label: "South Living"),
            WallSegment(start: p5, end: p0, height: 2.85, thickness: 0.16, label: "West Window Wall"),
            // Interior partition
            WallSegment(start: Point2D(x: -0.4, y: -2.6), end: Point2D(x: -0.4, y: -0.5), height: 2.85, thickness: 0.12, label: "Kitchen Partition")
        ]

        let openings: [OpeningItem] = [
            OpeningItem(kind: .window, center: Point2D(x: -1.8, y: -2.6), width: 1.6, height: 1.4, angleRadians: 0, sillHeight: 0.8),
            OpeningItem(kind: .window, center: Point2D(x: -3.2, y: 0.2), width: 2.0, height: 1.5, angleRadians: .pi * 0.5, sillHeight: 0.7),
            OpeningItem(kind: .door, center: Point2D(x: 2.0, y: 0.4), width: 0.92, height: 2.13, angleRadians: 0, sillHeight: 0),
            OpeningItem(kind: .door, center: Point2D(x: -1.4, y: 2.6), width: 0.92, height: 2.13, angleRadians: 0, sillHeight: 0)
        ]

        let furniture: [FurnitureObject] = [
            FurnitureObject(category: "Sofa", center: Point3D(x: -1.9, y: 0.4, z: 1.1), dimensions: Point3D(x: 2.1, y: 0.8, z: 0.95), yawRadians: 0, label: "Sectional Sofa"),
            FurnitureObject(category: "Table", center: Point3D(x: 1.6, y: 0.45, z: -1.1), dimensions: Point3D(x: 1.8, y: 0.9, z: 0.9), yawRadians: 0, label: "Kitchen Island"),
            FurnitureObject(category: "Bed", center: Point3D(x: -1.8, y: 0.3, z: -1.4), dimensions: Point3D(x: 1.5, y: 0.6, z: 1.2), yawRadians: 0, label: "Coffee Table")
        ]

        let measurements: [MeasurementLine] = [
            MeasurementLine(
                start: Point3D(x: -3.2, y: 0, z: -2.6),
                end: Point3D(x: 3.2, y: 0, z: -2.6),
                label: "Full Width"
            )
        ]

        return ScanProject(
            name: customName ?? "Modern Loft — Floor Plan",
            scanMode: .roomPlan,
            walls: walls,
            openings: openings,
            furniture: furniture,
            measurements: measurements,
            annotations: [
                AnnotationPin(position: Point3D(x: 1.6, y: 0.9, z: -1.1), title: "240V Island Drop", note: "Verify clearance")
            ],
            ceilingHeight: 2.85,
            notes: "Sample architectural LiDAR scan ready for 2D/3D editing and PDF/DXF/OBJ export."
        )
    }

    static func makeWorkshopObjectScan(customName: String? = nil) -> ScanProject {
        let walls: [WallSegment] = [
            WallSegment(start: Point2D(x: -1.2, y: -0.9), end: Point2D(x: 1.2, y: -0.9), height: 1.1, thickness: 0.08, label: "Bench Front"),
            WallSegment(start: Point2D(x: 1.2, y: -0.9), end: Point2D(x: 1.2, y: 0.9), height: 1.1, thickness: 0.08, label: "Bench Right"),
            WallSegment(start: Point2D(x: 1.2, y: 0.9), end: Point2D(x: -1.2, y: 0.9), height: 1.1, thickness: 0.08, label: "Bench Back"),
            WallSegment(start: Point2D(x: -1.2, y: 0.9), end: Point2D(x: -1.2, y: -0.9), height: 1.1, thickness: 0.08, label: "Bench Left")
        ]
        let furniture: [FurnitureObject] = [
            FurnitureObject(category: "Workbench", center: Point3D(x: 0, y: 0.45, z: 0), dimensions: Point3D(x: 2.1, y: 0.9, z: 0.85), yawRadians: 0, label: "CNC Workbench")
        ]
        return ScanProject(
            name: customName ?? "CNC Workbench — 3D Scan",
            scanMode: .lidarMesh,
            walls: walls,
            furniture: furniture,
            measurements: [
                MeasurementLine(start: Point3D(x: -1.05, y: 0.9, z: 0), end: Point3D(x: 1.05, y: 0.9, z: 0), label: "Deck Span")
            ],
            drawings3D: [
                Drawing3DStroke(
                    kind: .polyline,
                    points: [
                        Point3D(x: -0.9, y: 0.95, z: -0.35),
                        Point3D(x: 0.9, y: 0.95, z: -0.35),
                        Point3D(x: 0.9, y: 0.95, z: 0.35),
                        Point3D(x: -0.9, y: 0.95, z: 0.35),
                        Point3D(x: -0.9, y: 0.95, z: -0.35)
                    ]
                )
            ],
            ceilingHeight: 2.4,
            notes: "Sample 3D object & bench scan."
        )
    }
}
