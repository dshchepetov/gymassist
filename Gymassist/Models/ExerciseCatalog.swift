import Foundation

struct ExercisePreset: Identifiable, Hashable {
    let id: String
    let name: String
    let muscleGroup: MuscleGroup
    let defaultSetRestSeconds: Int
    let exerciseRestSeconds: Int
    let notes: String

    init(
        name: String,
        muscleGroup: MuscleGroup,
        defaultSetRestSeconds: Int,
        exerciseRestSeconds: Int,
        notes: String = ""
    ) {
        self.id = name
        self.name = name
        self.muscleGroup = muscleGroup
        self.defaultSetRestSeconds = defaultSetRestSeconds
        self.exerciseRestSeconds = exerciseRestSeconds
        self.notes = notes
    }
}

enum ExerciseCatalog {
    static let presets: [ExercisePreset] = [
        ExercisePreset(name: "Жим лежа", muscleGroup: .chest, defaultSetRestSeconds: 90, exerciseRestSeconds: 120),
        ExercisePreset(name: "Жим гантелей на наклонной", muscleGroup: .chest, defaultSetRestSeconds: 75, exerciseRestSeconds: 90),
        ExercisePreset(name: "Разводка гантелей", muscleGroup: .chest, defaultSetRestSeconds: 60, exerciseRestSeconds: 75),
        ExercisePreset(name: "Подтягивания", muscleGroup: .back, defaultSetRestSeconds: 90, exerciseRestSeconds: 120),
        ExercisePreset(name: "Тяга штанги в наклоне", muscleGroup: .back, defaultSetRestSeconds: 90, exerciseRestSeconds: 120),
        ExercisePreset(name: "Тяга верхнего блока", muscleGroup: .back, defaultSetRestSeconds: 75, exerciseRestSeconds: 90),
        ExercisePreset(name: "Присед со штангой", muscleGroup: .legs, defaultSetRestSeconds: 120, exerciseRestSeconds: 150),
        ExercisePreset(name: "Румынская тяга", muscleGroup: .legs, defaultSetRestSeconds: 120, exerciseRestSeconds: 150),
        ExercisePreset(name: "Жим ногами", muscleGroup: .legs, defaultSetRestSeconds: 90, exerciseRestSeconds: 120),
        ExercisePreset(name: "Жим штанги стоя", muscleGroup: .shoulders, defaultSetRestSeconds: 90, exerciseRestSeconds: 120),
        ExercisePreset(name: "Махи гантелями в стороны", muscleGroup: .shoulders, defaultSetRestSeconds: 45, exerciseRestSeconds: 60),
        ExercisePreset(name: "Подъем штанги на бицепс", muscleGroup: .arms, defaultSetRestSeconds: 60, exerciseRestSeconds: 75),
        ExercisePreset(name: "Разгибание рук на блоке", muscleGroup: .arms, defaultSetRestSeconds: 45, exerciseRestSeconds: 60),
        ExercisePreset(name: "Планка", muscleGroup: .core, defaultSetRestSeconds: 45, exerciseRestSeconds: 60),
        ExercisePreset(name: "Скручивания", muscleGroup: .core, defaultSetRestSeconds: 30, exerciseRestSeconds: 45),
        ExercisePreset(name: "Беговая дорожка", muscleGroup: .cardio, defaultSetRestSeconds: 0, exerciseRestSeconds: 60)
    ]

    static func presets(for group: MuscleGroup) -> [ExercisePreset] {
        presets.filter { $0.muscleGroup == group }
    }
}
