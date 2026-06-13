import SwiftData
import SwiftUI

struct AppView: View {
    var body: some View {
        TabView {
            NavigationStack {
                WorkoutsView()
            }
            .tabItem {
                Label("Тренировки", systemImage: "dumbbell")
            }

            NavigationStack {
                HistoryView()
            }
            .tabItem {
                Label("История", systemImage: "clock.arrow.circlepath")
            }

            NavigationStack {
                StatsView()
            }
            .tabItem {
                Label("Статистика", systemImage: "chart.xyaxis.line")
            }

            NavigationStack {
                BodyMetricsView()
            }
            .tabItem {
                Label("Замеры", systemImage: "figure.strengthtraining.traditional")
            }

            NavigationStack {
                SettingsView()
            }
            .tabItem {
                Label("Настройки", systemImage: "gearshape")
            }
        }
        .tint(.indigo)
    }
}

#Preview {
    AppView()
        .modelContainer(for: [
            WorkoutTemplate.self,
            WorkoutExerciseTemplate.self,
            WorkoutSetTemplate.self,
            WorkoutSession.self,
            WorkoutExerciseSession.self,
            WorkoutSetSession.self,
            BodyMetric.self,
            ScheduledWorkout.self,
            ExerciseGoal.self
        ], inMemory: true)
}
