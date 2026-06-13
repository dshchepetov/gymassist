import Foundation

enum AppDataCSVExporter {
    static func writeBodyMetricsCSV(for bodyMetrics: [BodyMetric]) throws -> URL {
        let csv = makeBodyMetricsCSV(for: bodyMetrics)
        let fileName = "gymassist-body-metrics-\(Self.fileDateFormatter.string(from: .now)).csv"
        return try write(csv, fileName: fileName)
    }

    static func writeScheduledWorkoutsCSV(for scheduledWorkouts: [ScheduledWorkout]) throws -> URL {
        let csv = makeScheduledWorkoutsCSV(for: scheduledWorkouts)
        let fileName = "gymassist-schedule-\(Self.fileDateFormatter.string(from: .now)).csv"
        return try write(csv, fileName: fileName)
    }

    static func writeExerciseGoalsCSV(for exerciseGoals: [ExerciseGoal]) throws -> URL {
        let csv = makeExerciseGoalsCSV(for: exerciseGoals)
        let fileName = "gymassist-goals-\(Self.fileDateFormatter.string(from: .now)).csv"
        return try write(csv, fileName: fileName)
    }

    static func makeBodyMetricsCSV(for bodyMetrics: [BodyMetric]) -> String {
        var rows = [[
            "Metric ID",
            "Date",
            "Body Weight KG",
            "Waist CM",
            "Chest CM",
            "Hips CM",
            "Notes"
        ]]

        for metric in bodyMetrics.sorted(by: { $0.date > $1.date }) {
            rows.append([
                metric.id.uuidString,
                isoDate(metric.date),
                metric.bodyWeight?.measurementText ?? "",
                metric.waist?.measurementText ?? "",
                metric.chest?.measurementText ?? "",
                metric.hips?.measurementText ?? "",
                metric.notes
            ])
        }

        return makeCSV(rows)
    }

    static func makeScheduledWorkoutsCSV(for scheduledWorkouts: [ScheduledWorkout]) -> String {
        var rows = [[
            "Scheduled ID",
            "Template ID",
            "Title",
            "Scheduled At",
            "Created At",
            "Completed At",
            "Completed Session ID",
            "Is Completed",
            "Repeat Rule",
            "Notes"
        ]]

        for scheduledWorkout in scheduledWorkouts.sorted(by: { $0.scheduledAt > $1.scheduledAt }) {
            rows.append([
                scheduledWorkout.id.uuidString,
                scheduledWorkout.templateID?.uuidString ?? "",
                scheduledWorkout.title,
                isoDate(scheduledWorkout.scheduledAt),
                isoDate(scheduledWorkout.createdAt),
                scheduledWorkout.completedAt.map(isoDate) ?? "",
                scheduledWorkout.completedSessionID?.uuidString ?? "",
                scheduledWorkout.isCompleted ? "true" : "false",
                scheduledWorkout.repeatRule.rawValue,
                scheduledWorkout.notes
            ])
        }

        return makeCSV(rows)
    }

    static func makeExerciseGoalsCSV(for exerciseGoals: [ExerciseGoal]) -> String {
        var rows = [[
            "Goal ID",
            "Exercise",
            "Target Weight KG",
            "Target Reps",
            "Target Estimated 1RM KG",
            "Target Date",
            "Created At",
            "Completed At",
            "Is Archived",
            "Notes"
        ]]

        for goal in exerciseGoals.sorted(by: { $0.createdAt > $1.createdAt }) {
            rows.append([
                goal.id.uuidString,
                goal.exerciseName,
                goal.targetWeight.weightText,
                "\(goal.targetReps)",
                goal.targetEstimatedOneRepMax > 0 ? goal.targetEstimatedOneRepMax.volumeText : "",
                goal.targetDate.map(isoDate) ?? "",
                isoDate(goal.createdAt),
                goal.completedAt.map(isoDate) ?? "",
                goal.isArchived ? "true" : "false",
                goal.notes
            ])
        }

        return makeCSV(rows)
    }

    private static func write(_ csv: String, fileName: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
        try csv.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    private static func makeCSV(_ rows: [[String]]) -> String {
        rows.map { row in
            row.map(csvField).joined(separator: ",")
        }
        .joined(separator: "\n")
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
