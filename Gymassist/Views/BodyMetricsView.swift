import Charts
import Foundation
import SwiftData
import SwiftUI

struct BodyMetricsView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \BodyMetric.date, order: .reverse) private var metrics: [BodyMetric]
    @State private var editorMode: BodyMetricEditorMode?

    private var weightPoints: [BodyWeightPoint] {
        metrics.compactMap { metric in
            guard let bodyWeight = metric.bodyWeight else { return nil }
            return BodyWeightPoint(date: metric.date, bodyWeight: bodyWeight)
        }
        .sorted { $0.date < $1.date }
    }

    private var latestWeightMetric: BodyMetric? {
        metrics.first { $0.bodyWeight != nil }
    }

    private var previousWeightMetric: BodyMetric? {
        metrics.filter { $0.bodyWeight != nil }.dropFirst().first
    }

    private var monthAgoWeightMetric: BodyMetric? {
        guard let latestWeightMetric else { return nil }
        let targetDate = Calendar.current.date(byAdding: .day, value: -30, to: latestWeightMetric.date) ?? latestWeightMetric.date
        return metrics
            .filter { $0.bodyWeight != nil && $0.date <= targetDate }
            .max { $0.date < $1.date }
    }

    var body: some View {
        List {
            if metrics.isEmpty {
                ContentUnavailableView("Пока нет замеров", systemImage: "figure.strengthtraining.traditional")
                    .listRowSeparator(.hidden)
            } else {
                Section("Последний замер") {
                    BodyMetricSummaryView(
                        latestWeightMetric: latestWeightMetric,
                        previousWeightMetric: previousWeightMetric,
                        monthAgoWeightMetric: monthAgoWeightMetric
                    )
                }

                Section("Вес") {
                    if weightPoints.count > 1 {
                        Chart(weightPoints) { point in
                            LineMark(
                                x: .value("Дата", point.date),
                                y: .value("Вес", point.bodyWeight)
                            )
                            PointMark(
                                x: .value("Дата", point.date),
                                y: .value("Вес", point.bodyWeight)
                            )
                        }
                        .frame(height: 220)
                    } else {
                        Text("Добавьте хотя бы два замера веса, чтобы увидеть график.")
                            .foregroundStyle(.secondary)
                    }
                }

                Section("История") {
                    ForEach(metrics) { metric in
                        Button {
                            editorMode = .edit(metric)
                        } label: {
                            BodyMetricRow(metric: metric)
                        }
                        .buttonStyle(.plain)
                    }
                    .onDelete(perform: deleteMetrics)
                }
            }
        }
        .navigationTitle("Замеры")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    editorMode = .create
                } label: {
                    Label("Добавить замер", systemImage: "plus")
                }
            }
        }
        .sheet(item: $editorMode) { mode in
            BodyMetricEditorView(mode: mode) { draft in
                save(draft, mode: mode)
            }
        }
    }

    private func save(_ draft: BodyMetricDraft, mode: BodyMetricEditorMode) {
        switch mode {
        case .create:
            let metric = BodyMetric(
                date: draft.date,
                bodyWeight: draft.bodyWeight,
                waist: draft.waist,
                chest: draft.chest,
                hips: draft.hips,
                notes: draft.notes.trimmingCharacters(in: .whitespacesAndNewlines)
            )
            modelContext.insert(metric)

        case let .edit(metric):
            metric.date = draft.date
            metric.bodyWeight = draft.bodyWeight
            metric.waist = draft.waist
            metric.chest = draft.chest
            metric.hips = draft.hips
            metric.notes = draft.notes.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        try? modelContext.save()
    }

    private func deleteMetrics(at offsets: IndexSet) {
        for offset in offsets {
            modelContext.delete(metrics[offset])
        }

        try? modelContext.save()
    }
}

private enum BodyMetricEditorMode: Identifiable {
    case create
    case edit(BodyMetric)

    var id: String {
        switch self {
        case .create:
            return "create"
        case let .edit(metric):
            return metric.id.uuidString
        }
    }

    var title: String {
        switch self {
        case .create:
            return "Новый замер"
        case .edit:
            return "Редактировать замер"
        }
    }
}

private struct BodyMetricDraft {
    var date: Date
    var bodyWeightText: String
    var waistText: String
    var chestText: String
    var hipsText: String
    var notes: String

    init() {
        date = .now
        bodyWeightText = ""
        waistText = ""
        chestText = ""
        hipsText = ""
        notes = ""
    }

    init(mode: BodyMetricEditorMode) {
        switch mode {
        case .create:
            self.init()
        case let .edit(metric):
            date = metric.date
            bodyWeightText = metric.bodyWeight.map { $0.measurementText } ?? ""
            waistText = metric.waist.map { $0.measurementText } ?? ""
            chestText = metric.chest.map { $0.measurementText } ?? ""
            hipsText = metric.hips.map { $0.measurementText } ?? ""
            notes = metric.notes
        }
    }

    var bodyWeight: Double? { Self.number(from: bodyWeightText) }
    var waist: Double? { Self.number(from: waistText) }
    var chest: Double? { Self.number(from: chestText) }
    var hips: Double? { Self.number(from: hipsText) }

    var canSave: Bool {
        bodyWeight != nil || waist != nil || chest != nil || hips != nil
    }

    private static func number(from text: String) -> Double? {
        let normalized = text
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: ".")

        guard !normalized.isEmpty else { return nil }
        return Double(normalized)
    }
}

private struct BodyMetricEditorView: View {
    @Environment(\.dismiss) private var dismiss
    let mode: BodyMetricEditorMode
    let onSave: (BodyMetricDraft) -> Void
    @State private var draft: BodyMetricDraft

    init(mode: BodyMetricEditorMode, onSave: @escaping (BodyMetricDraft) -> Void) {
        self.mode = mode
        self.onSave = onSave
        _draft = State(initialValue: BodyMetricDraft(mode: mode))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Основное") {
                    DatePicker("Дата", selection: $draft.date, displayedComponents: [.date])

                    TextField("Вес, кг", text: $draft.bodyWeightText)
                        .keyboardType(.decimalPad)
                }

                Section("Окружности, см") {
                    TextField("Талия", text: $draft.waistText)
                        .keyboardType(.decimalPad)
                    TextField("Грудь", text: $draft.chestText)
                        .keyboardType(.decimalPad)
                    TextField("Бёдра", text: $draft.hipsText)
                        .keyboardType(.decimalPad)
                }

                Section("Заметки") {
                    TextField("Например: утро, после отдыха", text: $draft.notes, axis: .vertical)
                        .lineLimit(3...6)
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

private struct BodyMetricSummaryView: View {
    let latestWeightMetric: BodyMetric?
    let previousWeightMetric: BodyMetric?
    let monthAgoWeightMetric: BodyMetric?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let latestWeightMetric, let bodyWeight = latestWeightMetric.bodyWeight {
                LabeledContent("Вес", value: "\(bodyWeight.measurementText) кг")
                LabeledContent("Дата", value: latestWeightMetric.date.compactDateText)

                if let previousText = deltaText(from: previousWeightMetric, to: latestWeightMetric) {
                    LabeledContent("К прошлому", value: previousText)
                }

                if let monthText = deltaText(from: monthAgoWeightMetric, to: latestWeightMetric) {
                    LabeledContent("Примерно за месяц", value: monthText)
                }
            } else {
                Text("Добавьте вес в замер, чтобы видеть динамику.")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func deltaText(from oldMetric: BodyMetric?, to newMetric: BodyMetric) -> String? {
        guard let oldWeight = oldMetric?.bodyWeight, let newWeight = newMetric.bodyWeight else { return nil }
        let delta = newWeight - oldWeight

        if delta == 0 {
            return "без изменений"
        }

        let sign = delta > 0 ? "+" : ""
        return "\(sign)\(delta.measurementText) кг"
    }
}

private struct BodyMetricRow: View {
    let metric: BodyMetric

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(metric.date.workoutDateText)
                    .font(.headline)

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }

            VStack(alignment: .leading, spacing: 8) {
                if let bodyWeight = metric.bodyWeight {
                    Label("\(bodyWeight.measurementText) кг", systemImage: "scalemass")
                }

                if let waist = metric.waist {
                    Label("Талия \(waist.measurementText) см", systemImage: "ruler")
                }

                if let chest = metric.chest {
                    Label("Грудь \(chest.measurementText) см", systemImage: "ruler")
                }

                if let hips = metric.hips {
                    Label("Бёдра \(hips.measurementText) см", systemImage: "ruler")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)

            if !metric.notes.isEmpty {
                Text(metric.notes)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}

private struct BodyWeightPoint: Identifiable {
    let id = UUID()
    let date: Date
    let bodyWeight: Double
}
