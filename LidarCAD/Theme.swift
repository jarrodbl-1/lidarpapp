import SwiftUI

enum Theme {
    static let accent = Color(red: 0.0, green: 0.90, blue: 1.0) // Electric Blueprint Cyan
    static let bg = Color(red: 0.04, green: 0.05, blue: 0.08)
    static let surface = Color(red: 0.09, green: 0.11, blue: 0.16)
    static let surfaceElevated = Color(red: 0.13, green: 0.16, blue: 0.22)
    static let blueprintBg = Color(red: 0.04, green: 0.08, blue: 0.14)
}

extension DateFormatter {
    static let shortStamp: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "MMM d, HH:mm"
        return df
    }()
}
