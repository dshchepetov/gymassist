import Foundation
import SwiftUI

enum ScheduledWorkoutEditorMode: Identifiable {
    case create
    case edit(ScheduledWorkout)

    var id: String {
        switch self {
        case .create:
            return "create"
        case let .edit(scheduledWorkout):
            return scheduledWorkout.id.uuidString
        }
    }

    var title: String {
        switch self {
        case .create:
            return "Запланировать"
        case .edit:
            return "Изменить план"
        }
    }
}

struct ScheduledWorkoutDraft {
    var templateID: UUID?
    var scheduledAt: Date
    var repeatRule: ScheduledWorkoutRepeatRule
    var notes: String

    init(templates: [WorkoutTemplate]) {
        templateID = templates.first?.id
        scheduledAt = .now
        repeatRule = .none
        notes = ""
    }

    init(mode: ScheduledWorkoutEditorMode, templates: [WorkoutTemplate]) {
        switch mode {
        case .create:
            self.init(templates: templates)
        case let .edit(scheduledWorkout):
            templateID = scheduledWorkout.templateID ?? templates.first?.id
            scheduledAt = scheduledWorkout.scheduledAt
            repeatRule = scheduledWorkout.repeatRule
            notes = scheduledWorkout.notes
        }
    }

    var canSave: Bool {
        templateID != nil
    }
}

struct ScheduledWorkoutEditorView: View {
    @Environment(\.dismiss) private var dismiss
    let mode: ScheduledWorkoutEditorMode
    let templates: [WorkoutTemplate]
    let onSave: (ScheduledWorkoutDraft) -> Void
    @State private var draft: ScheduledWorkoutDraft

    init(
        mode: ScheduledWorkoutEditorMode,
        templates: [WorkoutTemplate],
        onSave: @escaping (ScheduledWorkoutDraft) -> Void
    ) {
        self.mode = mode
        self.templates = templates
        self.onSave = onSave
        _draft = State(initialValue: ScheduledWorkoutDraft(mode: mode, templates: templates))
    }

    var body: some View {
        NavigationStack {
            Form {
                if templates.isEmpty {
                    ContentUnavailableView("Нет шаблонов", systemImage: "dumbbell")
                } else {
                    Section("Тренировка") {
                        Picker("Шаблон", selection: $draft.templateID) {
                            ForEach(templates) { template in
                                Text(template.title).tag(Optional(template.id))
                            }
                        }
                    }

                    Section("Время") {
                        DatePicker(
                            "Когда",
                            selection: $draft.scheduledAt,
                            displayedComponents: [.date, .hourAndMinute]
                        )
                    }

                    Section("Повтор") {
                        Picker("Повтор", selection: $draft.repeatRule) {
                            ForEach(ScheduledWorkoutRepeatRule.allCases) { repeatRule in
                                Text(repeatRule.title).tag(repeatRule)
                            }
                        }
                    }

                    Section("Комментарий") {
                        TextField("Например: лёгкая техника или тяжёлый день", text: $draft.notes, axis: .vertical)
                            .lineLimit(2...5)
                    }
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

struct ScheduledWorkoutRow: View {
    let scheduledWorkout: ScheduledWorkout
    let template: WorkoutTemplate?
    let onStart: () -> Void
    let onEdit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Label(scheduledWorkout.title, systemImage: statusIcon)
                        .font(.headline)
                        .foregroundStyle(statusColor)

                    Text(scheduledWorkout.scheduledAt.workoutDateText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button {
                    onEdit()
                } label: {
                    Image(systemName: "pencil")
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Изменить план")
            }

            if !scheduledWorkout.notes.isEmpty {
                Text(scheduledWorkout.notes)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            if scheduledWorkout.repeatRule != .none {
                Label(scheduledWorkout.repeatRule.shortTitle, systemImage: "repeat")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if let template {
                HStack(spacing: 12) {
                    Label(template.estimatedDuration.durationText, systemImage: "timer")
                    Label("\(template.plannedSetsCount)", systemImage: "checklist")

                    if template.plannedVolume > 0 {
                        Label("\(template.plannedVolume.volumeText) кг", systemImage: "scalemass")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            HStack {
                Button {
                    onStart()
                } label: {
                    Label("Начать", systemImage: "play.fill")
                }
                .buttonStyle(.borderedProminent)
                .disabled(template == nil)

                if template == nil {
                    Label("Шаблон удалён", systemImage: "exclamationmark.triangle")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
        }
        .padding(.vertical, 6)
    }

    private var statusIcon: String {
        if scheduledWorkout.isCompleted {
            return "checkmark.circle.fill"
        }

        if scheduledWorkout.scheduledAt < .now {
            return "exclamationmark.circle.fill"
        }

        if Calendar.current.isDateInToday(scheduledWorkout.scheduledAt) {
            return "calendar.badge.clock"
        }

        return "calendar"
    }

    private var statusColor: Color {
        if scheduledWorkout.isCompleted {
            return .secondary
        }

        if scheduledWorkout.scheduledAt < .now {
            return .orange
        }

        if Calendar.current.isDateInToday(scheduledWorkout.scheduledAt) {
            return .blue
        }

        return .primary
    }
}
