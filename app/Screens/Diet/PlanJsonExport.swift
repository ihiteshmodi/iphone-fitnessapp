import FitnessCore
import SwiftUI

/// Writes one plan's JSON to a temporary file for the share sheet (AirDrop, Files, Drive).
enum PlanJsonExport {
    static func fileURL(_ source: PlanExportSource, name: String, services: Services) throws -> URL {
        let today = services.clock.today()
        let data = try FoodDietJsonService(services.db).exportPlanJSON(source, exportedOn: today)
        let safe = name.replacingOccurrences(of: "[^A-Za-z0-9]+", with: "-", options: .regularExpression)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("diet-plan-\(safe)-\(today.string).json")
        try data.write(to: url, options: .atomic)
        return url
    }
}
