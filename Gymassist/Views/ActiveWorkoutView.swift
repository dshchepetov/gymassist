import Foundation
import SwiftData
import SwiftUI

private struct RestTimerState: Identifiable {
    let id = UUID()
    var duration: Int
    var endDate: Date
    var exerciseName: String
    var pausedRemainingSeconds: Int? = nil
    var didAlert = false

    var isPaused: Bool {
        pausedRemainingSeconds != nil
    }

    func remaining(at date: Date) -> Int {
        if let pausedRemainingSeconds {
            return max(0, pausedRemainingSeconds)
        }

        max(0, Int(ceil(endDate.timeIntervalSince(date))))
    }

    func progress(at date: Date) -> Double {
        guard duration > 0 else { return 1 }
        let elapsed = Double(duration - remaining(at: date))
        return min(1, max(0, elapsed / Double(duration)))
    }
}

private enum ActiveExerciseEditorMode: Identifiable {
    case create(order: Int)
    case edit(WorkoutExerciseSession)

    var id: String {
        switch self {
        case let .create(order):
            return "create-\(order)"
        case let .edit(exercise):
            return exercise.id.uuidString
        }
    }

    var title: String {
        switch self {
        case .create:
            return "Новое упражнение"
        case .edit:
            return "Изменить упражнение"
        }
    }

    var draft: ExerciseDraft {
        switch self {
        case let .create(order):
            return .blank(order: order)
        case let .edit(exercise):
            return ExerciseDraft(sessionExercise: exercise)
        }
    }
}

struct ActiveWorkoutView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @AppStorage("timerSoundEnabled") private var soundEnabled = true
    @AppStorage("timerHapticsEnabled") private var hapticsEnabled = true
    @Query(sort: \WorkoutSession.startedAt, order: .reverse) private var allSessions: [WorkoutSession]
    @Query(sort: \WorkoutTemplate.updatedAt, order: .reverse) private var templates: [WorkoutTemplate]

    @Bindable var session: WorkoutSession
    @State private var currentExerciseIndex = 0
    @State private var currentSetIndex = 0
    @State private var restTimer: RestTimerState?
    @State private var now = Date()
    @State private var didApplyActualsToTemplate = false
    @State private var didCreateTemplateFromSession = false
    @State private var exerciseEditorMode: ActiveExerciseEditorMode?

    private let ticker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        NavigationStack {
            Group {
                if session.completedAt != nil {
                    FinishedWorkoutView(
                        session: session,
                        canUpdateTemplate: matchingTemplate != nil && session.completedSetsCount > 0 && !didCreateTemplateFromSession,
                        canCreateTemplate: (matchingTemplate == nil || didCreateTemplateFromSession) && session.completedSetsCount > 0,
                        didUpdateTemplate: didApplyActualsToTemplate,
                        didCreateTemplate: didCreateTemplateFromSession,
                        onApplyActualsToTemplate: applyActualsToTemplate,
                        onCreateTemplate: createTemplateFromSession,
                        onResumeLastSet: undoLastCompletedSet
                    ) {
                        try? modelContext.save()
                        dismiss()
                    }
                } else if let exercise = currentExercise, let set = currentSet {
                    activeWorkoutContent(exercise: exercise, set: set)
                } else {
                    ContentUnavailableView {
                        Label("Нет подходов", systemImage: "checklist")
                    } description: {
                        Text("Добавьте упражнение, чтобы продолжить тренировку.")
                    } actions: {
                        Button {
                            exerciseEditorMode = .create(order: nextExerciseOrder)
                        } label: {
                            Label("Добавить упражнение", systemImage: "plus.circle.fill")
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
            }
            .navigationTitle(session.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Закрыть") {
                        try? modelContext.save()
                        dismiss()
                    }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button("Завершить") {
                        finishWorkout()
                    }
                    .disabled(session.completedAt != nil)
                }
            }
            .onAppear {
                configureCursor()
                restorePersistentRestTimer()
            }
            .onReceive(ticker) { date in
                now = date
                handleTimerTick(date)
            }
            .sheet(item: $exerciseEditorMode) { mode in
                ActiveExerciseDraftEditorView(mode: mode) { draft in
                    saveExercise(draft, mode: mode)
                }
            }
        }
    }

    private func activeWorkoutContent(exercise: WorkoutExerciseSession, set: WorkoutSetSession) -> some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Название тренировки")
                            .font(.headline)
                        TextField("Например: Спина тяжелая", text: $session.title)
                            .textFieldStyle(.roundedBorder)
                    }

                    WorkoutProgressHeader(
                        completedSets: session.completedSetsCount,
                        totalSets: session.exercises.flatMap(\.sets).count,
                        volume: session.totalVolume
                    )

                    if let restTimer {
                        RestTimerPanel(
                            timer: restTimer,
                            now: now,
                            onExtend: extendRestTimer,
                            onPause: pauseRestTimer,
                            onResume: resumeRestTimer,
                            onStop: stopRestTimer
                        )
                    }

                    ActiveSetInputCard(
                        exercise: exercise,
                        set: set,
                        previousResult: previousSetResult,
                        isLastSetInExercise: isCurrentSetLastInExercise
                    )

                    CurrentExerciseSetsView(
                        exercise: exercise,
                        currentSetID: set.id,
                        onAddSet: addSetToCurrentExercise,
                        onUndoLastCompletedSet: session.completedSetsCount > 0 ? undoLastCompletedSet : nil
                    )

                    ActiveExerciseActionsView {
                        exerciseEditorMode = .edit(exercise)
                    } onAddExercise: {
                        exerciseEditorMode = .create(order: nextExerciseOrder)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Комментарий к тренировке")
                            .font(.headline)
                        TextField("Самочувствие, техника, заметки", text: $session.notes, axis: .vertical)
                            .textFieldStyle(.roundedBorder)
                            .lineLimit(3...6)
                    }
                }
                .padding()
            }

            Button {
                completeCurrentSet()
            } label: {
                Label("Подход выполнен", systemImage: "checkmark.circle.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(restTimer != nil)
            .padding()
            .background(.bar)
        }
    }

    private var exercises: [WorkoutExerciseSession] {
        session.sortedExercises
    }

    private var currentExercise: WorkoutExerciseSession? {
        exercises[safe: currentExerciseIndex]
    }

    private var currentSet: WorkoutSetSession? {
        currentExercise?.sortedSets[safe: currentSetIndex]
    }

    private var isCurrentSetLastInExercise: Bool {
        guard let currentExercise, let currentSet else { return false }
        return currentExercise.sortedSets.last?.id == currentSet.id
    }

    private var previousSetResult: PreviousSetResult? {
        guard let currentExercise, let currentSet else { return nil }

        return allSessions
            .filter { $0.id != session.id && $0.startedAt < session.startedAt && $0.completedAt != nil }
            .compactMap { previousSession in
                guard let exercise = previousSession.sortedExercises.first(where: {
                    $0.name.localizedCaseInsensitiveCompare(currentExercise.name) == .orderedSame
                }) else {
                    return nil
                }

                let matchingSet = exercise.sortedSets.first {
                    $0.order == currentSet.order && $0.isCompleted
                } ?? exercise.sortedSets.last(where: \.isCompleted)

                guard let matchingSet else { return nil }

                return PreviousSetResult(
                    date: previousSession.startedAt,
                    weight: matchingSet.actualWeight,
                    reps: matchingSet.actualReps
                )
            }
            .first
    }

    private var matchingTemplate: WorkoutTemplate? {
        guard let templateID = session.templateID else { return nil }
        return templates.first { $0.id == templateID }
    }

    private var nextExerciseOrder: Int {
        (session.exercises.map(\.order).max() ?? -1) + 1
    }

    private func configureCursor() {
        guard session.completedAt == nil else { return }

        for (exerciseIndex, exercise) in exercises.enumerated() {
            if let setIndex = exercise.sortedSets.firstIndex(where: { !$0.isCompleted }) {
                currentExerciseIndex = exerciseIndex
                currentSetIndex = setIndex
                return
            }
        }

        finishWorkout()
    }

    private func completeCurrentSet() {
        guard restTimer == nil, let exercise = currentExercise, let set = currentSet else { return }

        let sets = exercise.sortedSets
        let isLastSetInExercise = currentSetIndex == sets.count - 1
        let isLastExercise = currentExerciseIndex == exercises.count - 1
        let restSeconds = isLastSetInExercise && !isLastExercise ? exercise.exerciseRestSeconds : set.restSeconds
        let nextExerciseName = isLastSetInExercise
            ? exercises[safe: currentExerciseIndex + 1]?.name ?? exercise.name
            : exercise.name

        set.completedAt = .now
        advanceCursor()
        try? modelContext.save()

        guard session.completedAt == nil, restSeconds > 0 else { return }
        startRestTimer(seconds: restSeconds, exerciseName: nextExerciseName)
    }

    private func addSetToCurrentExercise() {
        guard let exercise = currentExercise else { return }

        let sortedSets = exercise.sortedSets
        let sourceSet = sortedSets.last ?? currentSet
        let newSet = WorkoutSetSession(
            order: (sortedSets.last?.order ?? -1) + 1,
            plannedWeight: sourceSet?.plannedWeight ?? 0,
            plannedReps: sourceSet?.plannedReps ?? 10,
            actualWeight: sourceSet?.actualWeight ?? sourceSet?.plannedWeight ?? 0,
            actualReps: sourceSet?.actualReps ?? sourceSet?.plannedReps ?? 10,
            restSeconds: sourceSet?.restSeconds ?? exercise.defaultSetRestSeconds,
            isWarmup: false
        )

        modelContext.insert(newSet)
        exercise.sets.append(newSet)
        try? modelContext.save()
        configureCursor()
    }

    private func saveExercise(_ draft: ExerciseDraft, mode: ActiveExerciseEditorMode) {
        var finalDraft = draft
        finalDraft.reindexSets()

        let name = finalDraft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }

        switch mode {
        case let .create(order):
            let exercise = makeSessionExercise(from: finalDraft, order: order)
            modelContext.insert(exercise)
            exercise.sets.forEach { modelContext.insert($0) }
            session.exercises.append(exercise)

        case let .edit(exercise):
            apply(finalDraft, to: exercise)
        }

        try? modelContext.save()
        configureCursor()
    }

    private func makeSessionExercise(from draft: ExerciseDraft, order: Int) -> WorkoutExerciseSession {
        let exercise = WorkoutExerciseSession(
            name: draft.name.trimmingCharacters(in: .whitespacesAndNewlines),
            order: order,
            muscleGroup: draft.muscleGroup,
            defaultSetRestSeconds: draft.defaultSetRestSeconds,
            exerciseRestSeconds: draft.exerciseRestSeconds,
            notes: draft.notes.trimmingCharacters(in: .whitespacesAndNewlines)
        )

        let setDrafts = draft.sets.isEmpty ? [.blank(order: 0)] : draft.sets
        for (index, setDraft) in setDrafts.enumerated() {
            exercise.sets.append(makeSessionSet(from: setDraft, order: index, defaultRest: exercise.defaultSetRestSeconds))
        }

        return exercise
    }

    private func makeSessionSet(
        from draft: SetDraft,
        order: Int,
        defaultRest: Int
    ) -> WorkoutSetSession {
        let plannedWeight = max(0, draft.targetWeight)
        let plannedReps = max(0, draft.targetReps)

        return WorkoutSetSession(
            id: draft.id,
            order: order,
            plannedWeight: plannedWeight,
            plannedReps: plannedReps,
            actualWeight: plannedWeight,
            actualReps: plannedReps,
            restSeconds: draft.restSecondsOverride ?? defaultRest,
            isWarmup: draft.isWarmup,
            notes: draft.notes.trimmingCharacters(in: .whitespacesAndNewlines)
        )
    }

    private func apply(_ draft: ExerciseDraft, to exercise: WorkoutExerciseSession) {
        exercise.name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        exercise.muscleGroup = draft.muscleGroup
        exercise.defaultSetRestSeconds = draft.defaultSetRestSeconds
        exercise.exerciseRestSeconds = draft.exerciseRestSeconds
        exercise.notes = draft.notes.trimmingCharacters(in: .whitespacesAndNewlines)

        let originalSets = exercise.sets
        var retainedSetIDs = Set<UUID>()

        for (index, setDraft) in draft.sets.enumerated() {
            let existingSet = exercise.sets.first { $0.id == setDraft.id } ?? exercise.sets.first {
                $0.order == setDraft.order && !retainedSetIDs.contains($0.id)
            }

            if let existingSet {
                update(existingSet, from: setDraft, order: index, defaultRest: exercise.defaultSetRestSeconds)
                retainedSetIDs.insert(existingSet.id)
            } else {
                let set = makeSessionSet(from: setDraft, order: index, defaultRest: exercise.defaultSetRestSeconds)
                modelContext.insert(set)
                exercise.sets.append(set)
                retainedSetIDs.insert(set.id)
            }
        }

        for set in originalSets where !retainedSetIDs.contains(set.id) && !set.isCompleted {
            exercise.sets.removeAll { $0.id == set.id }
            modelContext.delete(set)
        }
    }

    private func update(
        _ set: WorkoutSetSession,
        from draft: SetDraft,
        order: Int,
        defaultRest: Int
    ) {
        let plannedWeight = max(0, draft.targetWeight)
        let plannedReps = max(0, draft.targetReps)

        set.order = order
        set.plannedWeight = plannedWeight
        set.plannedReps = plannedReps
        set.restSeconds = draft.restSecondsOverride ?? defaultRest
        set.isWarmup = draft.isWarmup
        set.notes = draft.notes.trimmingCharacters(in: .whitespacesAndNewlines)

        if !set.isCompleted {
            set.actualWeight = plannedWeight
            set.actualReps = plannedReps
        }
    }

    private func undoLastCompletedSet() {
        stopRestTimer()

        for (exerciseIndex, exercise) in Array(exercises.enumerated()).reversed() {
            let sortedSets = exercise.sortedSets
            if let setIndex = sortedSets.lastIndex(where: \.isCompleted) {
                sortedSets[setIndex].completedAt = nil
                session.completedAt = nil
                didApplyActualsToTemplate = false
                currentExerciseIndex = exerciseIndex
                currentSetIndex = setIndex
                try? modelContext.save()
                return
            }
        }
    }

    private func advanceCursor() {
        guard let exercise = currentExercise else { return }
        let setCount = exercise.sortedSets.count

        if currentSetIndex + 1 < setCount {
            currentSetIndex += 1
        } else if currentExerciseIndex + 1 < exercises.count {
            currentExerciseIndex += 1
            currentSetIndex = 0
        } else {
            finishWorkout()
        }
    }

    private func finishWorkout() {
        session.completedAt = session.completedAt ?? .now
        stopRestTimer()
        try? modelContext.save()
    }

    private func applyActualsToTemplate() {
        guard let template = matchingTemplate else { return }

        for sessionExercise in session.sortedExercises {
            let templateExercise = existingTemplateExercise(for: sessionExercise, in: template)
                ?? createTemplateExercise(from: sessionExercise, in: template)

            templateExercise.name = sessionExercise.name
            templateExercise.muscleGroup = sessionExercise.muscleGroup
            templateExercise.defaultSetRestSeconds = sessionExercise.defaultSetRestSeconds
            templateExercise.exerciseRestSeconds = sessionExercise.exerciseRestSeconds
            templateExercise.notes = sessionExercise.notes

            for sessionSet in sessionExercise.sortedSets where sessionSet.isCompleted {
                let templateSet = existingTemplateSet(for: sessionSet, in: templateExercise)
                    ?? createTemplateSet(from: sessionSet, in: templateExercise)

                templateSet.targetWeight = sessionSet.actualWeight
                templateSet.targetReps = sessionSet.actualReps
                templateSet.restSeconds = sessionSet.restSeconds
                templateSet.isWarmup = sessionSet.isWarmup
                templateSet.notes = sessionSet.notes
            }
        }

        template.updatedAt = .now
        didApplyActualsToTemplate = true
        try? modelContext.save()
    }

    private func createTemplateFromSession() {
        let template = WorkoutTemplate(
            title: session.title,
            notes: session.notes,
            createdAt: .now,
            updatedAt: .now
        )
        modelContext.insert(template)

        for sessionExercise in session.sortedExercises {
            let exercise = WorkoutExerciseTemplate(
                id: sessionExercise.templateExerciseID ?? UUID(),
                name: sessionExercise.name,
                order: sessionExercise.order,
                muscleGroup: sessionExercise.muscleGroup,
                defaultSetRestSeconds: sessionExercise.defaultSetRestSeconds,
                exerciseRestSeconds: sessionExercise.exerciseRestSeconds,
                notes: sessionExercise.notes
            )
            modelContext.insert(exercise)
            template.exercises.append(exercise)

            for sessionSet in sessionExercise.sortedSets {
                let set = WorkoutSetTemplate(
                    id: sessionSet.templateSetID ?? UUID(),
                    order: sessionSet.order,
                    targetWeight: sessionSet.isCompleted ? sessionSet.actualWeight : sessionSet.plannedWeight,
                    targetReps: sessionSet.isCompleted ? sessionSet.actualReps : sessionSet.plannedReps,
                    restSeconds: sessionSet.restSeconds,
                    isWarmup: sessionSet.isWarmup,
                    notes: sessionSet.notes
                )
                modelContext.insert(set)
                exercise.sets.append(set)

                sessionSet.templateSetID = set.id
            }

            sessionExercise.templateExerciseID = exercise.id
        }

        session.templateID = template.id
        didCreateTemplateFromSession = true
        try? modelContext.save()
    }

    private func existingTemplateExercise(
        for sessionExercise: WorkoutExerciseSession,
        in template: WorkoutTemplate
    ) -> WorkoutExerciseTemplate? {
        template.sortedExercises.first { templateExercise in
            let matchesID = sessionExercise.templateExerciseID.map { templateExerciseID in
                templateExercise.id == templateExerciseID
            } ?? false
            return matchesID || templateExercise.name.localizedCaseInsensitiveCompare(sessionExercise.name) == .orderedSame
        }
    }

    private func createTemplateExercise(
        from sessionExercise: WorkoutExerciseSession,
        in template: WorkoutTemplate
    ) -> WorkoutExerciseTemplate {
        let exercise = WorkoutExerciseTemplate(
            name: sessionExercise.name,
            order: template.sortedExercises.count,
            muscleGroup: sessionExercise.muscleGroup,
            defaultSetRestSeconds: sessionExercise.defaultSetRestSeconds,
            exerciseRestSeconds: sessionExercise.exerciseRestSeconds,
            notes: sessionExercise.notes
        )
        modelContext.insert(exercise)
        template.exercises.append(exercise)
        return exercise
    }

    private func existingTemplateSet(
        for sessionSet: WorkoutSetSession,
        in exercise: WorkoutExerciseTemplate
    ) -> WorkoutSetTemplate? {
        exercise.sortedSets.first { templateSet in
            let matchesID = sessionSet.templateSetID.map { templateSetID in
                templateSet.id == templateSetID
            } ?? false
            return matchesID || templateSet.order == sessionSet.order
        }
    }

    private func createTemplateSet(
        from sessionSet: WorkoutSetSession,
        in exercise: WorkoutExerciseTemplate
    ) -> WorkoutSetTemplate {
        let set = WorkoutSetTemplate(
            order: sessionSet.order,
            targetWeight: sessionSet.actualWeight,
            targetReps: sessionSet.actualReps,
            restSeconds: sessionSet.restSeconds,
            isWarmup: sessionSet.isWarmup,
            notes: sessionSet.notes
        )
        modelContext.insert(set)
        exercise.sets.append(set)
        return set
    }

    private func startRestTimer(seconds: Int, exerciseName: String) {
        let endDate = now.addingTimeInterval(TimeInterval(seconds))

        session.activeRestEndDate = endDate
        session.activeRestDurationSeconds = seconds
        session.activeRestExerciseName = exerciseName
        session.activeRestPausedRemainingSeconds = nil

        restTimer = RestTimerState(
            duration: seconds,
            endDate: endDate,
            exerciseName: exerciseName
        )
        RestNotificationService.shared.scheduleRestFinished(after: seconds, exerciseName: exerciseName)
        try? modelContext.save()
    }

    private func extendRestTimer(by seconds: Int) {
        guard var timer = restTimer else { return }
        let newRemaining = timer.remaining(at: now) + seconds
        timer.duration = max(timer.duration + seconds, newRemaining)
        timer.endDate = now.addingTimeInterval(TimeInterval(newRemaining))
        timer.didAlert = false

        if timer.isPaused {
            timer.pausedRemainingSeconds = newRemaining
            session.activeRestEndDate = nil
            session.activeRestPausedRemainingSeconds = newRemaining
            RestNotificationService.shared.cancelRestNotification()
        } else {
            session.activeRestEndDate = timer.endDate
            session.activeRestPausedRemainingSeconds = nil
            RestNotificationService.shared.scheduleRestFinished(after: newRemaining, exerciseName: timer.exerciseName)
        }

        restTimer = timer
        session.activeRestDurationSeconds = timer.duration
        session.activeRestExerciseName = timer.exerciseName
        try? modelContext.save()
    }

    private func pauseRestTimer() {
        guard var timer = restTimer, !timer.isPaused else { return }

        let remaining = timer.remaining(at: now)
        guard remaining > 0 else { return }

        timer.pausedRemainingSeconds = remaining
        timer.endDate = now.addingTimeInterval(TimeInterval(remaining))
        restTimer = timer

        session.activeRestEndDate = nil
        session.activeRestDurationSeconds = timer.duration
        session.activeRestExerciseName = timer.exerciseName
        session.activeRestPausedRemainingSeconds = remaining

        RestNotificationService.shared.cancelRestNotification()
        try? modelContext.save()
    }

    private func resumeRestTimer() {
        guard var timer = restTimer,
              let pausedRemainingSeconds = timer.pausedRemainingSeconds,
              pausedRemainingSeconds > 0
        else {
            return
        }

        timer.pausedRemainingSeconds = nil
        timer.endDate = now.addingTimeInterval(TimeInterval(pausedRemainingSeconds))
        timer.didAlert = false
        restTimer = timer

        session.activeRestEndDate = timer.endDate
        session.activeRestDurationSeconds = timer.duration
        session.activeRestExerciseName = timer.exerciseName
        session.activeRestPausedRemainingSeconds = nil

        RestNotificationService.shared.scheduleRestFinished(
            after: pausedRemainingSeconds,
            exerciseName: timer.exerciseName
        )
        try? modelContext.save()
    }

    private func stopRestTimer() {
        restTimer = nil
        clearPersistentRestTimer()
        RestNotificationService.shared.cancelRestNotification()
    }

    private func restorePersistentRestTimer() {
        guard restTimer == nil,
              session.completedAt == nil,
              let duration = session.activeRestDurationSeconds,
              let exerciseName = session.activeRestExerciseName
        else {
            return
        }

        if let pausedRemainingSeconds = session.activeRestPausedRemainingSeconds, pausedRemainingSeconds > 0 {
            restTimer = RestTimerState(
                duration: duration,
                endDate: now.addingTimeInterval(TimeInterval(pausedRemainingSeconds)),
                exerciseName: exerciseName,
                pausedRemainingSeconds: pausedRemainingSeconds
            )
            RestNotificationService.shared.cancelRestNotification()
            return
        }

        guard let endDate = session.activeRestEndDate else { return }

        restTimer = RestTimerState(
            duration: duration,
            endDate: endDate,
            exerciseName: exerciseName,
            didAlert: endDate <= now
        )

        let remaining = max(0, Int(ceil(endDate.timeIntervalSince(now))))
        if remaining > 0 {
            RestNotificationService.shared.scheduleRestFinished(after: remaining, exerciseName: exerciseName)
        }
    }

    private func clearPersistentRestTimer() {
        session.activeRestEndDate = nil
        session.activeRestDurationSeconds = nil
        session.activeRestExerciseName = nil
        session.activeRestPausedRemainingSeconds = nil
        try? modelContext.save()
    }

    private func handleTimerTick(_ date: Date) {
        guard var timer = restTimer, !timer.isPaused, !timer.didAlert, timer.remaining(at: date) <= 0 else { return }
        timer.didAlert = true
        restTimer = timer
        RestNotificationService.shared.cancelRestNotification()
        RestNotificationService.shared.playCompletionFeedback(
            soundEnabled: soundEnabled,
            hapticsEnabled: hapticsEnabled
        )
    }
}

private struct PreviousSetResult {
    let date: Date
    let weight: Double
    let reps: Int

    var summary: String {
        "\(weight.weightText) кг x \(reps)"
    }
}

private struct WorkoutProgressHeader: View {
    let completedSets: Int
    let totalSets: Int
    let volume: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading) {
                    Text("Прогресс")
                        .font(.headline)
                    Text("\(completedSets) из \(totalSets) подходов")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                VStack(alignment: .trailing) {
                    Text("\(volume.volumeText) кг")
                        .font(.headline)
                        .monospacedDigit()
                    Text("объем")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            ProgressView(value: Double(completedSets), total: Double(max(1, totalSets)))
        }
        .padding()
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8))
    }
}

private struct RestTimerPanel: View {
    let timer: RestTimerState
    let now: Date
    let onExtend: (Int) -> Void
    let onPause: () -> Void
    let onResume: () -> Void
    let onStop: () -> Void

    private var remaining: Int {
        timer.remaining(at: now)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("Отдых", systemImage: "timer")
                    .font(.headline)

                Spacer()

                Text(remaining > 0 ? remaining.timerText : "Готово")
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(remaining > 0 ? .primary : .green)
            }

            Text("Следующее: \(timer.exerciseName)")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            if timer.isPaused {
                Label("Таймер на паузе", systemImage: "pause.circle.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }

            ProgressView(value: timer.progress(at: now))

            HStack {
                Button("+15") { onExtend(15) }
                Button("+30") { onExtend(30) }
                Button("+60") { onExtend(60) }

                Spacer()

                if remaining > 0 {
                    Button {
                        timer.isPaused ? onResume() : onPause()
                    } label: {
                        Label(timer.isPaused ? "Продолжить" : "Пауза", systemImage: timer.isPaused ? "play.fill" : "pause.fill")
                    }
                }

                Button(remaining > 0 ? "Пропустить" : "Завершить") {
                    onStop()
                }
                .buttonStyle(.borderedProminent)
            }
            .buttonStyle(.bordered)
        }
        .padding()
        .background(.indigo.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
    }
}

private struct ActiveSetInputCard: View {
    @Bindable var exercise: WorkoutExerciseSession
    @Bindable var set: WorkoutSetSession
    let previousResult: PreviousSetResult?
    let isLastSetInExercise: Bool
    @State private var isAdjustmentExpanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(exercise.name)
                    .font(.title2.bold())
                Text("Подход \(set.order + 1)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            HStack {
                LabeledContent("План") {
                    Text("\(set.plannedWeight.weightText) кг x \(set.plannedReps)")
                        .monospacedDigit()
                }
            }

            if let previousResult {
                HStack {
                    Label("Прошлый раз", systemImage: "clock.arrow.circlepath")
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(previousResult.summary)
                            .monospacedDigit()
                        Text(previousResult.date.compactDateText)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .font(.subheadline)
                .padding(.vertical, 4)

                PreviousResultDeltaView(set: set, previousResult: previousResult)
            }

            TextField("Фактический вес, кг", value: $set.actualWeight, format: .number.precision(.fractionLength(0...1)))
                .keyboardType(.decimalPad)
                .textFieldStyle(.roundedBorder)

            Stepper("Фактические повторы: \(set.actualReps)", value: $set.actualReps, in: 0...100)

            EffortEditor(set: set)

            TextField("Комментарий к подходу", text: $set.notes, axis: .vertical)
                .textFieldStyle(.roundedBorder)
                .lineLimit(2...4)

            Label("После подхода: \(set.restSeconds.restText)", systemImage: "timer")
                .font(.footnote)
                .foregroundStyle(.secondary)

            DisclosureGroup("Коррекция плана на сегодня", isExpanded: $isAdjustmentExpanded) {
                VStack(alignment: .leading, spacing: 12) {
                    TextField("Упражнение", text: $exercise.name)
                        .textFieldStyle(.roundedBorder)

                    RestSecondsEditor(title: "Отдых после подхода", seconds: $set.restSeconds)

                    if isLastSetInExercise {
                        RestSecondsEditor(title: "Отдых перед следующим упражнением", seconds: $exercise.exerciseRestSeconds)
                    }

                    Toggle("Разминка", isOn: $set.isWarmup)
                }
                .padding(.top, 8)
            }
        }
        .padding()
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 8))
    }
}

private struct PreviousResultDeltaView: View {
    let set: WorkoutSetSession
    let previousResult: PreviousSetResult

    var body: some View {
        HStack(spacing: 12) {
            Label(weightDeltaText, systemImage: weightDeltaSymbol)
                .foregroundStyle(weightDeltaColor)

            Label(repsDeltaText, systemImage: repsDeltaSymbol)
                .foregroundStyle(repsDeltaColor)
        }
        .font(.caption)
    }

    private var weightDelta: Double {
        set.actualWeight - previousResult.weight
    }

    private var repsDelta: Int {
        set.actualReps - previousResult.reps
    }

    private var weightDeltaText: String {
        if weightDelta == 0 { return "вес без изменений" }
        let sign = weightDelta > 0 ? "+" : ""
        return "\(sign)\(weightDelta.volumeText) кг"
    }

    private var repsDeltaText: String {
        if repsDelta == 0 { return "повторы без изменений" }
        let sign = repsDelta > 0 ? "+" : ""
        return "\(sign)\(repsDelta) повт."
    }

    private var weightDeltaSymbol: String {
        if weightDelta > 0 { return "arrow.up.right" }
        if weightDelta < 0 { return "arrow.down.right" }
        return "minus"
    }

    private var repsDeltaSymbol: String {
        if repsDelta > 0 { return "arrow.up.right" }
        if repsDelta < 0 { return "arrow.down.right" }
        return "minus"
    }

    private var weightDeltaColor: Color {
        if weightDelta > 0 { return .green }
        if weightDelta < 0 { return .orange }
        return .secondary
    }

    private var repsDeltaColor: Color {
        if repsDelta > 0 { return .green }
        if repsDelta < 0 { return .orange }
        return .secondary
    }
}

private struct EffortEditor: View {
    @Bindable var set: WorkoutSetSession

    var body: some View {
        DisclosureGroup("Сложность подхода") {
            VStack(alignment: .leading, spacing: 12) {
                Toggle("RPE", isOn: rpeEnabled)

                if set.rpe != nil {
                    Stepper("RPE: \(rpeText)", value: rpeValue, in: 1...10, step: 0.5)
                }

                Toggle("RIR", isOn: rirEnabled)

                if set.rir != nil {
                    Stepper("Повторов в запасе: \(set.rir ?? 0)", value: rirValue, in: 0...10)
                }

                if set.estimatedOneRepMax > 0 {
                    Label("Расчетный 1ПМ: \(set.estimatedOneRepMax.volumeText) кг", systemImage: "chart.line.uptrend.xyaxis")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.top, 8)
        }
    }

    private var rpeText: String {
        (set.rpe ?? 8).formatted(.number.precision(.fractionLength(0...1)))
    }

    private var rpeEnabled: Binding<Bool> {
        Binding {
            set.rpe != nil
        } set: { isEnabled in
            set.rpe = isEnabled ? 8 : nil
        }
    }

    private var rpeValue: Binding<Double> {
        Binding {
            set.rpe ?? 8
        } set: { value in
            set.rpe = value
        }
    }

    private var rirEnabled: Binding<Bool> {
        Binding {
            set.rir != nil
        } set: { isEnabled in
            set.rir = isEnabled ? 2 : nil
        }
    }

    private var rirValue: Binding<Int> {
        Binding {
            set.rir ?? 2
        } set: { value in
            set.rir = value
        }
    }
}

private struct CurrentExerciseSetsView: View {
    let exercise: WorkoutExerciseSession
    let currentSetID: UUID
    let onAddSet: () -> Void
    let onUndoLastCompletedSet: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Подходы упражнения")
                .font(.headline)

            ForEach(exercise.sortedSets) { set in
                HStack {
                    Image(systemName: set.isCompleted ? "checkmark.circle.fill" : (set.id == currentSetID ? "circle.circle.fill" : "circle"))
                        .foregroundStyle(set.isCompleted ? .green : (set.id == currentSetID ? .indigo : .secondary))

                    Text("Подход \(set.order + 1)")

                    if set.isWarmup {
                        Text("разминка")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }

                    Spacer()

                    Text(set.isCompleted
                         ? "\(set.actualWeight.weightText) x \(set.actualReps)"
                         : "\(set.plannedWeight.weightText) x \(set.plannedReps)")
                        .monospacedDigit()
                        .foregroundStyle(set.isCompleted ? .primary : .secondary)
                }
                .font(.subheadline)
            }

            HStack {
                Button {
                    onAddSet()
                } label: {
                    Label("Добавить подход", systemImage: "plus.circle")
                }

                Spacer()

                if let onUndoLastCompletedSet {
                    Button {
                        onUndoLastCompletedSet()
                    } label: {
                        Label("Отменить галочку", systemImage: "arrow.uturn.backward.circle")
                    }
                }
            }
            .font(.subheadline)
        }
        .padding()
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 8))
    }
}

private struct ActiveExerciseActionsView: View {
    let onEditCurrentExercise: () -> Void
    let onAddExercise: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Управление упражнением")
                .font(.headline)

            HStack {
                Button {
                    onEditCurrentExercise()
                } label: {
                    Label("Изменить текущее", systemImage: "slider.horizontal.3")
                }

                Spacer()

                Button {
                    onAddExercise()
                } label: {
                    Label("Добавить", systemImage: "plus.circle")
                }
            }
            .buttonStyle(.bordered)
        }
        .padding()
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 8))
    }
}

private struct ActiveExerciseDraftEditorView: View {
    @Environment(\.dismiss) private var dismiss
    let mode: ActiveExerciseEditorMode
    let onSave: (ExerciseDraft) -> Void
    @State private var draft: ExerciseDraft

    init(mode: ActiveExerciseEditorMode, onSave: @escaping (ExerciseDraft) -> Void) {
        self.mode = mode
        self.onSave = onSave
        _draft = State(initialValue: mode.draft)
    }

    var body: some View {
        NavigationStack {
            ExerciseDraftEditorView(exercise: $draft)
                .navigationTitle(mode.title)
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
                        .disabled(!canSave)
                    }
                }
        }
    }

    private var canSave: Bool {
        !draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !draft.sets.isEmpty
    }
}

private struct FinishedWorkoutView: View {
    @Bindable var session: WorkoutSession
    let canUpdateTemplate: Bool
    let canCreateTemplate: Bool
    let didUpdateTemplate: Bool
    let didCreateTemplate: Bool
    let onApplyActualsToTemplate: () -> Void
    let onCreateTemplate: () -> Void
    let onResumeLastSet: () -> Void
    let onDone: () -> Void

    var body: some View {
        Form {
            Section("Тренировка") {
                TextField("Название", text: $session.title)
            }

            Section {
                LabeledContent("Длительность", value: session.duration.durationText)
                LabeledContent("Подходы", value: "\(session.completedSetsCount)")
                LabeledContent("Объем", value: "\(session.totalVolume.volumeText) кг")
            }

            Section("Комментарий") {
                TextField("Заметки по тренировке", text: $session.notes, axis: .vertical)
                    .lineLimit(3...8)
            }

            if canUpdateTemplate || canCreateTemplate {
                Section("План") {
                    if canUpdateTemplate {
                        Button {
                            onApplyActualsToTemplate()
                        } label: {
                            Label(
                                didUpdateTemplate ? "Шаблон обновлен" : "Сделать факт новым планом",
                                systemImage: didUpdateTemplate ? "checkmark.circle.fill" : "arrow.triangle.2.circlepath"
                            )
                            .frame(maxWidth: .infinity)
                        }
                        .disabled(didUpdateTemplate)
                    }

                    if canCreateTemplate {
                        Button {
                            onCreateTemplate()
                        } label: {
                            Label(
                                didCreateTemplate ? "Шаблон создан" : "Сохранить как шаблон",
                                systemImage: didCreateTemplate ? "checkmark.circle.fill" : "doc.badge.plus"
                            )
                            .frame(maxWidth: .infinity)
                        }
                        .disabled(didCreateTemplate)
                    }
                }
                .listRowBackground(Color.clear)
            }

            Section {
                Button {
                    onResumeLastSet()
                } label: {
                    Label("Вернуться к последнему подходу", systemImage: "arrow.uturn.backward")
                        .frame(maxWidth: .infinity)
                }

                Button {
                    onDone()
                } label: {
                    Label("Готово", systemImage: "checkmark")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
            }
            .listRowBackground(Color.clear)
        }
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
