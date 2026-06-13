import Foundation
import SwiftData
import SwiftUI

private enum HistoryMode: String, CaseIterable, Equatable, Identifiable {
    case list = "Список"
    case calendar = "Календарь"

    var id: String { rawValue }
}

struct HistoryView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \WorkoutSession.startedAt, order: .reverse) private var sessions: [WorkoutSession]
    @Query(sort: \ScheduledWorkout.scheduledAt, order: .forward) private var scheduledWorkouts: [ScheduledWorkout]
    @State private var mode: HistoryMode = .list
    @State private var selectedDate = Date()
    @State private var searchText = ""

    var body: some View {
        List {
            Picker("Вид", selection: $mode) {
                ForEach(HistoryMode.allCases) { mode in
                    Text(mode.rawValue).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .listRowSeparator(.hidden)

            if sessions.isEmpty && scheduledWorkouts.isEmpty {
                ContentUnavailableView("История пуста", systemImage: "clock.arrow.circlepath")
                    .listRowSeparator(.hidden)
            } else if mode == .calendar {
                calendarContent
            } else if filteredSessions.isEmpty {
                ContentUnavailableView("Ничего не найдено", systemImage: "magnifyingglass")
                    .listRowSeparator(.hidden)
            } else {
                Section {
                    ForEach(filteredSessions) { session in
                        sessionRow(session)
                    }
                }
            }
        }
        .navigationTitle("История")
        .searchable(text: $searchText, prompt: "Тренировка, упражнение, комментарий")
    }

    @ViewBuilder
    private var calendarContent: some View {
        Section {
            DatePicker("Дата", selection: $selectedDate, displayedComponents: .date)
                .datePickerStyle(.graphical)
        }

        if selectedDaySessions.isEmpty && selectedDayScheduledWorkouts.isEmpty {
            ContentUnavailableView("В этот день тренировок нет", systemImage: "calendar")
                .listRowSeparator(.hidden)
        } else {
            Section("Итог за день") {
                LabeledContent("Тренировок", value: "\(selectedDaySummary.workoutsCount)")
                LabeledContent("В плане", value: "\(selectedDaySummary.scheduledWorkoutsCount)")
                LabeledContent("Подходов", value: "\(selectedDaySummary.completedSetsCount)")
                LabeledContent("Объем", value: "\(selectedDaySummary.totalVolume.volumeText) кг")

                if selectedDaySummary.duration > 0 {
                    LabeledContent("Время", value: selectedDaySummary.duration.durationText)
                }
            }

            if !selectedDayScheduledWorkouts.isEmpty {
                Section("План") {
                    ForEach(selectedDayScheduledWorkouts) { scheduledWorkout in
                        ScheduledWorkoutCalendarRow(scheduledWorkout: scheduledWorkout)
                    }
                }
            }

            if !selectedDaySessions.isEmpty {
                Section(selectedDate.compactDateText) {
                    ForEach(selectedDaySessions) { session in
                        sessionRow(session)
                    }
                }
            }
        }
    }

    private var filteredSessions: [WorkoutSession] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !query.isEmpty else { return sessions }

        return sessions.filter { session in
            session.title.localizedCaseInsensitiveContains(query) ||
            session.notes.localizedCaseInsensitiveContains(query) ||
            session.sortedExercises.contains { exercise in
                exercise.name.localizedCaseInsensitiveContains(query) ||
                exercise.notes.localizedCaseInsensitiveContains(query) ||
                exercise.sortedSets.contains { $0.notes.localizedCaseInsensitiveContains(query) }
            }
        }
    }

    private var filteredScheduledWorkouts: [ScheduledWorkout] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !query.isEmpty else { return scheduledWorkouts }

        return scheduledWorkouts.filter { scheduledWorkout in
            scheduledWorkout.title.localizedCaseInsensitiveContains(query) ||
            scheduledWorkout.notes.localizedCaseInsensitiveContains(query)
        }
    }

    private var selectedDaySessions: [WorkoutSession] {
        filteredSessions.filter {
            Calendar.current.isDate($0.startedAt, inSameDayAs: selectedDate)
        }
    }

    private var selectedDayScheduledWorkouts: [ScheduledWorkout] {
        filteredScheduledWorkouts.filter {
            Calendar.current.isDate($0.scheduledAt, inSameDayAs: selectedDate)
        }
    }

    private var selectedDaySummary: DayHistorySummary {
        DayHistorySummary.make(
            from: selectedDaySessions,
            scheduledWorkouts: selectedDayScheduledWorkouts
        )
    }

    private func sessionRow(_ session: WorkoutSession) -> some View {
        NavigationLink {
            WorkoutSessionDetailView(session: session)
        } label: {
            WorkoutSessionRow(session: session)
        }
        .swipeActions {
            Button("Удалить", role: .destructive) {
                delete(session)
            }
        }
    }

    private func delete(_ session: WorkoutSession) {
        modelContext.delete(session)
        try? modelContext.save()
    }
}

private struct DayHistorySummary {
    let workoutsCount: Int
    let scheduledWorkoutsCount: Int
    let completedSetsCount: Int
    let totalVolume: Double
    let duration: TimeInterval

    static func make(
        from sessions: [WorkoutSession],
        scheduledWorkouts: [ScheduledWorkout]
    ) -> DayHistorySummary {
        DayHistorySummary(
            workoutsCount: sessions.count,
            scheduledWorkoutsCount: scheduledWorkouts.count,
            completedSetsCount: sessions.reduce(0) { $0 + $1.completedSetsCount },
            totalVolume: sessions.reduce(0) { $0 + $1.totalVolume },
            duration: sessions.reduce(0) { $0 + $1.duration }
        )
    }
}

private struct ScheduledWorkoutCalendarRow: View {
    let scheduledWorkout: ScheduledWorkout

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label(scheduledWorkout.title, systemImage: statusIcon)
                    .font(.headline)
                    .foregroundStyle(statusColor)

                Spacer()

                Text(statusText)
                    .font(.caption)
                    .foregroundStyle(statusColor)
            }

            Text(scheduledWorkout.scheduledAt.workoutDateText)
                .font(.subheadline)
                .foregroundStyle(.secondary)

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
        }
        .padding(.vertical, 4)
    }

    private var statusIcon: String {
        if scheduledWorkout.isCompleted {
            return "checkmark.circle.fill"
        }

        if scheduledWorkout.scheduledAt < .now {
            return "exclamationmark.circle.fill"
        }

        return "calendar.badge.clock"
    }

    private var statusText: String {
        if scheduledWorkout.isCompleted {
            return "выполнено"
        }

        if scheduledWorkout.scheduledAt < .now {
            return "просрочено"
        }

        return "запланировано"
    }

    private var statusColor: Color {
        if scheduledWorkout.isCompleted {
            return .secondary
        }

        if scheduledWorkout.scheduledAt < .now {
            return .orange
        }

        return .blue
    }
}

private struct WorkoutSessionRow: View {
    let session: WorkoutSession

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(session.title)
                    .font(.headline)

                Spacer()

                Text(session.completedAt == nil ? "активна" : session.duration.durationText)
                    .font(.caption)
                    .foregroundStyle(session.completedAt == nil ? .orange : .secondary)
            }

            Text(session.startedAt.workoutDateText)
                .font(.subheadline)
                .foregroundStyle(.secondary)

            HStack(spacing: 12) {
                Label("\(session.completedSetsCount)", systemImage: "checkmark.circle")
                Label("\(session.totalVolume.volumeText) кг", systemImage: "scalemass")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }
}

struct WorkoutSessionDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \WorkoutSession.startedAt, order: .reverse) private var allSessions: [WorkoutSession]
    @Bindable var session: WorkoutSession
    @State private var activeSession: WorkoutSession?

    var body: some View {
        List {
            if session.completedAt == nil {
                Section {
                    Button {
                        activeSession = session
                    } label: {
                        Label("Продолжить тренировку", systemImage: "play.fill")
                            .frame(maxWidth: .infinity, alignment: .center)
                    }
                    .buttonStyle(.borderedProminent)
                }
                .listRowBackground(Color.clear)
            }

            Section("Тренировка") {
                TextField("Название", text: $session.title)
            }

            Section("Итог") {
                LabeledContent("Начало", value: session.startedAt.workoutDateText)
                if let completedAt = session.completedAt {
                    LabeledContent("Завершение", value: completedAt.workoutDateText)
                }
                LabeledContent("Длительность", value: session.duration.durationText)
                LabeledContent("Подходы", value: "\(session.completedSetsCount)")
                LabeledContent("Объем", value: "\(session.totalVolume.volumeText) кг")
            }

            Section("Комментарий") {
                TextField("Заметки по тренировке", text: $session.notes, axis: .vertical)
                    .lineLimit(3...8)
            }

            ForEach(session.sortedExercises) { exercise in
                Section(exercise.name) {
                    ForEach(exercise.sortedSets) { set in
                        SessionSetRow(set: set, recordBadges: recordBadges(for: set, exerciseName: exercise.name))
                    }

                    if !exercise.notes.isEmpty {
                        Text(exercise.notes)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .navigationTitle(session.title)
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear {
            try? modelContext.save()
        }
        .fullScreenCover(item: $activeSession) { session in
            ActiveWorkoutView(session: session)
        }
    }

    private func recordBadges(for set: WorkoutSetSession, exerciseName: String) -> [String] {
        guard set.isCompleted, !set.isWarmup else { return [] }

        let comparableSets = allSessions
            .flatMap(\.exercises)
            .filter { $0.name.localizedCaseInsensitiveCompare(exerciseName) == .orderedSame }
            .flatMap(\.sets)
            .filter { $0.isCompleted && !$0.isWarmup }

        guard !comparableSets.isEmpty else { return [] }

        var badges: [String] = []
        let bestWeight = comparableSets.map(\.actualWeight).max() ?? 0
        let bestEstimatedOneRepMax = comparableSets.map(\.estimatedOneRepMax).max() ?? 0

        if set.actualWeight > 0, set.actualWeight == bestWeight {
            badges.append("PR вес")
        }

        if set.estimatedOneRepMax > 0, set.estimatedOneRepMax == bestEstimatedOneRepMax {
            badges.append("PR 1ПМ")
        }

        return badges
    }
}

private struct SessionSetRow: View {
    let set: WorkoutSetSession
    let recordBadges: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: set.isCompleted ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(set.isCompleted ? .green : .secondary)

                Text("Подход \(set.order + 1)")

                if set.isWarmup {
                    Text("разминка")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }

                Spacer()
            }

            HStack {
                Label("План \(set.plannedWeight.weightText) кг x \(set.plannedReps)", systemImage: "list.bullet.clipboard")
                Spacer()
                Label(factText, systemImage: "checkmark.seal")
            }
            .font(.footnote)
            .foregroundStyle(.secondary)

            if !set.notes.isEmpty {
                Text(set.notes)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            if set.isCompleted {
                if !recordBadges.isEmpty {
                    HStack {
                        ForEach(recordBadges, id: \.self) { badge in
                            Label(badge, systemImage: "trophy.fill")
                                .foregroundStyle(.yellow)
                        }
                    }
                    .font(.caption)
                }

                HStack(spacing: 12) {
                    if let rpe = set.rpe {
                        Label("RPE \(rpe.formatted(.number.precision(.fractionLength(0...1))))", systemImage: "gauge.with.dots.needle.67percent")
                    }

                    if let rir = set.rir {
                        Label("RIR \(rir)", systemImage: "battery.75percent")
                    }

                    if set.estimatedOneRepMax > 0 {
                        Label("1ПМ \(set.estimatedOneRepMax.volumeText) кг", systemImage: "chart.line.uptrend.xyaxis")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }

    private var factText: String {
        guard set.isCompleted else { return "не выполнен" }
        return "\(set.actualWeight.weightText) кг x \(set.actualReps)"
    }
}
