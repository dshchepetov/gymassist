import Foundation
import SwiftData

enum WorkoutJSONBackupExporter {
    struct ImportSummary {
        let templatesCreated: Int
        let templatesUpdated: Int
        let sessionsCreated: Int
        let sessionsUpdated: Int
        let bodyMetricsCreated: Int
        let bodyMetricsUpdated: Int
        let scheduledWorkoutsCreated: Int
        let scheduledWorkoutsUpdated: Int
        let exerciseGoalsCreated: Int
        let exerciseGoalsUpdated: Int

        var message: String {
            "Шаблоны: +\(templatesCreated), обновлено \(templatesUpdated). Тренировки: +\(sessionsCreated), обновлено \(sessionsUpdated). Замеры: +\(bodyMetricsCreated), обновлено \(bodyMetricsUpdated). План: +\(scheduledWorkoutsCreated), обновлено \(scheduledWorkoutsUpdated). Цели: +\(exerciseGoalsCreated), обновлено \(exerciseGoalsUpdated)."
        }
    }

    enum ImportError: LocalizedError {
        case unsupportedBackup(appName: String, schemaVersion: Int)

        var errorDescription: String? {
            switch self {
            case let .unsupportedBackup(appName, schemaVersion):
                return "Неподдерживаемая JSON-копия: \(appName), schema \(schemaVersion)."
            }
        }
    }

    static func writeBackup(
        templates: [WorkoutTemplate],
        sessions: [WorkoutSession],
        bodyMetrics: [BodyMetric],
        scheduledWorkouts: [ScheduledWorkout],
        exerciseGoals: [ExerciseGoal]
    ) throws -> URL {
        let backup = BackupDocument(
            exportedAt: .now,
            templates: templates.sorted { $0.createdAt < $1.createdAt }.map { TemplateBackup(template: $0) },
            sessions: sessions.sorted { $0.startedAt < $1.startedAt }.map { SessionBackup(session: $0) },
            bodyMetrics: bodyMetrics.sorted { $0.date < $1.date }.map { BodyMetricBackup(metric: $0) },
            scheduledWorkouts: scheduledWorkouts.sorted { $0.scheduledAt < $1.scheduledAt }.map {
                ScheduledWorkoutBackup(scheduledWorkout: $0)
            },
            exerciseGoals: exerciseGoals.sorted { $0.createdAt < $1.createdAt }.map { ExerciseGoalBackup(goal: $0) }
        )

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601

        let data = try encoder.encode(backup)
        let fileName = "gymassist-backup-\(Self.fileDateFormatter.string(from: .now)).json"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
        try data.write(to: url, options: .atomic)
        return url
    }

    static func importBackup(
        from url: URL,
        into context: ModelContext,
        existingTemplates: [WorkoutTemplate],
        existingSessions: [WorkoutSession],
        existingBodyMetrics: [BodyMetric],
        existingScheduledWorkouts: [ScheduledWorkout],
        existingExerciseGoals: [ExerciseGoal]
    ) throws -> ImportSummary {
        let didAccess = url.startAccessingSecurityScopedResource()
        defer {
            if didAccess {
                url.stopAccessingSecurityScopedResource()
            }
        }

        let data = try Data(contentsOf: url)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        let backup = try decoder.decode(BackupDocument.self, from: data)

        guard backup.appName == "Gymassist", (1...6).contains(backup.schemaVersion) else {
            throw ImportError.unsupportedBackup(appName: backup.appName, schemaVersion: backup.schemaVersion)
        }

        var templatesByID = Dictionary(uniqueKeysWithValues: existingTemplates.map { ($0.id, $0) })
        var sessionsByID = Dictionary(uniqueKeysWithValues: existingSessions.map { ($0.id, $0) })
        var bodyMetricsByID = Dictionary(uniqueKeysWithValues: existingBodyMetrics.map { ($0.id, $0) })
        var scheduledWorkoutsByID = Dictionary(uniqueKeysWithValues: existingScheduledWorkouts.map { ($0.id, $0) })
        var exerciseGoalsByID = Dictionary(uniqueKeysWithValues: existingExerciseGoals.map { ($0.id, $0) })
        var templatesCreated = 0
        var templatesUpdated = 0
        var sessionsCreated = 0
        var sessionsUpdated = 0
        var bodyMetricsCreated = 0
        var bodyMetricsUpdated = 0
        var scheduledWorkoutsCreated = 0
        var scheduledWorkoutsUpdated = 0
        var exerciseGoalsCreated = 0
        var exerciseGoalsUpdated = 0

        for templateBackup in backup.templates {
            let template: WorkoutTemplate

            if let existingTemplate = templatesByID[templateBackup.id] {
                template = existingTemplate
                templatesUpdated += 1
            } else {
                template = WorkoutTemplate(
                    id: templateBackup.id,
                    title: templateBackup.title,
                    notes: templateBackup.notes,
                    createdAt: templateBackup.createdAt,
                    updatedAt: templateBackup.updatedAt
                )
                context.insert(template)
                templatesByID[template.id] = template
                templatesCreated += 1
            }

            apply(templateBackup, to: template, in: context)
        }

        for sessionBackup in backup.sessions {
            let session: WorkoutSession

            if let existingSession = sessionsByID[sessionBackup.id] {
                session = existingSession
                sessionsUpdated += 1
            } else {
                session = WorkoutSession(
                    id: sessionBackup.id,
                    templateID: sessionBackup.templateID,
                    title: sessionBackup.title,
                    startedAt: sessionBackup.startedAt,
                    completedAt: sessionBackup.completedAt,
                    notes: sessionBackup.notes,
                    activeRestEndDate: sessionBackup.activeRestEndDate,
                    activeRestDurationSeconds: sessionBackup.activeRestDurationSeconds,
                    activeRestExerciseName: sessionBackup.activeRestExerciseName,
                    activeRestPausedRemainingSeconds: sessionBackup.activeRestPausedRemainingSeconds
                )
                context.insert(session)
                sessionsByID[session.id] = session
                sessionsCreated += 1
            }

            apply(sessionBackup, to: session, in: context)
        }

        for bodyMetricBackup in backup.bodyMetrics {
            let bodyMetric: BodyMetric

            if let existingBodyMetric = bodyMetricsByID[bodyMetricBackup.id] {
                bodyMetric = existingBodyMetric
                bodyMetricsUpdated += 1
            } else {
                bodyMetric = BodyMetric(id: bodyMetricBackup.id)
                context.insert(bodyMetric)
                bodyMetricsByID[bodyMetric.id] = bodyMetric
                bodyMetricsCreated += 1
            }

            apply(bodyMetricBackup, to: bodyMetric)
        }

        for scheduledWorkoutBackup in backup.scheduledWorkouts {
            let scheduledWorkout: ScheduledWorkout

            if let existingScheduledWorkout = scheduledWorkoutsByID[scheduledWorkoutBackup.id] {
                scheduledWorkout = existingScheduledWorkout
                scheduledWorkoutsUpdated += 1
            } else {
                scheduledWorkout = ScheduledWorkout(
                    id: scheduledWorkoutBackup.id,
                    title: scheduledWorkoutBackup.title,
                    repeatRule: scheduledWorkoutBackup.repeatRule
                )
                context.insert(scheduledWorkout)
                scheduledWorkoutsByID[scheduledWorkout.id] = scheduledWorkout
                scheduledWorkoutsCreated += 1
            }

            apply(scheduledWorkoutBackup, to: scheduledWorkout)
        }

        for exerciseGoalBackup in backup.exerciseGoals {
            let goal: ExerciseGoal

            if let existingGoal = exerciseGoalsByID[exerciseGoalBackup.id] {
                goal = existingGoal
                exerciseGoalsUpdated += 1
            } else {
                goal = ExerciseGoal(
                    id: exerciseGoalBackup.id,
                    exerciseName: exerciseGoalBackup.exerciseName,
                    targetWeight: exerciseGoalBackup.targetWeight,
                    targetReps: exerciseGoalBackup.targetReps
                )
                context.insert(goal)
                exerciseGoalsByID[goal.id] = goal
                exerciseGoalsCreated += 1
            }

            apply(exerciseGoalBackup, to: goal)
        }

        try context.save()

        return ImportSummary(
            templatesCreated: templatesCreated,
            templatesUpdated: templatesUpdated,
            sessionsCreated: sessionsCreated,
            sessionsUpdated: sessionsUpdated,
            bodyMetricsCreated: bodyMetricsCreated,
            bodyMetricsUpdated: bodyMetricsUpdated,
            scheduledWorkoutsCreated: scheduledWorkoutsCreated,
            scheduledWorkoutsUpdated: scheduledWorkoutsUpdated,
            exerciseGoalsCreated: exerciseGoalsCreated,
            exerciseGoalsUpdated: exerciseGoalsUpdated
        )
    }

    private static func apply(_ backup: TemplateBackup, to template: WorkoutTemplate, in context: ModelContext) {
        template.title = backup.title
        template.notes = backup.notes
        template.createdAt = backup.createdAt
        template.updatedAt = backup.updatedAt

        for exerciseBackup in backup.exercises {
            let exercise = template.exercises.first { $0.id == exerciseBackup.id } ?? {
                let exercise = WorkoutExerciseTemplate(
                    id: exerciseBackup.id,
                    name: exerciseBackup.name,
                    order: exerciseBackup.order,
                    muscleGroup: MuscleGroup(rawValue: exerciseBackup.muscleGroup) ?? .other,
                    defaultSetRestSeconds: exerciseBackup.defaultSetRestSeconds,
                    exerciseRestSeconds: exerciseBackup.exerciseRestSeconds,
                    notes: exerciseBackup.notes
                )
                context.insert(exercise)
                template.exercises.append(exercise)
                return exercise
            }()

            exercise.name = exerciseBackup.name
            exercise.order = exerciseBackup.order
            exercise.muscleGroup = MuscleGroup(rawValue: exerciseBackup.muscleGroup) ?? .other
            exercise.defaultSetRestSeconds = exerciseBackup.defaultSetRestSeconds
            exercise.exerciseRestSeconds = exerciseBackup.exerciseRestSeconds
            exercise.notes = exerciseBackup.notes

            for setBackup in exerciseBackup.sets {
                let set = exercise.sets.first { $0.id == setBackup.id } ?? {
                    let set = WorkoutSetTemplate(
                        id: setBackup.id,
                        order: setBackup.order,
                        targetWeight: setBackup.targetWeight,
                        targetReps: setBackup.targetReps,
                        restSeconds: setBackup.restSeconds,
                        isWarmup: setBackup.isWarmup,
                        notes: setBackup.notes
                    )
                    context.insert(set)
                    exercise.sets.append(set)
                    return set
                }()

                set.order = setBackup.order
                set.targetWeight = setBackup.targetWeight
                set.targetReps = setBackup.targetReps
                set.restSeconds = setBackup.restSeconds
                set.isWarmup = setBackup.isWarmup
                set.notes = setBackup.notes
            }
        }
    }

    private static func apply(_ backup: SessionBackup, to session: WorkoutSession, in context: ModelContext) {
        session.templateID = backup.templateID
        session.title = backup.title
        session.startedAt = backup.startedAt
        session.completedAt = backup.completedAt
        session.notes = backup.notes
        session.activeRestEndDate = backup.activeRestEndDate
        session.activeRestDurationSeconds = backup.activeRestDurationSeconds
        session.activeRestExerciseName = backup.activeRestExerciseName
        session.activeRestPausedRemainingSeconds = backup.activeRestPausedRemainingSeconds

        for exerciseBackup in backup.exercises {
            let exercise = session.exercises.first { $0.id == exerciseBackup.id } ?? {
                let exercise = WorkoutExerciseSession(
                    id: exerciseBackup.id,
                    templateExerciseID: exerciseBackup.templateExerciseID,
                    name: exerciseBackup.name,
                    order: exerciseBackup.order,
                    muscleGroup: MuscleGroup(rawValue: exerciseBackup.muscleGroup) ?? .other,
                    defaultSetRestSeconds: exerciseBackup.defaultSetRestSeconds,
                    exerciseRestSeconds: exerciseBackup.exerciseRestSeconds,
                    notes: exerciseBackup.notes
                )
                context.insert(exercise)
                session.exercises.append(exercise)
                return exercise
            }()

            exercise.templateExerciseID = exerciseBackup.templateExerciseID
            exercise.name = exerciseBackup.name
            exercise.order = exerciseBackup.order
            exercise.muscleGroup = MuscleGroup(rawValue: exerciseBackup.muscleGroup) ?? .other
            exercise.defaultSetRestSeconds = exerciseBackup.defaultSetRestSeconds
            exercise.exerciseRestSeconds = exerciseBackup.exerciseRestSeconds
            exercise.notes = exerciseBackup.notes

            for setBackup in exerciseBackup.sets {
                let set = exercise.sets.first { $0.id == setBackup.id } ?? {
                    let set = WorkoutSetSession(
                        id: setBackup.id,
                        templateSetID: setBackup.templateSetID,
                        order: setBackup.order,
                        plannedWeight: setBackup.plannedWeight,
                        plannedReps: setBackup.plannedReps,
                        actualWeight: setBackup.actualWeight,
                        actualReps: setBackup.actualReps,
                        restSeconds: setBackup.restSeconds,
                        isWarmup: setBackup.isWarmup,
                        rpe: setBackup.rpe,
                        rir: setBackup.rir,
                        notes: setBackup.notes,
                        completedAt: setBackup.completedAt
                    )
                    context.insert(set)
                    exercise.sets.append(set)
                    return set
                }()

                set.templateSetID = setBackup.templateSetID
                set.order = setBackup.order
                set.plannedWeight = setBackup.plannedWeight
                set.plannedReps = setBackup.plannedReps
                set.actualWeight = setBackup.actualWeight
                set.actualReps = setBackup.actualReps
                set.restSeconds = setBackup.restSeconds
                set.isWarmup = setBackup.isWarmup
                set.rpe = setBackup.rpe
                set.rir = setBackup.rir
                set.notes = setBackup.notes
                set.completedAt = setBackup.completedAt
            }
        }
    }

    private static func apply(_ backup: BodyMetricBackup, to bodyMetric: BodyMetric) {
        bodyMetric.date = backup.date
        bodyMetric.bodyWeight = backup.bodyWeight
        bodyMetric.waist = backup.waist
        bodyMetric.chest = backup.chest
        bodyMetric.hips = backup.hips
        bodyMetric.notes = backup.notes
    }

    private static func apply(_ backup: ScheduledWorkoutBackup, to scheduledWorkout: ScheduledWorkout) {
        scheduledWorkout.templateID = backup.templateID
        scheduledWorkout.title = backup.title
        scheduledWorkout.scheduledAt = backup.scheduledAt
        scheduledWorkout.notes = backup.notes
        scheduledWorkout.createdAt = backup.createdAt
        scheduledWorkout.completedAt = backup.completedAt
        scheduledWorkout.completedSessionID = backup.completedSessionID
        scheduledWorkout.repeatRule = backup.repeatRule
    }

    private static func apply(_ backup: ExerciseGoalBackup, to goal: ExerciseGoal) {
        goal.exerciseName = backup.exerciseName
        goal.targetWeight = backup.targetWeight
        goal.targetReps = backup.targetReps
        goal.targetDate = backup.targetDate
        goal.notes = backup.notes
        goal.createdAt = backup.createdAt
        goal.completedAt = backup.completedAt
        goal.isArchived = backup.isArchived
    }

    private static let fileDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        return formatter
    }()
}

private struct BackupDocument: Codable {
    let appName: String
    let schemaVersion: Int
    let exportedAt: Date
    let templates: [TemplateBackup]
    let sessions: [SessionBackup]
    let bodyMetrics: [BodyMetricBackup]
    let scheduledWorkouts: [ScheduledWorkoutBackup]
    let exerciseGoals: [ExerciseGoalBackup]

    init(
        appName: String = "Gymassist",
        schemaVersion: Int = 6,
        exportedAt: Date,
        templates: [TemplateBackup],
        sessions: [SessionBackup],
        bodyMetrics: [BodyMetricBackup],
        scheduledWorkouts: [ScheduledWorkoutBackup],
        exerciseGoals: [ExerciseGoalBackup]
    ) {
        self.appName = appName
        self.schemaVersion = schemaVersion
        self.exportedAt = exportedAt
        self.templates = templates
        self.sessions = sessions
        self.bodyMetrics = bodyMetrics
        self.scheduledWorkouts = scheduledWorkouts
        self.exerciseGoals = exerciseGoals
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        appName = try container.decode(String.self, forKey: .appName)
        schemaVersion = try container.decode(Int.self, forKey: .schemaVersion)
        exportedAt = try container.decode(Date.self, forKey: .exportedAt)
        templates = try container.decode([TemplateBackup].self, forKey: .templates)
        sessions = try container.decode([SessionBackup].self, forKey: .sessions)
        bodyMetrics = try container.decodeIfPresent([BodyMetricBackup].self, forKey: .bodyMetrics) ?? []
        scheduledWorkouts = try container.decodeIfPresent([ScheduledWorkoutBackup].self, forKey: .scheduledWorkouts) ?? []
        exerciseGoals = try container.decodeIfPresent([ExerciseGoalBackup].self, forKey: .exerciseGoals) ?? []
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(appName, forKey: .appName)
        try container.encode(schemaVersion, forKey: .schemaVersion)
        try container.encode(exportedAt, forKey: .exportedAt)
        try container.encode(templates, forKey: .templates)
        try container.encode(sessions, forKey: .sessions)
        try container.encode(bodyMetrics, forKey: .bodyMetrics)
        try container.encode(scheduledWorkouts, forKey: .scheduledWorkouts)
        try container.encode(exerciseGoals, forKey: .exerciseGoals)
    }

    private enum CodingKeys: String, CodingKey {
        case appName
        case schemaVersion
        case exportedAt
        case templates
        case sessions
        case bodyMetrics
        case scheduledWorkouts
        case exerciseGoals
    }
}

private struct TemplateBackup: Codable {
    let id: UUID
    let title: String
    let notes: String
    let createdAt: Date
    let updatedAt: Date
    let exercises: [TemplateExerciseBackup]

    init(template: WorkoutTemplate) {
        id = template.id
        title = template.title
        notes = template.notes
        createdAt = template.createdAt
        updatedAt = template.updatedAt
        exercises = template.sortedExercises.map { TemplateExerciseBackup(exercise: $0) }
    }
}

private struct TemplateExerciseBackup: Codable {
    let id: UUID
    let name: String
    let order: Int
    let muscleGroup: String
    let defaultSetRestSeconds: Int
    let exerciseRestSeconds: Int
    let notes: String
    let sets: [TemplateSetBackup]

    init(exercise: WorkoutExerciseTemplate) {
        id = exercise.id
        name = exercise.name
        order = exercise.order
        muscleGroup = exercise.muscleGroup.rawValue
        defaultSetRestSeconds = exercise.defaultSetRestSeconds
        exerciseRestSeconds = exercise.exerciseRestSeconds
        notes = exercise.notes
        sets = exercise.sortedSets.map { TemplateSetBackup(set: $0) }
    }
}

private struct TemplateSetBackup: Codable {
    let id: UUID
    let order: Int
    let targetWeight: Double
    let targetReps: Int
    let restSeconds: Int?
    let isWarmup: Bool
    let notes: String

    init(set: WorkoutSetTemplate) {
        id = set.id
        order = set.order
        targetWeight = set.targetWeight
        targetReps = set.targetReps
        restSeconds = set.restSeconds
        isWarmup = set.isWarmup
        notes = set.notes
    }
}

private struct SessionBackup: Codable {
    let id: UUID
    let templateID: UUID?
    let title: String
    let startedAt: Date
    let completedAt: Date?
    let notes: String
    let activeRestEndDate: Date?
    let activeRestDurationSeconds: Int?
    let activeRestExerciseName: String?
    let activeRestPausedRemainingSeconds: Int?
    let exercises: [SessionExerciseBackup]

    init(session: WorkoutSession) {
        id = session.id
        templateID = session.templateID
        title = session.title
        startedAt = session.startedAt
        completedAt = session.completedAt
        notes = session.notes
        activeRestEndDate = session.activeRestEndDate
        activeRestDurationSeconds = session.activeRestDurationSeconds
        activeRestExerciseName = session.activeRestExerciseName
        activeRestPausedRemainingSeconds = session.activeRestPausedRemainingSeconds
        exercises = session.sortedExercises.map { SessionExerciseBackup(exercise: $0) }
    }
}

private struct SessionExerciseBackup: Codable {
    let id: UUID
    let templateExerciseID: UUID?
    let name: String
    let order: Int
    let muscleGroup: String
    let defaultSetRestSeconds: Int
    let exerciseRestSeconds: Int
    let notes: String
    let sets: [SessionSetBackup]

    init(exercise: WorkoutExerciseSession) {
        id = exercise.id
        templateExerciseID = exercise.templateExerciseID
        name = exercise.name
        order = exercise.order
        muscleGroup = exercise.muscleGroup.rawValue
        defaultSetRestSeconds = exercise.defaultSetRestSeconds
        exerciseRestSeconds = exercise.exerciseRestSeconds
        notes = exercise.notes
        sets = exercise.sortedSets.map { SessionSetBackup(set: $0) }
    }
}

private struct SessionSetBackup: Codable {
    let id: UUID
    let templateSetID: UUID?
    let order: Int
    let plannedWeight: Double
    let plannedReps: Int
    let actualWeight: Double
    let actualReps: Int
    let restSeconds: Int
    let isWarmup: Bool
    let rpe: Double?
    let rir: Int?
    let notes: String
    let completedAt: Date?

    init(set: WorkoutSetSession) {
        id = set.id
        templateSetID = set.templateSetID
        order = set.order
        plannedWeight = set.plannedWeight
        plannedReps = set.plannedReps
        actualWeight = set.actualWeight
        actualReps = set.actualReps
        restSeconds = set.restSeconds
        isWarmup = set.isWarmup
        rpe = set.rpe
        rir = set.rir
        notes = set.notes
        completedAt = set.completedAt
    }
}

private struct BodyMetricBackup: Codable {
    let id: UUID
    let date: Date
    let bodyWeight: Double?
    let waist: Double?
    let chest: Double?
    let hips: Double?
    let notes: String

    init(metric: BodyMetric) {
        id = metric.id
        date = metric.date
        bodyWeight = metric.bodyWeight
        waist = metric.waist
        chest = metric.chest
        hips = metric.hips
        notes = metric.notes
    }
}

private struct ScheduledWorkoutBackup: Codable {
    let id: UUID
    let templateID: UUID?
    let title: String
    let scheduledAt: Date
    let notes: String
    let createdAt: Date
    let completedAt: Date?
    let completedSessionID: UUID?
    let repeatRuleRawValue: String?

    var repeatRule: ScheduledWorkoutRepeatRule {
        ScheduledWorkoutRepeatRule(rawValue: repeatRuleRawValue ?? "") ?? .none
    }

    init(scheduledWorkout: ScheduledWorkout) {
        id = scheduledWorkout.id
        templateID = scheduledWorkout.templateID
        title = scheduledWorkout.title
        scheduledAt = scheduledWorkout.scheduledAt
        notes = scheduledWorkout.notes
        createdAt = scheduledWorkout.createdAt
        completedAt = scheduledWorkout.completedAt
        completedSessionID = scheduledWorkout.completedSessionID
        repeatRuleRawValue = scheduledWorkout.repeatRuleRawValue
    }
}

private struct ExerciseGoalBackup: Codable {
    let id: UUID
    let exerciseName: String
    let targetWeight: Double
    let targetReps: Int
    let targetDate: Date?
    let notes: String
    let createdAt: Date
    let completedAt: Date?
    let isArchived: Bool

    init(goal: ExerciseGoal) {
        id = goal.id
        exerciseName = goal.exerciseName
        targetWeight = goal.targetWeight
        targetReps = goal.targetReps
        targetDate = goal.targetDate
        notes = goal.notes
        createdAt = goal.createdAt
        completedAt = goal.completedAt
        isArchived = goal.isArchived
    }
}
