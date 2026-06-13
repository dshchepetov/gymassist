import AudioToolbox
import Foundation
import UIKit
import UserNotifications

@MainActor
final class RestNotificationService {
    static let shared = RestNotificationService()

    private static let restNotificationID = "gymassist.rest.finished"
    private static let scheduledWorkoutNotificationPrefix = "gymassist.scheduled-workout."
    private let center = UNUserNotificationCenter.current()

    private init() {}

    func requestAuthorizationIfNeeded() async {
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .notDetermined else { return }

        _ = try? await center.requestAuthorization(options: [.alert, .sound, .badge])
    }

    func scheduleRestFinished(after seconds: Int, exerciseName: String) {
        guard seconds > 0 else { return }

        center.removePendingNotificationRequests(withIdentifiers: [Self.restNotificationID])

        let content = UNMutableNotificationContent()
        content.title = "Отдых закончен"
        content.body = "Пора к следующему подходу: \(exerciseName)"
        content.sound = .default

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: TimeInterval(seconds), repeats: false)
        let request = UNNotificationRequest(
            identifier: Self.restNotificationID,
            content: content,
            trigger: trigger
        )

        center.add(request)
    }

    func cancelRestNotification() {
        center.removePendingNotificationRequests(withIdentifiers: [Self.restNotificationID])
    }

    func scheduleScheduledWorkoutReminder(
        for scheduledWorkout: ScheduledWorkout,
        leadMinutes: Int
    ) {
        cancelScheduledWorkoutReminder(for: scheduledWorkout)

        guard !scheduledWorkout.isCompleted else { return }

        let leadSeconds = max(0, leadMinutes) * 60
        let reminderDate = scheduledWorkout.scheduledAt.addingTimeInterval(-TimeInterval(leadSeconds))
        let fireDate = reminderDate > .now ? reminderDate : scheduledWorkout.scheduledAt
        guard fireDate > .now else { return }

        let content = UNMutableNotificationContent()
        content.title = "Запланирована тренировка"
        content.body = scheduledWorkout.title
        content.sound = .default

        let dateComponents = Calendar.current.dateComponents(
            [.year, .month, .day, .hour, .minute],
            from: fireDate
        )
        let trigger = UNCalendarNotificationTrigger(dateMatching: dateComponents, repeats: false)
        let request = UNNotificationRequest(
            identifier: scheduledWorkoutNotificationID(for: scheduledWorkout.id),
            content: content,
            trigger: trigger
        )

        center.add(request)
    }

    func cancelScheduledWorkoutReminder(for scheduledWorkout: ScheduledWorkout) {
        center.removePendingNotificationRequests(withIdentifiers: [
            scheduledWorkoutNotificationID(for: scheduledWorkout.id)
        ])
    }

    private func scheduledWorkoutNotificationID(for id: UUID) -> String {
        "\(Self.scheduledWorkoutNotificationPrefix)\(id.uuidString)"
    }

    func playCompletionFeedback(soundEnabled: Bool, hapticsEnabled: Bool) {
        if hapticsEnabled {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }

        if soundEnabled {
            AudioServicesPlaySystemSound(1005)
        }
    }
}
