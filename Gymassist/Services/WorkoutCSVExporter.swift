import Foundation

enum WorkoutCSVExporter {
    static func writeCSV(for sessions: [WorkoutSession]) throws -> URL {
        let csv = makeCSV(for: sessions)
        let fileName = "gymassist-workouts-\(Self.fileDateFormatter.string(from: .now)).csv"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)

        try csv.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    static func makeCSV(for sessions: [WorkoutSession]) -> String {
        var rows = [[
            "Session ID",
            "Workout",
            "Started At",
            "Completed At",
            "Active Rest End At",
            "Active Rest Exercise",
            "Active Rest Paused Seconds",
            "Exercise",
            "Muscle Group",
            "Set",
            "Warmup",
            "Planned Weight KG",
            "Planned Reps",
            "Actual Weight KG",
            "Actual Reps",
            "RPE",
            "RIR",
            "Estimated 1RM KG",
            "PR Weight",
            "PR Estimated 1RM",
            "Rest Seconds",
            "Set Completed At",
            "Session Notes",
            "Exercise Notes",
            "Set Notes"
        ]]

        let sortedSessions = sessions.sorted { $0.startedAt > $1.startedAt }
        let recordValues = recordValuesByExercise(from: sessions)

        for session in sortedSessions {
            for exercise in session.sortedExercises {
                for set in exercise.sortedSets {
                    let records = recordValues[exercise.name.lowercased()]
                    var isWeightPR = false
                    var isEstimatedOneRepMaxPR = false

                    if let records = records {
                        isWeightPR = set.isCompleted && !set.isWarmup && set.actualWeight > 0 && set.actualWeight == records.weight
                        isEstimatedOneRepMaxPR = set.isCompleted && !set.isWarmup && set.estimatedOneRepMax > 0 && set.estimatedOneRepMax == records.estimatedOneRepMax
                    }

                    rows.append([
                        session.id.uuidString,
                        session.title,
                        isoDate(session.startedAt),
                        session.completedAt.map(isoDate) ?? "",
                        session.activeRestEndDate.map(isoDate) ?? "",
                        session.activeRestExerciseName ?? "",
                        session.activeRestPausedRemainingSeconds.map(String.init) ?? "",
                        exercise.name,
                        exercise.muscleGroup.rawValue,
                        "\(set.order + 1)",
                        set.isWarmup ? "true" : "false",
                        set.plannedWeight.weightText,
                        "\(set.plannedReps)",
                        set.isCompleted ? set.actualWeight.weightText : "",
                        set.isCompleted ? "\(set.actualReps)" : "",
                        set.rpe.map { $0.formatted(.number.precision(.fractionLength(0...1))) } ?? "",
                        set.rir.map(String.init) ?? "",
                        set.estimatedOneRepMax > 0 ? set.estimatedOneRepMax.volumeText : "",
                        isWeightPR ? "true" : "false",
                        isEstimatedOneRepMaxPR ? "true" : "false",
                        "\(set.restSeconds)",
                        set.completedAt.map(isoDate) ?? "",
                        session.notes,
                        exercise.notes,
                        set.notes
                    ])
                }
            }
        }

        return rows.map { row in
            row.map(csvField).joined(separator: ",")
        }
        .joined(separator: "\n")
    }

    private static func recordValuesByExercise(from sessions: [WorkoutSession]) -> [String: (weight: Double, estimatedOneRepMax: Double)] {
        var records: [String: (weight: Double, estimatedOneRepMax: Double)] = [:]

        for session in sessions {
            for exercise in session.sortedExercises {
                let key = exercise.name.lowercased()

                for set in exercise.sortedSets where set.isCompleted && !set.isWarmup {
                    let current = records[key] ?? (weight: 0, estimatedOneRepMax: 0)
                    records[key] = (
                        weight: max(current.weight, set.actualWeight),
                        estimatedOneRepMax: max(current.estimatedOneRepMax, set.estimatedOneRepMax)
                    )
                }
            }
        }

        return records
    }

    private static let fileDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        return formatter
    }()

    private static let isoFormatter = ISO8601DateFormatter()

    private static func isoDate(_ date: Date) -> String {
        isoFormatter.string(from: date)
    }

    private static func csvField(_ value: String) -> String {
        let escaped = value.replacingOccurrences(of: "\"", with: "\"\"")
        return "\"\(escaped)\""
    }
}
