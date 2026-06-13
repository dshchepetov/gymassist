import SwiftData
import SwiftUI

struct WorkoutTemplateEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    private let template: WorkoutTemplate?
    @State private var draft: WorkoutTemplateDraft

    init(template: WorkoutTemplate?) {
        self.template = template
        _draft = State(initialValue: WorkoutTemplateDraft(template: template))
    }

    var body: some View {
        Form {
            Section("Тренировка") {
                TextField("Название", text: $draft.title)

                TextField("Комментарий", text: $draft.notes, axis: .vertical)
                    .lineLimit(3...6)
            }

            Section("Упражнения") {
                ForEach($draft.exercises) { $exercise in
                    NavigationLink {
                        ExerciseDraftEditorView(exercise: $exercise)
                    } label: {
                        ExerciseDraftRow(exercise: exercise)
                    }
                }
                .onDelete { offsets in
                    draft.exercises.remove(atOffsets: offsets)
                    if draft.exercises.isEmpty {
                        draft.addExercise()
                    }
                    draft.reindexExercises()
                }
                .onMove { offsets, destination in
                    draft.exercises.move(fromOffsets: offsets, toOffset: destination)
                    draft.reindexExercises()
                }

                Button {
                    draft.addExercise()
                } label: {
                    Label("Добавить упражнение", systemImage: "plus.circle.fill")
                }
            }
        }
        .navigationTitle(template == nil ? "Новая тренировка" : "Редактор")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Отмена") {
                    dismiss()
                }
            }

            ToolbarItem(placement: .confirmationAction) {
                Button("Сохранить") {
                    save()
                }
                .disabled(!draft.canSave)
            }
        }
    }

    private func save() {
        var finalDraft = draft
        finalDraft.reindexExercises()

        if let template {
            finalDraft.apply(to: template, in: modelContext)
        } else {
            finalDraft.insert(into: modelContext)
        }

        try? modelContext.save()
        dismiss()
    }
}

private struct ExerciseDraftRow: View {
    let exercise: ExerciseDraft

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(exercise.name.isEmpty ? "Без названия" : exercise.name)
                .font(.headline)
                .foregroundStyle(exercise.name.isEmpty ? .secondary : .primary)

            HStack(spacing: 12) {
                Label(exercise.muscleGroup.rawValue, systemImage: "target")
                Label("\(exercise.sets.count)", systemImage: "checklist")
                Label(exercise.defaultSetRestSeconds.restText, systemImage: "timer")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }
}

struct ExerciseDraftEditorView: View {
    @Binding var exercise: ExerciseDraft

    var body: some View {
        Form {
            Section("Упражнение") {
                Menu {
                    ForEach(MuscleGroup.allCases) { group in
                        let presets = ExerciseCatalog.presets(for: group)
                        if !presets.isEmpty {
                            Section(group.rawValue) {
                                ForEach(presets) { preset in
                                    Button(preset.name) {
                                        apply(preset)
                                    }
                                }
                            }
                        }
                    }
                } label: {
                    Label("Выбрать из библиотеки", systemImage: "list.bullet.rectangle")
                }

                TextField("Название", text: $exercise.name)

                Picker("Группа мышц", selection: $exercise.muscleGroup) {
                    ForEach(MuscleGroup.allCases) { group in
                        Text(group.rawValue).tag(group)
                    }
                }

                TextField("Комментарий", text: $exercise.notes, axis: .vertical)
                    .lineLimit(2...5)
            }

            Section("Отдых") {
                RestSecondsEditor(title: "Между подходами", seconds: $exercise.defaultSetRestSeconds)
                RestSecondsEditor(title: "После упражнения", seconds: $exercise.exerciseRestSeconds)
            }

            Section("Подходы") {
                ForEach($exercise.sets) { $set in
                    SetDraftEditorRow(set: $set, exerciseDefaultRest: exercise.defaultSetRestSeconds)
                }
                .onDelete { offsets in
                    exercise.sets.remove(atOffsets: offsets)
                    if exercise.sets.isEmpty {
                        exercise.addSet()
                    }
                    exercise.reindexSets()
                }
                .onMove { offsets, destination in
                    exercise.sets.move(fromOffsets: offsets, toOffset: destination)
                    exercise.reindexSets()
                }

                Button {
                    exercise.addSet()
                } label: {
                    Label("Добавить подход", systemImage: "plus.circle.fill")
                }
            }
        }
        .navigationTitle(exercise.name.isEmpty ? "Упражнение" : exercise.name)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func apply(_ preset: ExercisePreset) {
        exercise.name = preset.name
        exercise.muscleGroup = preset.muscleGroup
        exercise.defaultSetRestSeconds = preset.defaultSetRestSeconds
        exercise.exerciseRestSeconds = preset.exerciseRestSeconds

        if exercise.notes.isEmpty {
            exercise.notes = preset.notes
        }
    }
}

private struct SetDraftEditorRow: View {
    @Binding var set: SetDraft
    let exerciseDefaultRest: Int
    @State private var isExpanded = true

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            TextField("Вес, кг", value: $set.targetWeight, format: .number.precision(.fractionLength(0...1)))
                .keyboardType(.decimalPad)

            Stepper("Повторы: \(set.targetReps)", value: $set.targetReps, in: 0...100)

            Toggle("Разминка", isOn: $set.isWarmup)

            Toggle("Свой отдых", isOn: customRestBinding)

            if set.restSecondsOverride != nil {
                RestSecondsEditor(
                    title: "Отдых после подхода",
                    seconds: Binding(
                        get: { set.restSecondsOverride ?? exerciseDefaultRest },
                        set: { set.restSecondsOverride = $0 }
                    )
                )
            }

            TextField("Комментарий к подходу", text: $set.notes, axis: .vertical)
                .lineLimit(2...4)
        } label: {
            HStack {
                Image(systemName: set.isWarmup ? "flame.fill" : "circle")
                    .foregroundStyle(set.isWarmup ? .orange : .secondary)

                Text("Подход \(set.order + 1)")

                Spacer()

                Text("\(set.targetWeight.weightText) кг x \(set.targetReps)")
                    .font(.subheadline)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var customRestBinding: Binding<Bool> {
        Binding {
            set.restSecondsOverride != nil
        } set: { usesCustomRest in
            set.restSecondsOverride = usesCustomRest ? exerciseDefaultRest : nil
        }
    }
}

struct RestSecondsEditor: View {
    let title: String
    @Binding var seconds: Int

    private let quickValues = [0, 30, 45, 60, 90, 120, 180, 240, 300]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(title)
                Spacer()
                Text(seconds.restText)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }

            Slider(
                value: Binding(
                    get: { Double(seconds) },
                    set: { seconds = Int($0) }
                ),
                in: 0...600,
                step: 15
            )

            ScrollView(.horizontal, showsIndicators: false) {
                HStack {
                    ForEach(quickValues, id: \.self) { value in
                        Button(value.restText) {
                            seconds = value
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }
}
