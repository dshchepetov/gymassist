import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @AppStorage("timerSoundEnabled") private var soundEnabled = true
    @AppStorage("timerHapticsEnabled") private var hapticsEnabled = true
    @AppStorage("scheduledWorkoutRemindersEnabled") private var scheduledWorkoutRemindersEnabled = true
    @AppStorage("scheduledWorkoutReminderLeadMinutes") private var scheduledWorkoutReminderLeadMinutes = 30
    @Query(sort: \WorkoutTemplate.createdAt, order: .reverse) private var templates: [WorkoutTemplate]
    @Query(sort: \WorkoutSession.startedAt, order: .reverse) private var sessions: [WorkoutSession]
    @Query(sort: \BodyMetric.date, order: .reverse) private var bodyMetrics: [BodyMetric]
    @Query(sort: \ScheduledWorkout.scheduledAt, order: .reverse) private var scheduledWorkouts: [ScheduledWorkout]
    @Query(sort: \ExerciseGoal.createdAt, order: .reverse) private var exerciseGoals: [ExerciseGoal]
    @State private var csvExportURL: URL?
    @State private var bodyMetricsCSVExportURL: URL?
    @State private var scheduledWorkoutsCSVExportURL: URL?
    @State private var exerciseGoalsCSVExportURL: URL?
    @State private var jsonBackupURL: URL?
    @State private var exportError: String?
    @State private var importMessage: String?
    @State private var isImportingJSONBackup = false

    var body: some View {
        Form {
            Section("Таймер отдыха") {
                Toggle("Звук по окончании", isOn: $soundEnabled)
                Toggle("Вибрация по окончании", isOn: $hapticsEnabled)

                Button {
                    Task {
                        await RestNotificationService.shared.requestAuthorizationIfNeeded()
                    }
                } label: {
                    Label("Разрешить уведомления", systemImage: "bell.badge")
                }
            }

            Section("План тренировок") {
                Toggle("Напоминания", isOn: $scheduledWorkoutRemindersEnabled)
                    .onChange(of: scheduledWorkoutRemindersEnabled) { _, isEnabled in
                        syncScheduledWorkoutReminders(isEnabled: isEnabled)
                    }

                Stepper(
                    "За \(scheduledWorkoutReminderLeadMinutes) мин",
                    value: $scheduledWorkoutReminderLeadMinutes,
                    in: 0...180,
                    step: 5
                )
                .disabled(!scheduledWorkoutRemindersEnabled)
                .onChange(of: scheduledWorkoutReminderLeadMinutes) { _, _ in
                    syncScheduledWorkoutReminders(isEnabled: scheduledWorkoutRemindersEnabled)
                }
            }

            Section("Данные") {
                LabeledContent("Хранение", value: "на устройстве")
                LabeledContent("Единицы", value: "кг")

                Button {
                    exportCSV()
                } label: {
                    Label("Подготовить CSV", systemImage: "doc.badge.arrow.up")
                }
                .disabled(sessions.isEmpty)

                if let csvExportURL {
                    ShareLink(item: csvExportURL) {
                        Label("Поделиться CSV", systemImage: "square.and.arrow.up")
                    }
                }

                Button {
                    exportBodyMetricsCSV()
                } label: {
                    Label("Подготовить CSV замеров", systemImage: "figure.strengthtraining.traditional")
                }
                .disabled(bodyMetrics.isEmpty)

                if let bodyMetricsCSVExportURL {
                    ShareLink(item: bodyMetricsCSVExportURL) {
                        Label("Поделиться CSV замеров", systemImage: "square.and.arrow.up")
                    }
                }

                Button {
                    exportScheduledWorkoutsCSV()
                } label: {
                    Label("Подготовить CSV плана", systemImage: "calendar.badge.clock")
                }
                .disabled(scheduledWorkouts.isEmpty)

                if let scheduledWorkoutsCSVExportURL {
                    ShareLink(item: scheduledWorkoutsCSVExportURL) {
                        Label("Поделиться CSV плана", systemImage: "square.and.arrow.up")
                    }
                }

                Button {
                    exportExerciseGoalsCSV()
                } label: {
                    Label("Подготовить CSV целей", systemImage: "target")
                }
                .disabled(exerciseGoals.isEmpty)

                if let exerciseGoalsCSVExportURL {
                    ShareLink(item: exerciseGoalsCSVExportURL) {
                        Label("Поделиться CSV целей", systemImage: "square.and.arrow.up")
                    }
                }

                Button {
                    exportJSONBackup()
                } label: {
                    Label("Подготовить JSON-копию", systemImage: "externaldrive.badge.plus")
                }
                .disabled(
                    templates.isEmpty &&
                    sessions.isEmpty &&
                    bodyMetrics.isEmpty &&
                    scheduledWorkouts.isEmpty &&
                    exerciseGoals.isEmpty
                )

                if let jsonBackupURL {
                    ShareLink(item: jsonBackupURL) {
                        Label("Поделиться JSON-копией", systemImage: "square.and.arrow.up")
                    }
                }

                Button {
                    isImportingJSONBackup = true
                } label: {
                    Label("Импортировать JSON-копию", systemImage: "tray.and.arrow.down")
                }

                if let importMessage {
                    Text(importMessage)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                if let exportError {
                    Text(exportError)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            }
        }
        .navigationTitle("Настройки")
        .fileImporter(
            isPresented: $isImportingJSONBackup,
            allowedContentTypes: [.json],
            allowsMultipleSelection: false
        ) { result in
            importJSONBackup(result)
        }
    }

    private func exportCSV() {
        do {
            csvExportURL = try WorkoutCSVExporter.writeCSV(for: sessions)
            exportError = nil
        } catch {
            csvExportURL = nil
            exportError = error.localizedDescription
        }
    }

    private func exportBodyMetricsCSV() {
        do {
            bodyMetricsCSVExportURL = try AppDataCSVExporter.writeBodyMetricsCSV(for: bodyMetrics)
            exportError = nil
        } catch {
            bodyMetricsCSVExportURL = nil
            exportError = error.localizedDescription
        }
    }

    private func exportScheduledWorkoutsCSV() {
        do {
            scheduledWorkoutsCSVExportURL = try AppDataCSVExporter.writeScheduledWorkoutsCSV(for: scheduledWorkouts)
            exportError = nil
        } catch {
            scheduledWorkoutsCSVExportURL = nil
            exportError = error.localizedDescription
        }
    }

    private func exportExerciseGoalsCSV() {
        do {
            exerciseGoalsCSVExportURL = try AppDataCSVExporter.writeExerciseGoalsCSV(for: exerciseGoals)
            exportError = nil
        } catch {
            exerciseGoalsCSVExportURL = nil
            exportError = error.localizedDescription
        }
    }

    private func exportJSONBackup() {
        do {
            jsonBackupURL = try WorkoutJSONBackupExporter.writeBackup(
                templates: templates,
                sessions: sessions,
                bodyMetrics: bodyMetrics,
                scheduledWorkouts: scheduledWorkouts,
                exerciseGoals: exerciseGoals
            )
            exportError = nil
        } catch {
            jsonBackupURL = nil
            exportError = error.localizedDescription
        }
    }

    private func importJSONBackup(_ result: Result<[URL], Error>) {
        do {
            guard let url = try result.get().first else { return }
            let summary = try WorkoutJSONBackupExporter.importBackup(
                from: url,
                into: modelContext,
                existingTemplates: templates,
                existingSessions: sessions,
                existingBodyMetrics: bodyMetrics,
                existingScheduledWorkouts: scheduledWorkouts,
                existingExerciseGoals: exerciseGoals
            )
            importMessage = summary.message
            exportError = nil
        } catch {
            importMessage = nil
            exportError = error.localizedDescription
        }
    }

    private func syncScheduledWorkoutReminders(isEnabled: Bool) {
        Task { @MainActor in
            if isEnabled {
                await RestNotificationService.shared.requestAuthorizationIfNeeded()
            }

            for scheduledWorkout in scheduledWorkouts where !scheduledWorkout.isCompleted {
                if isEnabled {
                    RestNotificationService.shared.scheduleScheduledWorkoutReminder(
                        for: scheduledWorkout,
                        leadMinutes: scheduledWorkoutReminderLeadMinutes
                    )
                } else {
                    RestNotificationService.shared.cancelScheduledWorkoutReminder(for: scheduledWorkout)
                }
            }
        }
    }
}
