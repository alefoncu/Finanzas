import Foundation

/// Part of the day, used only for a very light visual tint.
enum TimeOfDay: Equatable {
    case morning, afternoon, evening, night

    static func current(_ date: Date = Date(), calendar: Calendar = .current) -> TimeOfDay {
        from(hour: calendar.component(.hour, from: date))
    }

    static func from(hour: Int) -> TimeOfDay {
        switch hour {
        case 6..<12: return .morning
        case 12..<18: return .afternoon
        case 18..<22: return .evening
        default: return .night
        }
    }

    /// Opacity of the tint; capped so it can never affect legibility.
    var tintStrength: Double {
        switch self {
        case .morning: return 0.05
        case .afternoon: return 0.03
        case .evening: return 0.05
        case .night: return 0.06
        }
    }
}
