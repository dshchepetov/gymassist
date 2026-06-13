import Foundation
import SwiftUI

struct ExerciseGoalStatSnapshot {
    let exerciseName: String
    let bestWeight: Double
    let bestReps: Int
    let bestEstimatedOneRepMax: Double
}

struct ExerciseGoalProgress: Identifiable {
    let goal: ExerciseGoal
    let currentBestWeight: Double
    let currentBestReps: Int
    let currentEstimatedOneRepMax: Double

    var id: UUID { goal.id }

    var targetText: String {
        "\(goal.targetWeight.weightText) кг x \(goal.targetReps)"
    }

    var currentText: String {
        guard currentBestWeight > 0 || currentBestReps > 0 else {
            return "нет данных"
        }

        return "\(currentBestWeight.weightText) кг x \(currentBestReps)"
    }

    var progressRatio: Double {
        guard goal.targetEstimatedOneRepMax > 0 else { return 0 }
        return min(1, max(0, currentEstimatedOneRepMax / goal.targetEstimatedOneRepMax))
    }

    var progressPercentText: String {
        "\(Int((progressRatio * 100).rounded()))%"
    }

    var isReached: Bool {
        progressRatio >= 1
    }

    static func make(
        goals: [ExerciseGoal],
        statSnapshots: [ExerciseGoalStatSnapshot]
    ) -> [ExerciseGoalProgress] {
        goals
            .map { goal in
                let snapshot = statSnapshots.first {
                    $0.exerciseName.localizedCaseInsensitiveCompare(goal.exerciseName) == .orderedSame
                }

                return ExerciseGoalProgress(
                    goal: goal,
                    currentBestWeight: snapshot?.bestWeight ?? 0,
                    currentBestReps: snapshot?.bestReps ?? 0,
                    currentEstimatedOneRepMax: snapshot?.bestEstimatedOneRepMax ?? 0
                )
            }
            .sorted { lhs, rhs in
                if lhs.isReached != rhs.isReached {
                    return !lhs.isReached
                }

                return lhs.goal.createdAt > rhs.goal.createdAt
            }
    }
}

enum ExerciseGoalEditorMode: Identifiable {
    case create
    case edit(ExerciseGoal)

    var id: String {
        switch self {
        case .create:
            return "create"
        case let .edit(goal):
            return goal.id.uuidString
        }
    }

    var title: String {
        switch self {
        case .create:
            return "Новая цель"
        case .edit:
            return "Изменить цель"
        }
    }
}

struct ExerciseGoalDraft {
    var exerciseName: String
    var targetWeightText: String
    var targetReps: Int
    var hasTargetDate: Bool
    var targetDate: Date
    var notes: String

    init(suggestedExerciseNames: [String]) {
        exerciseName = suggestedExerciseNames.first ?? ""
        targetWeightText = ""
        targetReps = 5
        hasTargetDate = false
        targetDate = Calendar.current.date(byAdding: .month, value: 3, to: .now) ?? .now
        notes = ""
    }

    init(mode: ExerciseGoalEditorMode, suggestedExerciseNames: [String]) {
        switch mode {
        case .create:
            self.init(suggestedExerciseNames: suggestedExerciseNames)
        case let .edit(goal):
            exerciseName = goal.exerciseName
            targetWeightText = goal.targetWeight.weightText
            targetReps = goal.targetReps
            hasTargetDate = goal.targetDate != nil
            targetDate = goal.targetDate ?? (Calendar.current.date(byAdding: .month, value: 3, to: .now) ?? .now)
            notes = goal.notes
        }
    }

    var targetWeight: Double? {
        let normalized = targetWeightText
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: ".")

        guard !normalized.isEmpty else { return nil }
        return Double(normalized)
    }

    var resolvedTargetDate: Date? {
        hasTargetDate ? targetDate : nil
    }

    var canSave: Bool {
        !exerciseName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        (targetWeight ?? 0) > 0 &&
        targetReps > 0
    }
}

struct ExerciseGoalEditorView: View {
    @Environment(\.dismiss) private var dismiss
    let mode: ExerciseGoalEditorMode
    let suggestedExerciseNames: [String]
    let onSave: (ExerciseGoalDraft) -> Void
    @State private var draft: ExerciseGoalDraft

    init(
        mode: ExerciseGoalEditorMode,
        suggestedExerciseNames: [String],
        onSave: @escaping (ExerciseGoalDraft) -> Void
    ) {
        self.mode = mode
        self.suggestedExerciseNames = suggestedExerciseNames
        self.onSave = onSave
        _draft = State(initialValue: ExerciseGoalDraft(
            mode: mode,
            suggestedExerciseNames: suggestedExerciseNames
        ))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Упражнение") {
                    TextField("Например: Жим лёжа", text: $draft.exerciseName)

                    if !suggestedExerciseNames.isEmpty {
                        Menu {
                            ForEach(suggestedExerciseNames, id: \.self) { name in
                                Button(name) {
                                    draft.exerciseName = name
                                }
                            }
                        } label: {
                            Label("Выбрать из истории", systemImage: "list.bullet")
                        }
                    }
                }

                Section("Цель") {
                    TextField("Вес, кг", text: $draft.targetWeightText)
                        .keyboardType(.decimalPad)

                    Stepper("Повторения: \(draft.targetReps)", value: $draft.targetReps, in: 1...50)
                }

                Section("Срок") {
                    Toggle("Задать дату", isOn: $draft.hasTargetDate)

                    if draft.hasTargetDate {
                        DatePicker("Дата", selection: $draft.targetDate, displayedComponents: .date)
                    }
                }

                Section("Комментарий") {
                    TextField("Например: без паузы, чистая техника", text: $draft.notes, axis: .vertical)
                        .lineLimit(2...5)
                }
            }
            .navigationTitle(mode.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") {
                        dismiss()
                    }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button("Готово") {
                        onSave(draft)
                        dismiss()
                    }
                    .disabled(!draft.canSave)
                }
            }
        }
    }
}

struct ExerciseGoalProgressRow: View {
    let progress: ExerciseGoalProgress

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Label(progress.goal.exerciseName, systemImage: progress.isReached ? "target" : "scope")
                    .font(.headline)
                    .foregroundStyle(progress.isReached ? .green : .primary)

                Spacer()

                Text(progress.progressPercentText)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(progress.isReached ? .green : .secondary)
            }

            ProgressView(value: progress.progressRatio)

            HStack {
                Label(progress.currentText, systemImage: "chart.line.uptrend.xyaxis")
                Spacer()
                Label(progress.targetText, systemImage: "flag.checkered")
            }
            .font(.caption)
            .foregroundStyle(.secondary)

            if let targetDate = progress.goal.targetDate {
                Label(targetDate.compactDateText, systemImage: "calendar")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if !progress.goal.notes.isEmpty {
                Text(progress.goal.notes)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}
