import Foundation
import SwiftData
import SwiftUI

private enum TemplateSheet: Identifiable {
    case create

    var id: String { "create" }
}

struct WorkoutsView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \WorkoutTemplate.createdAt, order: .reverse) private var templates: [WorkoutTemplate]
    @Query(sort: \WorkoutSession.startedAt, order: .reverse) private var sessions: [WorkoutSession]
    @Query(sort: \ScheduledWorkout.scheduledAt, order: .forward) private var scheduledWorkouts: [ScheduledWorkout]
    @AppStorage("scheduledWorkoutRemindersEnabled") private var scheduledWorkoutRemindersEnabled = true
    @AppStorage("scheduledWorkoutReminderLeadMinutes") private var scheduledWorkoutReminderLeadMinutes = 30
    @State private var sheet: TemplateSheet?
    @State private var scheduledWorkoutEditorMode: ScheduledWorkoutEditorMode?
    @State private var activeSession: WorkoutSession?

    var body: some View {
        List {
            if let activeWorkout = latestActiveSession {
                Section("Активная тренировка") {
                    Button {
                        activeSession = activeWorkout
                    } label: {
                        ActiveWorkoutResumeRow(session: activeWorkout)
                    }
                    .buttonStyle(.plain)
                }
            }

            if !openScheduledWorkouts.isEmpty {
                Section("План") {
                    ForEach(openScheduledWorkouts) { scheduledWorkout in
                        ScheduledWorkoutRow(
                            scheduledWorkout: scheduledWorkout,
                            template: template(for: scheduledWorkout)
                        ) {
                            start(scheduledWorkout)
                        } onEdit: {
                            scheduledWorkoutEditorMode = .edit(scheduledWorkout)
                        }
                        .swipeActions(edge: .trailing) {
                            Button("Удалить", role: .destructive) {
                                delete(scheduledWorkout)
                            }

                            Button {
                                markCompleted(scheduledWorkout)
                            } label: {
                                Label("Готово", systemImage: "checkmark")
                            }
                            .tint(.green)
                        }
                    }
                }
            }

            if recentActivity.hasActivity {
                Section("За 7 дней") {
                    RecentActivitySummaryRow(summary: recentActivity)
                }
            }

            if let latestCompletedSession {
                Section("Последняя тренировка") {
                    RecentWorkoutRow(session: latestCompletedSession)
                }
            }

            if templates.isEmpty {
                ContentUnavailableView {
                    Label("Нет тренировок", systemImage: "dumbbell")
                } description: {
                    Text("Шаблоны появятся здесь.")
                } actions: {
                    VStack {
                        Button {
                            startQuickWorkout()
                        } label: {
                            Label("Быстрая тренировка", systemImage: "bolt.fill")
                        }
                        .buttonStyle(.borderedProminent)

                        Button("Добавить пример") {
                            addSampleWorkout()
                        }
                        .buttonStyle(.bordered)
                    }
                }
                .listRowSeparator(.hidden)
            } else {
                ForEach(templates) { template in
                    NavigationLink {
                        WorkoutTemplateDetailView(template: template)
                    } label: {
                        WorkoutTemplateRow(template: template)
                    }
                    .swipeActions(edge: .trailing) {
                        Button("Удалить", role: .destructive) {
                            delete(template)
                        }

                        Button {
                            duplicate(template)
                        } label: {
                            Label("Копия", systemImage: "doc.on.doc")
                        }
                        .tint(.blue)
                    }
                }
            }
        }
        .navigationTitle("Тренировки")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        sheet = .create
                    } label: {
                        Label("Создать шаблон", systemImage: "plus")
                    }

                    Button {
                        startQuickWorkout()
                    } label: {
                        Label("Быстрая тренировка", systemImage: "bolt.fill")
                    }

                    Button {
                        scheduledWorkoutEditorMode = .create
                    } label: {
                        Label("Запланировать", systemImage: "calendar.badge.plus")
                    }
                    .disabled(templates.isEmpty)
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("Добавить")
            }
        }
        .sheet(item: $sheet) { _ in
            NavigationStack {
                WorkoutTemplateEditorView(template: nil)
            }
        }
        .sheet(item: $scheduledWorkoutEditorMode) { mode in
            ScheduledWorkoutEditorView(mode: mode, templates: templates) { draft in
                save(draft, mode: mode)
            }
        }
        .fullScreenCover(item: $activeSession) { session in
            ActiveWorkoutView(session: session)
        }
        .task {
            await RestNotificationService.shared.requestAuthorizationIfNeeded()
        }
    }

    private var latestActiveSession: WorkoutSession? {
        sessions.first { $0.completedAt == nil }
    }

    private var latestCompletedSession: WorkoutSession? {
        sessions.first { $0.completedAt != nil }
    }

    private var openScheduledWorkouts: [ScheduledWorkout] {
        Array(scheduledWorkouts.filter { !$0.isCompleted }.prefix(8))
    }

    private var recentActivity: RecentActivitySummary {
        RecentActivitySummary.make(from: sessions)
    }

    private func template(for scheduledWorkout: ScheduledWorkout) -> WorkoutTemplate? {
        guard let templateID = scheduledWorkout.templateID else { return nil }
        return templates.first { $0.id == templateID }
    }

    private func addSampleWorkout() {
        WorkoutTemplateDraft.sampleStrength.insert(into: modelContext)
        try? modelContext.save()
    }

    private func startQuickWorkout() {
        let session = WorkoutSession.makeQuickStart()
        modelContext.insert(session)
        session.exercises.forEach { exercise in
            modelContext.insert(exercise)
            exercise.sets.forEach { modelContext.insert($0) }
        }
        try? modelContext.save()
        activeSession = session
    }

    private func delete(_ template: WorkoutTemplate) {
        modelContext.delete(template)
        try? modelContext.save()
    }

    private func duplicate(_ template: WorkoutTemplate) {
        var draft = WorkoutTemplateDraft(template: template)
        draft.title = "\(template.title) копия"
        draft.insert(into: modelContext)
        try? modelContext.save()
    }

    private func save(_ draft: ScheduledWorkoutDraft, mode: ScheduledWorkoutEditorMode) {
        guard let templateID = draft.templateID,
              let template = templates.first(where: { $0.id == templateID }) else {
            return
        }

        let notes = draft.notes.trimmingCharacters(in: .whitespacesAndNewlines)

        let scheduledWorkout: ScheduledWorkout

        switch mode {
        case .create:
            scheduledWorkout = ScheduledWorkout(
                templateID: template.id,
                title: template.title,
                scheduledAt: draft.scheduledAt,
                notes: notes,
                repeatRule: draft.repeatRule
            )
            modelContext.insert(scheduledWorkout)

        case let .edit(existingScheduledWorkout):
            scheduledWorkout = existingScheduledWorkout
            scheduledWorkout.templateID = template.id
            scheduledWorkout.title = template.title
            scheduledWorkout.scheduledAt = draft.scheduledAt
            scheduledWorkout.repeatRule = draft.repeatRule
            scheduledWorkout.notes = notes
        }

        try? modelContext.save()
        syncReminder(for: scheduledWorkout)
    }

    private func start(_ scheduledWorkout: ScheduledWorkout) {
        guard let template = template(for: scheduledWorkout) else { return }
        let previousSession = latestCompletedSession(for: template)
        let session = WorkoutSession.make(from: template, previousSession: previousSession)
        modelContext.insert(session)
        session.exercises.forEach { exercise in
            modelContext.insert(exercise)
            exercise.sets.forEach { modelContext.insert($0) }
        }
        scheduledWorkout.completedAt = .now
        scheduledWorkout.completedSessionID = session.id
        cancelReminder(for: scheduledWorkout)
        createNextOccurrenceIfNeeded(after: scheduledWorkout)
        try? modelContext.save()
        activeSession = session
    }

    private func markCompleted(_ scheduledWorkout: ScheduledWorkout) {
        scheduledWorkout.completedAt = .now
        cancelReminder(for: scheduledWorkout)
        createNextOccurrenceIfNeeded(after: scheduledWorkout)
        try? modelContext.save()
    }

    private func delete(_ scheduledWorkout: ScheduledWorkout) {
        cancelReminder(for: scheduledWorkout)
        modelContext.delete(scheduledWorkout)
        try? modelContext.save()
    }

    private func syncReminder(for scheduledWorkout: ScheduledWorkout) {
        Task { @MainActor in
            if scheduledWorkoutRemindersEnabled && !scheduledWorkout.isCompleted {
                await RestNotificationService.shared.requestAuthorizationIfNeeded()
                RestNotificationService.shared.scheduleScheduledWorkoutReminder(
                    for: scheduledWorkout,
                    leadMinutes: scheduledWorkoutReminderLeadMinutes
                )
            } else {
                RestNotificationService.shared.cancelScheduledWorkoutReminder(for: scheduledWorkout)
            }
        }
    }

    private func cancelReminder(for scheduledWorkout: ScheduledWorkout) {
        Task { @MainActor in
            RestNotificationService.shared.cancelScheduledWorkoutReminder(for: scheduledWorkout)
        }
    }

    private func createNextOccurrenceIfNeeded(after scheduledWorkout: ScheduledWorkout) {
        guard let nextDate = nextScheduledDate(after: scheduledWorkout) else { return }

        let nextWorkout = ScheduledWorkout(
            templateID: scheduledWorkout.templateID,
            title: scheduledWorkout.title,
            scheduledAt: nextDate,
            notes: scheduledWorkout.notes,
            repeatRule: scheduledWorkout.repeatRule
        )
        modelContext.insert(nextWorkout)
        syncReminder(for: nextWorkout)
    }

    private func nextScheduledDate(after scheduledWorkout: ScheduledWorkout) -> Date? {
        var nextDate = scheduledWorkout.repeatRule.nextDate(after: scheduledWorkout.scheduledAt)

        while let candidate = nextDate, candidate <= .now {
            nextDate = scheduledWorkout.repeatRule.nextDate(after: candidate)
        }

        return nextDate
    }

    private func latestCompletedSession(for template: WorkoutTemplate) -> WorkoutSession? {
        sessions.first {
            $0.templateID == template.id &&
            $0.completedAt != nil &&
            $0.completedSetsCount > 0
        }
    }
}

private struct RecentActivitySummary {
    let workoutsCount: Int
    let completedSetsCount: Int
    let totalVolume: Double
    let topExercise: String?

    var hasActivity: Bool {
        workoutsCount > 0 || completedSetsCount > 0 || totalVolume > 0
    }

    static func make(from sessions: [WorkoutSession]) -> RecentActivitySummary {
        let startDate = Calendar.current.date(byAdding: .day, value: -7, to: .now) ?? .distantPast
        let recentSessions = sessions.filter { $0.startedAt >= startDate }
        var exerciseVolumes: [String: Double] = [:]

        for session in recentSessions {
            for exercise in session.sortedExercises {
                let volume = exercise.sortedSets
                    .filter { $0.isCompleted && !$0.isWarmup }
                    .reduce(0) { $0 + $1.volume }

                if volume > 0 {
                    exerciseVolumes[exercise.name, default: 0] += volume
                }
            }
        }

        let topExercise = exerciseVolumes.max { lhs, rhs in
            lhs.value < rhs.value
        }
        .map { "\($0.key), \($0.value.volumeText) кг" }

        return RecentActivitySummary(
            workoutsCount: recentSessions.count,
            completedSetsCount: recentSessions.reduce(0) { $0 + $1.completedSetsCount },
            totalVolume: recentSessions.reduce(0) { $0 + $1.totalVolume },
            topExercise: topExercise
        )
    }
}

private struct RecentActivitySummaryRow: View {
    let summary: RecentActivitySummary

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                Label("\(summary.workoutsCount)", systemImage: "calendar")
                Label("\(summary.completedSetsCount)", systemImage: "checkmark.circle")
                Label("\(summary.totalVolume.volumeText) кг", systemImage: "scalemass")
            }
            .font(.subheadline)

            if let topExercise = summary.topExercise {
                Label(topExercise, systemImage: "star.fill")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}

private struct ActiveWorkoutResumeRow: View {
    let session: WorkoutSession

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(session.title, systemImage: "play.circle.fill")
                    .font(.headline)
                    .foregroundStyle(.primary)

                Spacer()

                Text(session.duration.durationText)
                    .font(.caption)
                    .foregroundStyle(.orange)
            }

            ProgressView(value: Double(session.completedSetsCount), total: Double(max(1, totalSets)))

            HStack(spacing: 12) {
                Label("\(session.completedSetsCount)/\(totalSets)", systemImage: "checkmark.circle")
                Label("\(session.totalVolume.volumeText) кг", systemImage: "scalemass")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 6)
    }

    private var totalSets: Int {
        session.exercises.flatMap(\.sets).count
    }
}

private struct RecentWorkoutRow: View {
    let session: WorkoutSession

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(session.title)
                    .font(.headline)

                Spacer()

                Text(session.startedAt.compactDateText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 12) {
                Label(session.duration.durationText, systemImage: "timer")
                Label("\(session.completedSetsCount)", systemImage: "checkmark.circle")
                Label("\(session.totalVolume.volumeText) кг", systemImage: "scalemass")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }
}

private struct WorkoutTemplateRow: View {
    let template: WorkoutTemplate

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(template.title)
                .font(.headline)

            HStack(spacing: 12) {
                Label("\(template.exercises.count)", systemImage: "figure.strengthtraining.traditional")
                Label("\(template.plannedSetsCount)", systemImage: "checklist")
                Label(template.estimatedDuration.durationText, systemImage: "timer")
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)

            if template.plannedVolume > 0 {
                Label("\(template.plannedVolume.volumeText) кг плановый объем", systemImage: "scalemass")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if !template.notes.isEmpty {
                Text(template.notes)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .padding(.vertical, 4)
    }
}

struct WorkoutTemplateDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \WorkoutSession.startedAt, order: .reverse) private var sessions: [WorkoutSession]
    let template: WorkoutTemplate
    @State private var activeSession: WorkoutSession?

    var body: some View {
        List {
            Section {
                Button {
                    startWorkout(prefillFromPrevious: false)
                } label: {
                    Label("Начать тренировку", systemImage: "play.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity, alignment: .center)
                }
                .buttonStyle(.borderedProminent)
                .disabled(template.sortedExercises.isEmpty)

                if latestCompletedSession != nil {
                    Button {
                        startWorkout(prefillFromPrevious: true)
                    } label: {
                        Label("Начать с последними результатами", systemImage: "clock.arrow.circlepath")
                            .frame(maxWidth: .infinity, alignment: .center)
                    }
                    .buttonStyle(.bordered)
                    .disabled(template.sortedExercises.isEmpty)
                }
            }
            .listRowBackground(Color.clear)

            Section("План") {
                LabeledContent("Упражнений", value: "\(template.sortedExercises.count)")
                LabeledContent("Подходов", value: "\(template.plannedSetsCount)")
                LabeledContent("Рабочих подходов", value: "\(template.plannedWorkSetsCount)")
                LabeledContent("Плановый объем", value: "\(template.plannedVolume.volumeText) кг")
                LabeledContent("Оценка времени", value: template.estimatedDuration.durationText)
            }

            if !template.notes.isEmpty {
                Section("Комментарий") {
                    Text(template.notes)
                }
            }

            ForEach(template.sortedExercises) { exercise in
                Section {
                    ExerciseTemplateSummaryView(exercise: exercise)
                } header: {
                    Text(exercise.name)
                }
            }
        }
        .navigationTitle(template.title)
        .toolbar {
            NavigationLink {
                WorkoutTemplateEditorView(template: template)
            } label: {
                Text("Править")
            }
        }
        .fullScreenCover(item: $activeSession) { session in
            ActiveWorkoutView(session: session)
        }
    }

    private var latestCompletedSession: WorkoutSession? {
        sessions.first {
            $0.templateID == template.id &&
            $0.completedAt != nil &&
            $0.completedSetsCount > 0
        }
    }

    private func startWorkout(prefillFromPrevious: Bool) {
        let session = WorkoutSession.make(
            from: template,
            previousSession: prefillFromPrevious ? latestCompletedSession : nil
        )
        modelContext.insert(session)
        session.exercises.forEach { exercise in
            modelContext.insert(exercise)
            exercise.sets.forEach { modelContext.insert($0) }
        }
        try? modelContext.save()
        activeSession = session
    }
}

private struct ExerciseTemplateSummaryView: View {
    let exercise: WorkoutExerciseTemplate

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(exercise.muscleGroup.rawValue, systemImage: "target")
                Spacer()
                Text("между подходами: \(exercise.defaultSetRestSeconds.restText)")
            }
            .font(.footnote)
            .foregroundStyle(.secondary)

            if exercise.exerciseRestSeconds > 0 {
                Label("после упражнения: \(exercise.exerciseRestSeconds.restText)", systemImage: "timer")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            if exercise.plannedVolume > 0 {
                Label("\(exercise.plannedVolume.volumeText) кг плановый объем", systemImage: "scalemass")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            ForEach(exercise.sortedSets) { set in
                HStack {
                    Image(systemName: set.isWarmup ? "flame" : "circle")
                        .foregroundStyle(set.isWarmup ? .orange : .secondary)
                    Text("Подход \(set.order + 1)")
                    Spacer()
                    Text("\(set.targetWeight.weightText) кг x \(set.targetReps)")
                        .monospacedDigit()
                    Text((set.restSeconds ?? exercise.defaultSetRestSeconds).restText)
                        .foregroundStyle(.secondary)
                }
                .font(.subheadline)
            }

            if !exercise.notes.isEmpty {
                Text(exercise.notes)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}
