import SwiftData
import SwiftUI

@main
struct GymassistApp: App {
    private let modelContainer: ModelContainer = {
        let schema = Schema([
            WorkoutTemplate.self,
            WorkoutExerciseTemplate.self,
            WorkoutSetTemplate.self,
            WorkoutSession.self,
            WorkoutExerciseSession.self,
            WorkoutSetSession.self,
            BodyMetric.self,
            ScheduledWorkout.self,
            ExerciseGoal.self
        ])
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)

        do {
            return try ModelContainer(for: schema, configurations: [configuration])
        } catch {
            fatalError("Failed to create SwiftData container: \(error)")
        }
    }()

    var body: some Scene {
        WindowGroup {
            AppView()
                .modelContainer(modelContainer)
        }
    }
}
