import Foundation
import SwiftData

enum PlanDeMigracion: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [EsquemaV1.self] }
    static var stages: [MigrationStage] { [] }
}
