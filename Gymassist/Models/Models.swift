import Foundation
import SwiftData

enum MuscleGroup: String, CaseIterable, Codable, Hashable, Identifiable {
    case chest = "Грудь"
    case back = "Спина"
    case legs = "Ноги"
    case shoulders = "Плечи"
    case arms = "Руки"
    case core = "Пресс"
    case cardio = "Кардио"
    case other = "Другое"

    var id: String { rawValue }
}

enum ScheduledWorkoutRepeatRule: String, CaseIterable, Codable, Hashable, Identifiable {
    case none
    case weekly

    var id: String { rawValue }

    var title: String {
        switch self {
        case .none:
            return "Не повторять"
        case .weekly:
            return "Каждую неделю"
        }
    }

    var shortTitle: String {
        switch self {
        case .none:
            return "без повтора"
        case .weekly:
            return "еженедельно"
        }
    }

    func nextDate(after date: Date) -> Date? {
        switch self {
        case .none:
            return nil
        case .weekly:
            return Calendar.current.date(byAdding: .day, value: 7, to: date)
        }
    }
}

@Model
final class WorkoutTemplate: Identifiable {
    @Attribute(.unique) var id: UUID
    var title: String
    var notes: String
    var createdAt: Date
    var updatedAt: Date

    @Relationship(deleteRule: .cascade, inverse: \WorkoutExerciseTemplate.workout)
    var exercises: [WorkoutExerciseTemplate]

    init(
        id: UUID = UUID(),
        title: String,
        notes: String = "",
        createdAt: Date = .now,
        updatedAt: Date = .now,
        exercises: [WorkoutExerciseTemplate] = []
    ) {
        self.id = id
        self.title = title
        self.notes = notes
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.exercises = exercises
    }

    var sortedExercises: [WorkoutExerciseTemplate] {
        exercises.sorted { $0.order < $1.order }
    }
}

@Model
final class WorkoutExerciseTemplate: Identifiable {
    var id: UUID
    var name: String
    var order: Int
    var muscleGroupRawValue: String
    var defaultSetRestSeconds: Int
    var exerciseRestSeconds: Int
    var notes: String
    var workout: WorkoutTemplate?

    @Relationship(deleteRule: .cascade, inverse: \WorkoutSetTemplate.exercise)
    var sets: [WorkoutSetTemplate]

    init(
        id: UUID = UUID(),
        name: String,
        order: Int,
        muscleGroup: MuscleGroup = .other,
        defaultSetRestSeconds: Int = 60,
        exerciseRestSeconds: Int = 90,
        notes: String = "",
        workout: WorkoutTemplate? = nil,
        sets: [WorkoutSetTemplate] = []
    ) {
        self.id = id
        self.name = name
        self.order = order
        self.muscleGroupRawValue = muscleGroup.rawValue
        self.defaultSetRestSeconds = defaultSetRestSeconds
        self.exerciseRestSeconds = exerciseRestSeconds
        self.notes = notes
        self.workout = workout
        self.sets = sets
    }

    var muscleGroup: MuscleGroup {
        get { MuscleGroup(rawValue: muscleGroupRawValue) ?? .other }
        set { muscleGroupRawValue = newValue.rawValue }
    }

    var sortedSets: [WorkoutSetTemplate] {
        sets.sorted { $0.order < $1.order }
    }
}

@Model
final class WorkoutSetTemplate: Identifiable {
    var id: UUID
    var order: Int
    var targetWeight: Double
    var targetReps: Int
    var restSeconds: Int?
    var isWarmup: Bool
    var notes: String
    var exercise: WorkoutExerciseTemplate?

    init(
        id: UUID = UUID(),
        order: Int,
        targetWeight: Double = 0,
        targetReps: Int = 10,
        restSeconds: Int? = nil,
        isWarmup: Bool = false,
        notes: String = "",
        exercise: WorkoutExerciseTemplate? = nil
    ) {
        self.id = id
        self.order = order
        self.targetWeight = targetWeight
        self.targetReps = targetReps
        self.restSeconds = restSeconds
        self.isWarmup = isWarmup
        self.notes = notes
        self.exercise = exercise
    }
}

@Model
final class WorkoutSession: Identifiable {
    @Attribute(.unique) var id: UUID
    var templateID: UUID?
    var title: String
    var startedAt: Date
    var completedAt: Date?
    var notes: String
    var activeRestEndDate: Date?
    var activeRestDurationSeconds: Int?
    var activeRestExerciseName: String?
    var activeRestPausedRemainingSeconds: Int?

    @Relationship(deleteRule: .cascade, inverse: \WorkoutExerciseSession.session)
    var exercises: [WorkoutExerciseSession]

    init(
        id: UUID = UUID(),
        templateID: UUID? = nil,
        title: String,
        startedAt: Date = .now,
        completedAt: Date? = nil,
        notes: String = "",
        activeRestEndDate: Date? = nil,
        activeRestDurationSeconds: Int? = nil,
        activeRestExerciseName: String? = nil,
        activeRestPausedRemainingSeconds: Int? = nil,
        exercises: [WorkoutExerciseSession] = []
    ) {
        self.id = id
        self.templateID = templateID
        self.title = title
        self.startedAt = startedAt
        self.completedAt = completedAt
        self.notes = notes
        self.activeRestEndDate = activeRestEndDate
        self.activeRestDurationSeconds = activeRestDurationSeconds
        self.activeRestExerciseName = activeRestExerciseName
        self.activeRestPausedRemainingSeconds = activeRestPausedRemainingSeconds
        self.exercises = exercises
    }

    var sortedExercises: [WorkoutExerciseSession] {
        exercises.sorted { $0.order < $1.order }
    }

    var duration: TimeInterval {
        (completedAt ?? .now).timeIntervalSince(startedAt)
    }

    var totalVolume: Double {
        exercises
            .flatMap(\.sets)
            .filter { $0.isCompleted && !$0.isWarmup }
            .reduce(0) { $0 + $1.volume }
    }

    var completedSetsCount: Int {
        exercises.flatMap(\.sets).filter(\.isCompleted).count
    }

    static func make(from template: WorkoutTemplate, previousSession: WorkoutSession? = nil) -> WorkoutSession {
        let session = WorkoutSession(templateID: template.id, title: template.title)

        for exerciseTemplate in template.sortedExercises {
            let previousExercise = previousSession?.sortedExercises.first {
                $0.templateExerciseID == exerciseTemplate.id ||
                $0.name.localizedCaseInsensitiveCompare(exerciseTemplate.name) == .orderedSame
            }

            let sessionExercise = WorkoutExerciseSession(
                templateExerciseID: exerciseTemplate.id,
                name: exerciseTemplate.name,
                order: exerciseTemplate.order,
                muscleGroup: exerciseTemplate.muscleGroup,
                defaultSetRestSeconds: exerciseTemplate.defaultSetRestSeconds,
                exerciseRestSeconds: exerciseTemplate.exerciseRestSeconds,
                notes: exerciseTemplate.notes
            )

            for setTemplate in exerciseTemplate.sortedSets {
                let previousSet = previousExercise?.sortedSets.first {
                    $0.order == setTemplate.order && $0.isCompleted
                }

                let setSession = WorkoutSetSession(
                    templateSetID: setTemplate.id,
                    order: setTemplate.order,
                    plannedWeight: setTemplate.targetWeight,
                    plannedReps: setTemplate.targetReps,
                    actualWeight: previousSet?.actualWeight ?? setTemplate.targetWeight,
                    actualReps: previousSet?.actualReps ?? setTemplate.targetReps,
                    restSeconds: setTemplate.restSeconds ?? exerciseTemplate.defaultSetRestSeconds,
                    isWarmup: setTemplate.isWarmup,
                    notes: setTemplate.notes
                )
                sessionExercise.sets.append(setSession)
            }

            session.exercises.append(sessionExercise)
        }

        return session
    }
}

@Model
final class WorkoutExerciseSession: Identifiable {
    var id: UUID
    var templateExerciseID: UUID?
    var name: String
    var order: Int
    var muscleGroupRawValue: String
    var defaultSetRestSeconds: Int
    var exerciseRestSeconds: Int
    var notes: String
    var session: WorkoutSession?

    @Relationship(deleteRule: .cascade, inverse: \WorkoutSetSession.exercise)
    var sets: [WorkoutSetSession]

    init(
        id: UUID = UUID(),
        templateExerciseID: UUID? = nil,
        name: String,
        order: Int,
        muscleGroup: MuscleGroup = .other,
        defaultSetRestSeconds: Int = 60,
        exerciseRestSeconds: Int = 90,
        notes: String = "",
        session: WorkoutSession? = nil,
        sets: [WorkoutSetSession] = []
    ) {
        self.id = id
        self.templateExerciseID = templateExerciseID
        self.name = name
        self.order = order
        self.muscleGroupRawValue = muscleGroup.rawValue
        self.defaultSetRestSeconds = defaultSetRestSeconds
        self.exerciseRestSeconds = exerciseRestSeconds
        self.notes = notes
        self.session = session
        self.sets = sets
    }

    var muscleGroup: MuscleGroup {
        get { MuscleGroup(rawValue: muscleGroupRawValue) ?? .other }
        set { muscleGroupRawValue = newValue.rawValue }
    }

    var sortedSets: [WorkoutSetSession] {
        sets.sorted { $0.order < $1.order }
    }
}

@Model
final class WorkoutSetSession: Identifiable {
    var id: UUID
    var templateSetID: UUID?
    var order: Int
    var plannedWeight: Double
    var plannedReps: Int
    var actualWeight: Double
    var actualReps: Int
    var restSeconds: Int
    var isWarmup: Bool
    var rpe: Double?
    var rir: Int?
    var notes: String
    var completedAt: Date?
    var exercise: WorkoutExerciseSession?

    init(
        id: UUID = UUID(),
        templateSetID: UUID? = nil,
        order: Int,
        plannedWeight: Double,
        plannedReps: Int,
        actualWeight: Double,
        actualReps: Int,
        restSeconds: Int,
        isWarmup: Bool = false,
        rpe: Double? = nil,
        rir: Int? = nil,
        notes: String = "",
        completedAt: Date? = nil,
        exercise: WorkoutExerciseSession? = nil
    ) {
        self.id = id
        self.templateSetID = templateSetID
        self.order = order
        self.plannedWeight = plannedWeight
        self.plannedReps = plannedReps
        self.actualWeight = actualWeight
        self.actualReps = actualReps
        self.restSeconds = restSeconds
        self.isWarmup = isWarmup
        self.rpe = rpe
        self.rir = rir
        self.notes = notes
        self.completedAt = completedAt
        self.exercise = exercise
    }

    var isCompleted: Bool {
        completedAt != nil
    }

    var volume: Double {
        guard isCompleted else { return 0 }
        return actualWeight * Double(actualReps)
    }

    var estimatedOneRepMax: Double {
        guard isCompleted, actualWeight > 0, actualReps > 0 else { return 0 }
        return actualWeight * (1 + Double(actualReps) / 30)
    }
}

@Model
final class BodyMetric: Identifiable {
    @Attribute(.unique) var id: UUID
    var date: Date
    var bodyWeight: Double?
    var waist: Double?
    var chest: Double?
    var hips: Double?
    var notes: String

    init(
        id: UUID = UUID(),
        date: Date = .now,
        bodyWeight: Double? = nil,
        waist: Double? = nil,
        chest: Double? = nil,
        hips: Double? = nil,
        notes: String = ""
    ) {
        self.id = id
        self.date = date
        self.bodyWeight = bodyWeight
        self.waist = waist
        self.chest = chest
        self.hips = hips
        self.notes = notes
    }
}

@Model
final class ScheduledWorkout: Identifiable {
    @Attribute(.unique) var id: UUID
    var templateID: UUID?
    var title: String
    var scheduledAt: Date
    var notes: String
    var createdAt: Date
    var completedAt: Date?
    var completedSessionID: UUID?
    var repeatRuleRawValue: String?

    init(
        id: UUID = UUID(),
        templateID: UUID? = nil,
        title: String,
        scheduledAt: Date = .now,
        notes: String = "",
        createdAt: Date = .now,
        completedAt: Date? = nil,
        completedSessionID: UUID? = nil,
        repeatRule: ScheduledWorkoutRepeatRule = .none
    ) {
        self.id = id
        self.templateID = templateID
        self.title = title
        self.scheduledAt = scheduledAt
        self.notes = notes
        self.createdAt = createdAt
        self.completedAt = completedAt
        self.completedSessionID = completedSessionID
        self.repeatRuleRawValue = repeatRule == .none ? nil : repeatRule.rawValue
    }

    var isCompleted: Bool {
        completedAt != nil
    }

    var repeatRule: ScheduledWorkoutRepeatRule {
        get { ScheduledWorkoutRepeatRule(rawValue: repeatRuleRawValue ?? "") ?? .none }
        set { repeatRuleRawValue = newValue == .none ? nil : newValue.rawValue }
    }
}

@Model
final class ExerciseGoal: Identifiable {
    @Attribute(.unique) var id: UUID
    var exerciseName: String
    var targetWeight: Double
    var targetReps: Int
    var targetDate: Date?
    var notes: String
    var createdAt: Date
    var completedAt: Date?
    var isArchived: Bool

    init(
        id: UUID = UUID(),
        exerciseName: String,
        targetWeight: Double,
        targetReps: Int,
        targetDate: Date? = nil,
        notes: String = "",
        createdAt: Date = .now,
        completedAt: Date? = nil,
        isArchived: Bool = false
    ) {
        self.id = id
        self.exerciseName = exerciseName
        self.targetWeight = targetWeight
        self.targetReps = targetReps
        self.targetDate = targetDate
        self.notes = notes
        self.createdAt = createdAt
        self.completedAt = completedAt
        self.isArchived = isArchived
    }

    var targetEstimatedOneRepMax: Double {
        guard targetWeight > 0, targetReps > 0 else { return 0 }
        return targetWeight * (1 + Double(targetReps) / 30)
    }
}

extension WorkoutSession {
    static func makeQuickStart(title: String = "Быстрая тренировка") -> WorkoutSession {
        let session = WorkoutSession(title: title)
        session.exercises.append(.blank(order: 0))
        return session
    }
}

extension WorkoutTemplate {
    var plannedSetsCount: Int {
        exercises.flatMap(\.sets).count
    }

    var plannedWorkSetsCount: Int {
        exercises.flatMap(\.sets).filter { !$0.isWarmup }.count
    }

    var plannedVolume: Double {
        exercises.reduce(0) { $0 + $1.plannedVolume }
    }

    var estimatedDuration: TimeInterval {
        let orderedExercises = sortedExercises
        var totalSeconds = 0

        for (exerciseIndex, exercise) in orderedExercises.enumerated() {
            let sortedSets = exercise.sortedSets

            for (setIndex, set) in sortedSets.enumerated() {
                totalSeconds += 45

                let isLastSetInExercise = setIndex == sortedSets.count - 1
                let isLastExercise = exerciseIndex == orderedExercises.count - 1

                if isLastSetInExercise {
                    if !isLastExercise {
                        totalSeconds += exercise.exerciseRestSeconds
                    }
                } else {
                    totalSeconds += set.restSeconds ?? exercise.defaultSetRestSeconds
                }
            }
        }

        return TimeInterval(totalSeconds)
    }
}

extension WorkoutExerciseTemplate {
    var plannedVolume: Double {
        sets
            .filter { !$0.isWarmup }
            .reduce(0) { $0 + ($1.targetWeight * Double($1.targetReps)) }
    }
}

extension WorkoutExerciseSession {
    static func blank(order: Int, name: String = "Новое упражнение") -> WorkoutExerciseSession {
        let exercise = WorkoutExerciseSession(
            name: name,
            order: order,
            muscleGroup: .other,
            defaultSetRestSeconds: 60,
            exerciseRestSeconds: 90
        )
        exercise.sets.append(.blank(order: 0))
        return exercise
    }
}

extension WorkoutSetSession {
    static func blank(order: Int) -> WorkoutSetSession {
        WorkoutSetSession(
            order: order,
            plannedWeight: 0,
            plannedReps: 10,
            actualWeight: 0,
            actualReps: 10,
            restSeconds: 60
        )
    }
}
