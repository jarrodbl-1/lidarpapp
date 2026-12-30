import XCTest
@testable import LidarCAD

final class LidarCADTests: XCTestCase {
    func testPolygonAreaAndUnitFormatting() {
        let square = [
            Point2D(x: 0, y: 0),
            Point2D(x: 4, y: 0),
            Point2D(x: 4, y: 3),
            Point2D(x: 0, y: 3)
        ]
        let area = GeometryMath.polygonArea(square)
        XCTAssertEqual(area, 12.0, accuracy: 0.001)

        XCTAssertEqual(MeasurementUnit.metric.formatLength(2.5), "2.50 m")
        XCTAssertEqual(MeasurementUnit.metric.formatArea(12.0), "12.0 m²")
        XCTAssertTrue(MeasurementUnit.imperial.formatLength(1.0).contains("3'"))
    }

    func testSampleProjectExport() {
        let project = SampleDataFactory.makeModernLoftScan()
        XCTAssertGreaterThan(project.estimatedAreaSqMeters, 20.0)
        XCTAssertFalse(project.walls.isEmpty)

        let dxfURL = ExportService.exportDXF(project: project)
        XCTAssertNotNil(dxfURL)
        if let dxfURL, let content = try? String(contentsOf: dxfURL, encoding: .utf8) {
            XCTAssertTrue(content.contains("ENTITIES"))
            XCTAssertTrue(content.contains("LINE"))
        }

        let pdfURL = ExportService.exportPDF(project: project, unit: .imperial)
        XCTAssertNotNil(pdfURL)
    }
}
