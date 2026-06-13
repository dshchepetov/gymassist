import Charts
import Foundation
import SwiftData
import SwiftUI

private enum StatsPeriod: String, CaseIterable, Identifiable {
    case days30 = "30 дней"
    case days90 = "90 дней"
    case all = "Все"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .days30:
            return "Последние 30 дней"
        case .days90:
            return "Последние 90 дней"
        case .all:
            return "Все время"
        }
    }

    var recordsTitle: String {
        switch self {
        case .all:
            return "Личные рекорды"
        case .days30, .days90:
            return "Рекорды за период"
        }
    }

    func filtered(_ sessions: [WorkoutSession]) -> [WorkoutSession] {
        guard let startDate else { return sessions }
        return sessions.filter { $0.startedAt >= startDate }
    }

    private var startDate: Date? {
        switch self {
        case .days30:
            return Calendar.current.date(byAdding: .day, value: -30, to: .now)
        case .days90:
            return Calendar.current.date(byAdding: .day, value: -90, to: .now)
        case .all:
            return nil
        }
    }
}

struct StatsView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \WorkoutSession.startedAt, order: .reverse) private var sessions: [WorkoutSession]
    @Query(sort: \ExerciseGoal.createdAt, order: .reverse) private var goals: [ExerciseGoal]
    @State private var goalEditorMode: ExerciseGoalEditorMode?
    @State private var selectedPeriod: StatsPeriod = .days30

    private var stats: [ExerciseStat] {
        ExerciseStat.make(from: periodSessions)
    }

    private var allTimeStats: [ExerciseStat] {
        ExerciseStat.make(from: sessions)
    }

    private var periodSessions: [WorkoutSession] {
        selectedPeriod.filtered(sessions)
    }

    private var summary: PeriodSummary {
        PeriodSummary.make(from: periodSessions)
    }

    private var records: [RecordSummary] {
        RecordSummary.make(from: stats)
    }

    private var muscleGroupStats: [MuscleGroupStat] {
        MuscleGroupStat.make(from: periodSessions)
    }

    private var weeklyVolumePoints: [WeeklyVolumePoint] {
        WeeklyVolumePoint.make(from: periodSessions)
    }

    private var goalStatSnapshots: [ExerciseGoalStatSnapshot] {
        allTimeStats.map {
            ExerciseGoalStatSnapshot(
                exerciseName: $0.name,
                bestWeight: $0.bestWeight,
                bestReps: $0.bestReps,
                bestEstimatedOneRepMax: $0.bestEstimatedOneRepMax
            )
        }
    }

    private var activeGoals: [ExerciseGoal] {
        goals.filter { !$0.isArchived }
    }

    private var archivedGoals: [ExerciseGoal] {
        goals.filter { $0.isArchived }
    }

    private var goalProgresses: [ExerciseGoalProgress] {
        ExerciseGoalProgress.make(goals: activeGoals, statSnapshots: goalStatSnapshots)
    }

    private var archivedGoalProgresses: [ExerciseGoalProgress] {
        ExerciseGoalProgress.make(goals: archivedGoals, statSnapshots: goalStatSnapshots)
    }

    private var suggestedExerciseNames: [String] {
        allTimeStats.map(\.name).sorted {
            $0.localizedCaseInsensitiveCompare($1) == .orderedAscending
        }
    }

    var body: some View {
        List {
            if !goalProgresses.isEmpty {
                Section("Цели") {
                    ForEach(goalProgresses) { progress in
                        Button {
                            goalEditorMode = .edit(progress.goal)
                        } label: {
                            ExerciseGoalProgressRow(progress: progress)
                        }
                        .buttonStyle(.plain)
                        .swipeActions(edge: .trailing) {
                            Button("Удалить", role: .destructive) {
                                delete(progress.goal)
                            }

                            Button {
                                archive(progress.goal)
                            } label: {
                                Label("Архив", systemImage: "archivebox")
                            }
                            .tint(.gray)

                            Button {
                                complete(progress.goal)
                            } label: {
                                Label("Готово", systemImage: "checkmark")
                            }
                            .tint(.green)
                        }
                    }
                }
            }

            if !archivedGoalProgresses.isEmpty {
                Section("Архив целей") {
                    ForEach(archivedGoalProgresses) { progress in
                        ExerciseGoalProgressRow(progress: progress)
                            .opacity(0.65)
                            .swipeActions(edge: .trailing) {
                                Button("Удалить", role: .destructive) {
                                    delete(progress.goal)
                                }

                                Button {
                                    restore(progress.goal)
                                } label: {
                                    Label("Вернуть", systemImage: "arrow.uturn.backward")
                                }
                                .tint(.blue)
                            }
                    }
                }
            }

            if !sessions.isEmpty {
                Section("Период") {
                    Picker("Период", selection: $selectedPeriod) {
                        ForEach(StatsPeriod.allCases) { period in
                            Text(period.rawValue).tag(period)
                        }
                    }
                    .pickerStyle(.segmented)
                }
            }

            if sessions.isEmpty {
                ContentUnavailableView("Пока нет статистики", systemImage: "chart.xyaxis.line")
                    .listRowSeparator(.hidden)
            } else if periodSessions.isEmpty {
                ContentUnavailableView("Нет данных за выбранный период", systemImage: "calendar.badge.exclamationmark")
                    .listRowSeparator(.hidden)
            } else {
                Section(selectedPeriod.title) {
                    LabeledContent("Тренировок", value: "\(summary.workoutsCount)")
                    LabeledContent("Подходов", value: "\(summary.completedSetsCount)")
                    LabeledContent("Объем", value: "\(summary.totalVolume.volumeText) кг")

                    if summary.averageDuration > 0 {
                        LabeledContent("Средняя длительность", value: summary.averageDuration.durationText)
                    }

                    if let topExercise = summary.topExercise {
                        LabeledContent("Главное упражнение", value: topExercise)
                    }
                }

                if !weeklyVolumePoints.isEmpty {
                    Section("Динамика объема") {
                        WeeklyVolumeChart(points: weeklyVolumePoints)
                    }
                }

                if !muscleGroupStats.isEmpty {
                    Section("Группы мышц") {
                        ForEach(muscleGroupStats) { stat in
                            MuscleGroupStatRow(stat: stat, totalVolume: summary.totalVolume)
                        }
                    }
                }

                if !records.isEmpty {
                    Section(selectedPeriod.recordsTitle) {
                        ForEach(records) { record in
                            RecordSummaryRow(record: record)
                        }
                    }
                }

                if stats.isEmpty {
                    ContentUnavailableView("Нет рабочих подходов", systemImage: "chart.xyaxis.line")
                        .listRowSeparator(.hidden)
                } else {
                    Section("Упражнения") {
                        ForEach(stats) { stat in
                            NavigationLink {
                                ExerciseProgressDetailView(stat: stat)
                            } label: {
                                ExerciseStatRow(stat: stat)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("Статистика")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    goalEditorMode = .create
                } label: {
                    Label("Добавить цель", systemImage: "target")
                }
            }
        }
        .sheet(item: $goalEditorMode) { mode in
            ExerciseGoalEditorView(
                mode: mode,
                suggestedExerciseNames: suggestedExerciseNames
            ) { draft in
                save(draft, mode: mode)
            }
        }
    }

    private func save(_ draft: ExerciseGoalDraft, mode: ExerciseGoalEditorMode) {
        guard let targetWeight = draft.targetWeight else { return }

        let exerciseName = draft.exerciseName.trimmingCharacters(in: .whitespacesAndNewlines)
        let notes = draft.notes.trimmingCharacters(in: .whitespacesAndNewlines)

        switch mode {
        case .create:
            let goal = ExerciseGoal(
                exerciseName: exerciseName,
                targetWeight: targetWeight,
                targetReps: draft.targetReps,
                targetDate: draft.resolvedTargetDate,
                notes: notes
            )
            modelContext.insert(goal)

        case let .edit(goal):
            goal.exerciseName = exerciseName
            goal.targetWeight = targetWeight
            goal.targetReps = draft.targetReps
            goal.targetDate = draft.resolvedTargetDate
            goal.notes = notes
        }

        try? modelContext.save()
    }

    private func complete(_ goal: ExerciseGoal) {
        goal.completedAt = .now
        goal.isArchived = true
        try? modelContext.save()
    }

    private func archive(_ goal: ExerciseGoal) {
        goal.isArchived = true
        try? modelContext.save()
    }

    private func restore(_ goal: ExerciseGoal) {
        goal.isArchived = false
        goal.completedAt = nil
        try? modelContext.save()
    }

    private func delete(_ goal: ExerciseGoal) {
        modelContext.delete(goal)
        try? modelContext.save()
    }
}

private struct RecordSummary: Identifiable {
    enum Kind: String {
        case bestEstimatedOneRepMax = "Лучший 1ПМ"
        case bestWeight = "Самый большой вес"
        case bestWorkoutVolume = "Лучший объем"
    }

    let kind: Kind
    let exerciseName: String
    let value: Double
    let date: Date?

    var id: String {
        "\(kind.rawValue)-\(exerciseName)"
    }

    var valueText: String {
        "\(value.volumeText) кг"
    }

    static func make(from stats: [ExerciseStat]) -> [RecordSummary] {
        var records: [RecordSummary] = []

        if let bestOneRepMax = stats.max(by: { $0.bestEstimatedOneRepMax < $1.bestEstimatedOneRepMax }),
           bestOneRepMax.bestEstimatedOneRepMax > 0 {
            records.append(RecordSummary(
                kind: .bestEstimatedOneRepMax,
                exerciseName: bestOneRepMax.name,
                value: bestOneRepMax.bestEstimatedOneRepMax,
                date: bestOneRepMax.bestEstimatedOneRepMaxPoint?.date
            ))
        }

        if let bestWeight = stats.max(by: { $0.bestWeight < $1.bestWeight }), bestWeight.bestWeight > 0 {
            records.append(RecordSummary(
                kind: .bestWeight,
                exerciseName: bestWeight.name,
                value: bestWeight.bestWeight,
                date: bestWeight.bestWeightPoint?.date
            ))
        }

        if let bestVolume = stats.max(by: { ($0.bestVolumePoint?.volume ?? 0) < ($1.bestVolumePoint?.volume ?? 0) }),
           let point = bestVolume.bestVolumePoint,
           point.volume > 0 {
            records.append(RecordSummary(
                kind: .bestWorkoutVolume,
                exerciseName: bestVolume.name,
                value: point.volume,
                date: point.date
            ))
        }

        return records
    }
}

private struct RecordSummaryRow: View {
    let record: RecordSummary

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Label(record.kind.rawValue, systemImage: iconName)
                    .font(.headline)

                Spacer()

                Text(record.valueText)
                    .monospacedDigit()
            }

            HStack(spacing: 8) {
                Text(record.exerciseName)

                if let date = record.date {
                    Text(date.compactDateText)
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }

    private var iconName: String {
        switch record.kind {
        case .bestEstimatedOneRepMax:
            return "chart.line.uptrend.xyaxis"
        case .bestWeight:
            return "dumbbell"
        case .bestWorkoutVolume:
            return "scalemass"
        }
    }
}

private struct PeriodSummary {
    let workoutsCount: Int
    let completedSetsCount: Int
    let totalVolume: Double
    let averageDuration: TimeInterval
    let topExercise: String?

    static func make(from sessions: [WorkoutSession]) -> PeriodSummary {
        let completedSessions = sessions.filter { $0.completedAt != nil }
        let totalVolume = sessions.reduce(0) { $0 + $1.totalVolume }
        let completedSetsCount = sessions.reduce(0) { $0 + $1.completedSetsCount }
        let totalDuration = completedSessions.reduce(0) { $0 + $1.duration }
        let averageDuration = completedSessions.isEmpty ? 0 : totalDuration / Double(completedSessions.count)

        var exerciseVolumes: [String: Double] = [:]
        for session in sessions {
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

        return PeriodSummary(
            workoutsCount: sessions.count,
            completedSetsCount: completedSetsCount,
            totalVolume: totalVolume,
            averageDuration: averageDuration,
            topExercise: topExercise
        )
    }
}

private struct WeeklyVolumePoint: Identifiable {
    let weekStart: Date
    let volume: Double
    let completedSetsCount: Int
    let workoutsCount: Int

    var id: Date { weekStart }

    static func make(from sessions: [WorkoutSession]) -> [WeeklyVolumePoint] {
        var buckets: [Date: (volume: Double, completedSetsCount: Int, workoutsCount: Int)] = [:]
        let calendar = Calendar.current

        for session in sessions {
            let volume = session.totalVolume
            guard volume > 0 else { continue }

            let weekStart = calendar.dateInterval(of: .weekOfYear, for: session.startedAt)?.start ?? session.startedAt
            var bucket = buckets[weekStart] ?? (volume: 0, completedSetsCount: 0, workoutsCount: 0)
            bucket.volume += volume
            bucket.completedSetsCount += session.completedSetsCount
            bucket.workoutsCount += 1
            buckets[weekStart] = bucket
        }

        return buckets.map { weekStart, bucket in
            WeeklyVolumePoint(
                weekStart: weekStart,
                volume: bucket.volume,
                completedSetsCount: bucket.completedSetsCount,
                workoutsCount: bucket.workoutsCount
            )
        }
        .sorted { $0.weekStart < $1.weekStart }
    }
}

private struct WeeklyVolumeChart: View {
    let points: [WeeklyVolumePoint]

    private var latestPoint: WeeklyVolumePoint? {
        points.last
    }

    private var previousPoint: WeeklyVolumePoint? {
        guard points.count > 1 else { return nil }
        return points[points.count - 2]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Chart(points) { point in
                BarMark(
                    x: .value("Неделя", point.weekStart),
                    y: .value("Объем", point.volume)
                )
                .foregroundStyle(.indigo)
            }
            .frame(height: 180)

            if let latestPoint {
                HStack(spacing: 12) {
                    Label("\(latestPoint.volume.volumeText) кг", systemImage: "scalemass")
                    Label("\(latestPoint.completedSetsCount)", systemImage: "checkmark.circle")
                    Label("\(latestPoint.workoutsCount)", systemImage: "calendar")
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            if let trendText {
                Text(trendText)
                    .font(.footnote)
                    .foregroundStyle(trendColor)
            }
        }
        .padding(.vertical, 4)
    }

    private var trendText: String? {
        guard let latestPoint, let previousPoint else { return nil }
        let delta = latestPoint.volume - previousPoint.volume

        if delta == 0 {
            return "к прошлой неделе без изменений"
        }

        let sign = delta > 0 ? "+" : ""
        return "\(sign)\(delta.volumeText) кг к прошлой неделе"
    }

    private var trendColor: Color {
        guard let latestPoint, let previousPoint else { return .secondary }
        if latestPoint.volume > previousPoint.volume { return .green }
        if latestPoint.volume < previousPoint.volume { return .orange }
        return .secondary
    }
}

private struct MuscleGroupStat: Identifiable {
    let muscleGroup: MuscleGroup
    let volume: Double
    let completedSetsCount: Int
    let sessionsCount: Int

    var id: String { muscleGroup.rawValue }

    func share(of totalVolume: Double) -> Double {
        guard totalVolume > 0 else { return 0 }
        return min(1, max(0, volume / totalVolume))
    }

    func shareText(of totalVolume: Double) -> String {
        let percent = Int((share(of: totalVolume) * 100).rounded())
        return "\(percent)%"
    }

    static func make(from sessions: [WorkoutSession]) -> [MuscleGroupStat] {
        var buckets: [MuscleGroup: (volume: Double, completedSetsCount: Int, sessionIDs: Set<UUID>)] = [:]

        for session in sessions {
            for exercise in session.sortedExercises {
                let workSets = exercise.sortedSets.filter { $0.isCompleted && !$0.isWarmup }
                guard !workSets.isEmpty else { continue }

                let volume = workSets.reduce(0) { $0 + $1.volume }
                guard volume > 0 else { continue }

                var bucket = buckets[exercise.muscleGroup] ?? (volume: 0, completedSetsCount: 0, sessionIDs: [])
                bucket.volume += volume
                bucket.completedSetsCount += workSets.count
                bucket.sessionIDs.insert(session.id)
                buckets[exercise.muscleGroup] = bucket
            }
        }

        return buckets.map { muscleGroup, bucket in
            MuscleGroupStat(
                muscleGroup: muscleGroup,
                volume: bucket.volume,
                completedSetsCount: bucket.completedSetsCount,
                sessionsCount: bucket.sessionIDs.count
            )
        }
        .sorted { lhs, rhs in
            lhs.volume > rhs.volume
        }
    }
}

private struct MuscleGroupStatRow: View {
    let stat: MuscleGroupStat
    let totalVolume: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(stat.muscleGroup.rawValue, systemImage: iconName)
                    .font(.headline)

                Spacer()

                Text(stat.shareText(of: totalVolume))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }

            ProgressView(value: stat.share(of: totalVolume))

            HStack(spacing: 12) {
                Label("\(stat.volume.volumeText) кг", systemImage: "scalemass")
                Label("\(stat.completedSetsCount)", systemImage: "checkmark.circle")
                Label("\(stat.sessionsCount)", systemImage: "calendar")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }

    private var iconName: String {
        switch stat.muscleGroup {
        case .chest:
            return "figure.strengthtraining.traditional"
        case .back:
            return "figure.pullup"
        case .legs:
            return "figure.strengthtraining.functional"
        case .shoulders:
            return "figure.arms.open"
        case .arms:
            return "dumbbell"
        case .core:
            return "figure.core.training"
        case .cardio:
            return "heart"
        case .other:
            return "target"
        }
    }
}

private struct ExerciseStat: Identifiable {
    let name: String
    let points: [ExerciseProgressPoint]
    let bestWeight: Double
    let bestReps: Int
    let bestEstimatedOneRepMax: Double

    var id: String { name }
    var sessionsCount: Int { points.count }
    var lastPoint: ExerciseProgressPoint? { points.last }
    var previousPoint: ExerciseProgressPoint? { points.dropLast().last }
    var bestVolumePoint: ExerciseProgressPoint? { points.max { $0.volume < $1.volume } }
    var bestWeightPoint: ExerciseProgressPoint? { points.max { $0.bestWeight < $1.bestWeight } }
    var bestEstimatedOneRepMaxPoint: ExerciseProgressPoint? {
        points.max { $0.estimatedOneRepMax < $1.estimatedOneRepMax }
    }
    var monthAgoPoint: ExerciseProgressPoint? {
        guard let lastPoint else { return nil }
        let targetDate = Calendar.current.date(byAdding: .day, value: -30, to: lastPoint.date) ?? lastPoint.date
        return points.filter { $0.date <= targetDate }.last
    }

    var trendText: String {
        guard let lastPoint, let previousPoint else { return "нет сравнения" }
        let delta = lastPoint.volume - previousPoint.volume

        if delta == 0 {
            return "без изменений"
        }

        let sign = delta > 0 ? "+" : ""
        return "\(sign)\(delta.volumeText) кг к прошлой"
    }

    var trendSymbol: String {
        guard let lastPoint, let previousPoint else { return "minus" }
        if lastPoint.volume > previousPoint.volume { return "arrow.up.right" }
        if lastPoint.volume < previousPoint.volume { return "arrow.down.right" }
        return "minus"
    }

    var monthTrendText: String? {
        guard let lastPoint, let monthAgoPoint else { return nil }
        let delta = lastPoint.volume - monthAgoPoint.volume

        if delta == 0 {
            return "за месяц без изменений"
        }

        let sign = delta > 0 ? "+" : ""
        return "\(sign)\(delta.volumeText) кг за месяц"
    }

    static func make(from sessions: [WorkoutSession]) -> [ExerciseStat] {
        var buckets: [String: [ExerciseProgressPoint]] = [:]

        for session in sessions where session.completedSetsCount > 0 {
            for exercise in session.sortedExercises {
                let completedSets = exercise.sortedSets.filter(\.isCompleted)
                guard !completedSets.isEmpty else { continue }

                let workSets = completedSets.filter { !$0.isWarmup }
                guard !workSets.isEmpty else { continue }

                let volume = workSets.reduce(0) { $0 + $1.volume }
                let bestWeight = completedSets.map(\.actualWeight).max() ?? 0
                let bestReps = completedSets.map(\.actualReps).max() ?? 0
                let estimatedOneRepMax = workSets.map(\.estimatedOneRepMax).max() ?? 0

                buckets[exercise.name, default: []].append(ExerciseProgressPoint(
                    date: session.startedAt,
                    volume: volume,
                    bestWeight: bestWeight,
                    bestReps: bestReps,
                    estimatedOneRepMax: estimatedOneRepMax,
                    sets: workSets.count,
                    setSnapshots: completedSets.map { ExerciseSetSnapshot(set: $0) }
                ))
            }
        }

        return buckets.map { name, points in
            let sortedPoints = points.sorted { $0.date < $1.date }
            return ExerciseStat(
                name: name,
                points: sortedPoints,
                bestWeight: sortedPoints.map(\.bestWeight).max() ?? 0,
                bestReps: sortedPoints.map(\.bestReps).max() ?? 0,
                bestEstimatedOneRepMax: sortedPoints.map(\.estimatedOneRepMax).max() ?? 0
            )
        }
        .sorted { lhs, rhs in
            (lhs.lastPoint?.date ?? .distantPast) > (rhs.lastPoint?.date ?? .distantPast)
        }
    }
}

private struct ExerciseProgressPoint: Identifiable {
    let id = UUID()
    let date: Date
    let volume: Double
    let bestWeight: Double
    let bestReps: Int
    let estimatedOneRepMax: Double
    let sets: Int
    let setSnapshots: [ExerciseSetSnapshot]

    func value(for metric: ChartMetric) -> Double {
        switch metric {
        case .volume:
            return volume
        case .estimatedOneRepMax:
            return estimatedOneRepMax
        }
    }
}

private struct ExerciseSetSnapshot: Identifiable {
    let id: UUID
    let order: Int
    let plannedWeight: Double
    let plannedReps: Int
    let actualWeight: Double
    let actualReps: Int
    let isWarmup: Bool
    let rpe: Double?
    let rir: Int?
    let estimatedOneRepMax: Double

    init(set: WorkoutSetSession) {
        id = set.id
        order = set.order
        plannedWeight = set.plannedWeight
        plannedReps = set.plannedReps
        actualWeight = set.actualWeight
        actualReps = set.actualReps
        isWarmup = set.isWarmup
        rpe = set.rpe
        rir = set.rir
        estimatedOneRepMax = set.estimatedOneRepMax
    }

    var plannedText: String {
        "\(plannedWeight.weightText) кг x \(plannedReps)"
    }

    var actualText: String {
        "\(actualWeight.weightText) кг x \(actualReps)"
    }

    var deltaText: String {
        let weightDelta = actualWeight - plannedWeight
        let repsDelta = actualReps - plannedReps

        if weightDelta == 0 && repsDelta == 0 {
            return "как план"
        }

        let weightPart = weightDelta == 0 ? nil : "\(weightDelta > 0 ? "+" : "")\(weightDelta.volumeText) кг"
        let repsPart = repsDelta == 0 ? nil : "\(repsDelta > 0 ? "+" : "")\(repsDelta) повт."
        return [weightPart, repsPart].compactMap { $0 }.joined(separator: ", ")
    }
}

private enum ChartMetric: String, CaseIterable, Identifiable {
    case volume = "Объем"
    case estimatedOneRepMax = "1ПМ"

    var id: String { rawValue }
}

private struct ExerciseStatRow: View {
    let stat: ExerciseStat

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(stat.name)
                    .font(.headline)

                Spacer()

                Image(systemName: stat.trendSymbol)
                    .foregroundStyle(trendColor)
            }

            HStack(spacing: 14) {
                if let lastPoint = stat.lastPoint {
                    Label("\(lastPoint.volume.volumeText) кг", systemImage: "scalemass")
                    Label(lastPoint.date.compactDateText, systemImage: "calendar")
                }

                Label("\(stat.sessionsCount)", systemImage: "number")
            }
            .font(.caption)
            .foregroundStyle(.secondary)

            Text(stat.trendText)
                .font(.footnote)
                .foregroundStyle(trendColor)
        }
        .padding(.vertical, 4)
    }

    private var trendColor: Color {
        guard let lastPoint = stat.lastPoint, let previousPoint = stat.previousPoint else { return .secondary }
        if lastPoint.volume > previousPoint.volume { return .green }
        if lastPoint.volume < previousPoint.volume { return .orange }
        return .secondary
    }
}

private struct ExerciseProgressDetailView: View {
    let stat: ExerciseStat
    @State private var chartMetric: ChartMetric = .volume

    var body: some View {
        List {
            Section("Итог") {
                LabeledContent("Тренировок", value: "\(stat.sessionsCount)")
                LabeledContent("Лучший вес", value: "\(stat.bestWeight.weightText) кг")
                LabeledContent("Лучшие повторы", value: "\(stat.bestReps)")
                if stat.bestEstimatedOneRepMax > 0 {
                    LabeledContent("Лучший расчетный 1ПМ", value: "\(stat.bestEstimatedOneRepMax.volumeText) кг")
                }
                if let lastPoint = stat.lastPoint {
                    LabeledContent("Последний объем", value: "\(lastPoint.volume.volumeText) кг")
                }
                if let previousPoint = stat.previousPoint {
                    LabeledContent("Предыдущий объем", value: "\(previousPoint.volume.volumeText) кг")
                }
                if let monthAgoPoint = stat.monthAgoPoint {
                    LabeledContent("Около месяца назад", value: "\(monthAgoPoint.volume.volumeText) кг")
                }
                if let monthTrendText = stat.monthTrendText {
                    LabeledContent("Динамика за месяц", value: monthTrendText)
                }
            }

            Section("График") {
                Picker("Метрика", selection: $chartMetric) {
                    ForEach(ChartMetric.allCases) { metric in
                        Text(metric.rawValue).tag(metric)
                    }
                }
                .pickerStyle(.segmented)

                if stat.points.count > 1 {
                    Chart(stat.points) { point in
                        LineMark(
                            x: .value("Дата", point.date),
                            y: .value(chartMetric.rawValue, point.value(for: chartMetric))
                        )
                        PointMark(
                            x: .value("Дата", point.date),
                            y: .value(chartMetric.rawValue, point.value(for: chartMetric))
                        )
                    }
                    .frame(height: 220)
                } else {
                    Text("Недостаточно данных для графика.")
                        .foregroundStyle(.secondary)
                }
            }

            Section("История") {
                ForEach(stat.points.reversed()) { point in
                    DisclosureGroup {
                        ForEach(point.setSnapshots) { set in
                            ExerciseSetSnapshotRow(set: set)
                        }
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(point.date.workoutDateText)
                                .font(.headline)

                            HStack(spacing: 12) {
                                Label("\(point.volume.volumeText) кг", systemImage: "scalemass")
                                Label("\(point.bestWeight.weightText) кг", systemImage: "dumbbell")
                                Label("\(point.bestReps) повт.", systemImage: "repeat")
                                if point.estimatedOneRepMax > 0 {
                                    Label("\(point.estimatedOneRepMax.volumeText) кг 1ПМ", systemImage: "chart.line.uptrend.xyaxis")
                                }
                            }
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
        }
        .navigationTitle(stat.name)
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct ExerciseSetSnapshotRow: View {
    let set: ExerciseSetSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: set.isWarmup ? "flame.fill" : "circle")
                    .foregroundStyle(set.isWarmup ? .orange : .secondary)

                Text("Подход \(set.order + 1)")

                if set.isWarmup {
                    Text("разминка")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }

                Spacer()
            }

            LabeledContent("План", value: set.plannedText)
            LabeledContent("Факт", value: set.actualText)
            LabeledContent("Отклонение", value: set.deltaText)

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
        .font(.subheadline)
        .padding(.vertical, 6)
    }
}
