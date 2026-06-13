import Foundation
import SwiftData

struct WorkoutTemplateDraft {
    var title: String
    var notes: String
    var exercises: [ExerciseDraft]

    init(title: String = "", notes: String = "", exercises: [ExerciseDraft] = [.blank(order: 0)]) {
        self.title = title
        self.notes = notes
        self.exercises = exercises
    }

    init(template: WorkoutTemplate?) {
        guard let template else {
            self.init()
            return
        }

        title = template.title
        notes = template.notes
        exercises = template.sortedExercises.map { ExerciseDraft(exercise: $0) }

        if exercises.isEmpty {
            exercises = [.blank(order: 0)]
        }
    }

    var canSave: Bool {
        !title.trimmed.isEmpty &&
        exercises.contains { !$0.name.trimmed.isEmpty && !$0.sets.isEmpty }
    }

    mutating func addExercise() {
        exercises.append(.blank(order: exercises.count))
    }

    mutating func reindexExercises() {
        for index in exercises.indices {
            exercises[index].order = index
            exercises[index].reindexSets()
        }
    }

    @discardableResult
    func insert(into context: ModelContext) -> WorkoutTemplate {
        let template = WorkoutTemplate(
            title: title.trimmed,
            notes: notes.trimmed,
            createdAt: .now,
            updatedAt: .now
        )
        context.insert(template)
        replaceExercises(on: template, in: context)
        return template
    }

    func apply(to template: WorkoutTemplate, in context: ModelContext) {
        template.title = title.trimmed
        template.notes = notes.trimmed
        template.updatedAt = .now
        replaceExercises(on: template, in: context)
    }

    private func replaceExercises(on template: WorkoutTemplate, in context: ModelContext) {
        let oldExercises = template.exercises
        template.exercises.removeAll()
        oldExercises.forEach { context.delete($0) }

        for (exerciseIndex, exerciseDraft) in exercises.enumerated() where !exerciseDraft.name.trimmed.isEmpty {
            let exercise = WorkoutExerciseTemplate(
                name: exerciseDraft.name.trimmed,
                order: exerciseIndex,
                muscleGroup: exerciseDraft.muscleGroup,
                defaultSetRestSeconds: exerciseDraft.defaultSetRestSeconds,
                exerciseRestSeconds: exerciseDraft.exerciseRestSeconds,
                notes: exerciseDraft.notes.trimmed
            )
            context.insert(exercise)
            template.exercises.append(exercise)

            for (setIndex, setDraft) in exerciseDraft.sets.enumerated() {
                let set = WorkoutSetTemplate(
                    order: setIndex,
                    targetWeight: max(0, setDraft.targetWeight),
                    targetReps: max(0, setDraft.targetReps),
                    restSeconds: setDraft.restSecondsOverride,
                    isWarmup: setDraft.isWarmup,
                    notes: setDraft.notes.trimmed
                )
                context.insert(set)
                exercise.sets.append(set)
            }
        }
    }

    static var sampleStrength: WorkoutTemplateDraft {
        WorkoutTemplateDraft(
            title: "Грудь и трицепс",
            notes: "Фокус на жимах. Разминку можно не учитывать в рабочем объеме.",
            exercises: [
                ExerciseDraft(
                    name: "Жим лежа",
                    order: 0,
                    muscleGroup: .chest,
                    defaultSetRestSeconds: 60,
                    exerciseRestSeconds: 120,
                    notes: "Лопатки сведены, стопы плотно на полу.",
                    sets: [
                        SetDraft(order: 0, targetWeight: 20, targetReps: 10, restSecondsOverride: 60, isWarmup: true),
                        SetDraft(order: 1, targetWeight: 40, targetReps: 8, restSecondsOverride: 60),
                        SetDraft(order: 2, targetWeight: 60, targetReps: 8, restSecondsOverride: 60),
                        SetDraft(order: 3, targetWeight: 60, targetReps: 8, restSecondsOverride: 60)
                    ]
                ),
                ExerciseDraft(
                    name: "Жим гантелей на наклонной",
                    order: 1,
                    muscleGroup: .chest,
                    defaultSetRestSeconds: 75,
                    exerciseRestSeconds: 90,
                    notes: "",
                    sets: [
                        SetDraft(order: 0, targetWeight: 22, targetReps: 10),
                        SetDraft(order: 1, targetWeight: 24, targetReps: 8),
                        SetDraft(order: 2, targetWeight: 24, targetReps: 8)
                    ]
                ),
                ExerciseDraft(
                    name: "Разгибание рук на блоке",
                    order: 2,
                    muscleGroup: .arms,
                    defaultSetRestSeconds: 45,
                    exerciseRestSeconds: 0,
                    notes: "",
                    sets: [
                        SetDraft(order: 0, targetWeight: 25, targetReps: 12),
                        SetDraft(order: 1, targetWeight: 30, targetReps: 10),
                        SetDraft(order: 2, targetWeight: 30, targetReps: 10)
                    ]
                )
            ]
        )
    }
}

struct ExerciseDraft: Identifiable {
    var id: UUID
    var name: String
    var order: Int
    var muscleGroup: MuscleGroup
    var defaultSetRestSeconds: Int
    var exerciseRestSeconds: Int
    var notes: String
    var sets: [SetDraft]

    init(
        id: UUID = UUID(),
        name: String,
        order: Int,
        muscleGroup: MuscleGroup = .other,
        defaultSetRestSeconds: Int = 60,
        exerciseRestSeconds: Int = 90,
        notes: String = "",
        sets: [SetDraft] = []
    ) {
        self.id = id
        self.name = name
        self.order = order
        self.muscleGroup = muscleGroup
        self.defaultSetRestSeconds = defaultSetRestSeconds
        self.exerciseRestSeconds = exerciseRestSeconds
        self.notes = notes
        self.sets = sets
    }

    init(exercise: WorkoutExerciseTemplate) {
        id = exercise.id
        name = exercise.name
        order = exercise.order
        muscleGroup = exercise.muscleGroup
        defaultSetRestSeconds = exercise.defaultSetRestSeconds
        exerciseRestSeconds = exercise.exerciseRestSeconds
        notes = exercise.notes
        sets = exercise.sortedSets.map { SetDraft(set: $0) }

        if sets.isEmpty {
            sets = [.blank(order: 0)]
        }
    }

    init(sessionExercise: WorkoutExerciseSession) {
        id = sessionExercise.id
        name = sessionExercise.name
        order = sessionExercise.order
        muscleGroup = sessionExercise.muscleGroup
        defaultSetRestSeconds = sessionExercise.defaultSetRestSeconds
        exerciseRestSeconds = sessionExercise.exerciseRestSeconds
        notes = sessionExercise.notes
        sets = sessionExercise.sortedSets.map { SetDraft(sessionSet: $0) }

        if sets.isEmpty {
            sets = [.blank(order: 0)]
        }
    }

    mutating func addSet() {
        let last = sets.last
        sets.append(SetDraft(
            order: sets.count,
            targetWeight: last?.targetWeight ?? 0,
            targetReps: last?.targetReps ?? 10,
            restSecondsOverride: last?.restSecondsOverride,
            isWarmup: false
        ))
    }

    mutating func reindexSets() {
        for index in sets.indices {
            sets[index].order = index
        }
    }

    static func blank(order: Int) -> ExerciseDraft {
        ExerciseDraft(
            name: "",
            order: order,
            muscleGroup: .other,
            defaultSetRestSeconds: 60,
            exerciseRestSeconds: 90,
            notes: "",
            sets: [.blank(order: 0), .blank(order: 1), .blank(order: 2)]
        )
    }
}

struct SetDraft: Identifiable {
    var id: UUID
    var order: Int
    var targetWeight: Double
    var targetReps: Int
    var restSecondsOverride: Int?
    var isWarmup: Bool
    var notes: String

    init(
        id: UUID = UUID(),
        order: Int,
        targetWeight: Double = 0,
        targetReps: Int = 10,
        restSecondsOverride: Int? = nil,
        isWarmup: Bool = false,
        notes: String = ""
    ) {
        self.id = id
        self.order = order
        self.targetWeight = targetWeight
        self.targetReps = targetReps
        self.restSecondsOverride = restSecondsOverride
        self.isWarmup = isWarmup
        self.notes = notes
    }

    init(set: WorkoutSetTemplate) {
        id = set.id
        order = set.order
        targetWeight = set.targetWeight
        targetReps = set.targetReps
        restSecondsOverride = set.restSeconds
        isWarmup = set.isWarmup
        notes = set.notes
    }

    init(sessionSet: WorkoutSetSession) {
        id = sessionSet.id
        order = sessionSet.order
        targetWeight = sessionSet.plannedWeight
        targetReps = sessionSet.plannedReps
        restSecondsOverride = sessionSet.restSeconds
        isWarmup = sessionSet.isWarmup
        notes = sessionSet.notes
    }

    static func blank(order: Int) -> SetDraft {
        SetDraft(order: order, targetWeight: 0, targetReps: 10)
    }
}

private extension String {
    var trimmed: String {
        trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
