import Foundation

extension Double {
    var weightText: String {
        if rounded(.towardZero) == self {
            return "\(Int(self))"
        }
        return formatted(.number.precision(.fractionLength(1)))
    }

    var volumeText: String {
        if rounded(.towardZero) == self {
            return "\(Int(self))"
        }
        return formatted(.number.precision(.fractionLength(0...1)))
    }

    var measurementText: String {
        if rounded(.towardZero) == self {
            return "\(Int(self))"
        }
        return formatted(.number.precision(.fractionLength(0...1)))
    }
}

extension Int {
    var restText: String {
        if self <= 0 {
            return "без отдыха"
        }

        let minutes = self / 60
        let seconds = self % 60

        switch (minutes, seconds) {
        case (0, let seconds):
            return "\(seconds) сек"
        case (let minutes, 0):
            return "\(minutes) мин"
        default:
            return "\(minutes) мин \(seconds) сек"
        }
    }

    var timerText: String {
        let minutes = max(0, self) / 60
        let seconds = max(0, self) % 60
        return "\(minutes):\(String(format: "%02d", seconds))"
    }
}

extension TimeInterval {
    var durationText: String {
        let totalSeconds = Int(self)
        let hours = totalSeconds / 3600
        let minutes = (totalSeconds % 3600) / 60

        if hours > 0 {
            return "\(hours) ч \(minutes) мин"
        }
        return "\(max(1, minutes)) мин"
    }
}

extension Date {
    var workoutDateText: String {
        formatted(date: .abbreviated, time: .shortened)
    }

    var compactDateText: String {
        formatted(date: .numeric, time: .omitted)
    }
}
