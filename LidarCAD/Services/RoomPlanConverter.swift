import Foundation
import RoomPlan
import simd

enum RoomPlanConverter {
    static func convert(_ room: CapturedRoom, name: String, usdzFilename: String?) -> ScanProject {
        var walls: [WallSegment] = []
        var maxCeiling: Float = 2.6

        for surface in room.walls {
            let transform = surface.transform
            let width = surface.dimensions.x
            let height = surface.dimensions.y
            maxCeiling = max(maxCeiling, height)

            let halfW = width * 0.5
            let localStart = SIMD4<Float>(-halfW, 0, 0, 1)
            let localEnd = SIMD4<Float>(halfW, 0, 0, 1)

            let worldStart = transform * localStart
            let worldEnd = transform * localEnd

            let wall = WallSegment(
                start: Point2D(x: worldStart.x, y: worldStart.z),
                end: Point2D(x: worldEnd.x, y: worldEnd.z),
                height: height,
                thickness: max(0.10, surface.dimensions.z)
            )
            walls.append(wall)
        }

        var openings: [OpeningItem] = []
        for door in room.doors {
            openings.append(makeOpening(from: door, kind: .door))
        }
        for window in room.windows {
            openings.append(makeOpening(from: window, kind: .window))
        }
        for opening in room.openings {
            openings.append(makeOpening(from: opening, kind: .opening))
        }

        var furniture: [FurnitureObject] = []
        for obj in room.objects {
            let pos = Point3D(
                x: obj.transform.columns.3.x,
                y: obj.transform.columns.3.y,
                z: obj.transform.columns.3.z
            )
            let dims = Point3D(obj.dimensions)
            let yaw = atan2(obj.transform.columns.0.z, obj.transform.columns.0.x)
            let categoryName = String(describing: obj.category).capitalized
            furniture.append(
                FurnitureObject(
                    category: categoryName,
                    center: pos,
                    dimensions: dims,
                    yawRadians: yaw,
                    label: categoryName
                )
            )
        }

        return ScanProject(
            name: name,
            scanMode: .roomPlan,
            walls: walls,
            openings: openings,
            furniture: furniture,
            ceilingHeight: maxCeiling,
            usdzFilename: usdzFilename,
            notes: "Captured via Apple RoomPlan LiDAR"
        )
    }

    private static func makeOpening(from surface: CapturedRoom.Surface, kind: OpeningKind) -> OpeningItem {
        let pos = Point2D(x: surface.transform.columns.3.x, y: surface.transform.columns.3.z)
        let angle = atan2(surface.transform.columns.0.z, surface.transform.columns.0.x)
        return OpeningItem(
            kind: kind,
            center: pos,
            width: surface.dimensions.x,
            height: surface.dimensions.y,
            angleRadians: angle,
            sillHeight: max(0, surface.transform.columns.3.y - surface.dimensions.y * 0.5)
        )
    }
}
