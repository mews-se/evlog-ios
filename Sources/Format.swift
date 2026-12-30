import Foundation
import SwiftUI

// teslamate serves metric; the choice only changes what the numbers say on screen
enum Units {
    static let kmPerMile = 1.609344
    static let psiPerBar = 14.5037738

    // speed, altitude, consumption and tyre pressure go with the distance:
    // the countries that drive in miles read their tyres in psi
    static var miles: Bool {
        (UserDefaults.standard.string(forKey: Pref.distanceUnit.key) ?? Pref.distanceUnit.value) == "mi"
    }

    static func pressure(_ bar: Double) -> Double {
        miles ? bar * psiPerBar : bar
    }

    static var fahrenheit: Bool {
        (UserDefaults.standard.string(forKey: Pref.temperatureUnit.key) ?? Pref.temperatureUnit.value) == "F"
    }

    static var speedSuffix: String { miles ? "mph" : "km/h" }

    static func distance(_ km: Double) -> Double {
        miles ? km / kmPerMile : km
    }

    static func temperature(_ celsius: Double) -> Double {
        fahrenheit ? celsius * 9 / 5 + 32 : celsius
    }

    static func altitude(_ metres: Double) -> Double {
        miles ? metres * 3.28084 : metres
    }
}

// TeslaMate stores costs as bare numbers the owner typed in, so the currency is only a
// label. The region picks it, like the units, and the setting can override
enum Currency {
    static var code: String {
        UserDefaults.standard.string(forKey: Pref.currency.key) ?? Pref.currency.value
    }

    // the common currencies by their english names, the saved one kept even if it is not among them
    static var choices: [(code: String, name: String)] {
        var codes = Locale.commonISOCurrencyCodes
        if !codes.contains(code) { codes.append(code) }
        return codes
            .map { (code: $0, name: Locale.app.localizedString(forCurrencyCode: $0) ?? $0) }
            .sorted { $0.name < $1.name }
    }
}

enum Fmt {
    static func distance(_ value: Double?, decimals: Int = 1) -> String {
        guard let value else { return "–" }
        return Units.distance(value).formatted(.number.precision(.fractionLength(decimals)))
            + (Units.miles ? " mi" : " km")
    }

    static func speed(_ kmh: Double?) -> String {
        guard let kmh else { return "–" }
        return "\(Int(Units.distance(kmh).rounded())) " + Units.speedSuffix
    }

    static func speedPair(_ max: Double?, _ avg: Double?) -> String {
        "\(Int(Units.distance(max ?? 0).rounded())) / \(Int(Units.distance(avg ?? 0).rounded())) " + Units.speedSuffix
    }

    static func kwh(_ value: Double?) -> String {
        guard let value else { return "–" }
        return value.formatted(.number.precision(.fractionLength(1))) + " kWh"
    }

    // regen is under 1 kWh on nine drives in ten, where one decimal of kWh hides more than it shows
    static func energy(_ kwh: Double?) -> String {
        guard let kwh else { return "–" }
        if abs(kwh) < 1 {
            return (kwh * 1000).formatted(.number.precision(.fractionLength(0))) + " Wh"
        }
        return kwh.formatted(.number.precision(.fractionLength(1))) + " kWh"
    }

    static func cost(_ value: Double?, decimals: Int = 0) -> String {
        guard let value else { return "–" }
        return value.formatted(.currency(code: Currency.code).precision(.fractionLength(decimals)).locale(.app))
    }

    static func altitude(_ metres: Double?) -> String {
        guard let metres else { return "–" }
        return "\(Int(Units.altitude(metres).rounded())) " + (Units.miles ? "ft" : "m")
    }

    static func temp(_ value: Double?) -> String {
        guard let value else { return "–" }
        return degrees(value) + "°"
    }

    // adding zero turns the -0 that -0.4 rounds to into a plain 0
    private static func degrees(_ celsius: Double) -> String {
        (Units.temperature(celsius).rounded() + 0).formatted(.number.precision(.fractionLength(0)))
    }

    // "21°" when the modules agree, "18–21°" when they do not. below zero the dash
    // needs air around it to not read as another minus
    static func tempSpan(_ pack: PackTemp) -> String {
        let top = temp(pack.high)
        guard temp(pack.low) != top else { return top }
        let low = degrees(pack.low)
        return low + (low.hasPrefix("-") ? " – " : "–") + top
    }

    // TPMS reports in steps of 0.1 bar, which is about 1.5 psi
    static func pressure(_ bar: Double?) -> String {
        guard let bar else { return "–" }
        return Units.pressure(bar).formatted(.number.precision(.fractionLength(Units.miles ? 0 : 1)))
            + (Units.miles ? " psi" : " bar")
    }

    // "2.9 bar" when the four agree, "2.8–2.9 bar" when they do not
    static func pressureSpan(_ bars: [Double]?) -> String {
        guard let bars, let low = bars.min(), let high = bars.max() else { return "–" }
        let top = pressure(high)
        guard pressure(low) != top else { return top }
        return Units.pressure(low).formatted(.number.precision(.fractionLength(Units.miles ? 0 : 1))) + "–" + top
    }

    static func kw(_ value: Double?) -> String {
        guard let value else { return "–" }
        let decimals = value < 10 ? 1 : 0
        return value.formatted(.number.precision(.fractionLength(decimals))) + " kW"
    }

    static func consumption(_ whPerKm: Double?) -> String {
        guard let whPerKm else { return "–" }
        let value = Units.miles ? whPerKm * Units.kmPerMile : whPerKm
        return value.formatted(.number.precision(.fractionLength(0)))
            + (Units.miles ? " Wh/mi" : " Wh/km")
    }

    // takes a 0-1 ratio, unlike pct which takes the percentage itself
    static func ratio(_ fraction: Double?) -> String {
        guard let fraction else { return "–" }
        return (fraction * 100).formatted(.number.precision(.fractionLength(0))) + " %"
    }

    static func number(_ value: Double?, decimals: Int = 2) -> String {
        guard let value else { return "–" }
        return value.formatted(.number.precision(.fractionLength(decimals)))
    }

    static func pct(_ value: Double?, decimals: Int = 1) -> String {
        guard let value else { return "–" }
        return value.formatted(.number.precision(.fractionLength(decimals))) + " %"
    }

    static func duration(_ minutes: Double?) -> String {
        guard let minutes else { return "–" }
        let m = Int(minutes)
        return m < 60 ? "\(m) min" : "\(m / 60) h \(m % 60) min"
    }

    static func time(_ date: Date?) -> String {
        guard let date else { return "–" }
        return date.formatted(.dateTime.hour().minute())
    }

    static func day(_ date: Date?) -> String {
        guard let date else { return "–" }
        if Calendar.current.isDateInToday(date) { return String(localized: "Today") }
        if Calendar.current.isDateInYesterday(date) { return String(localized: "Yesterday") }
        // the year only when it is not this one - a list going back far enough would
        // otherwise show two Decembers with nothing to tell them apart
        let s = Calendar.current.isDate(date, equalTo: .now, toGranularity: .year)
            ? date.formatted(.dateTime.weekday(.wide).day().month().locale(.app))
            : date.formatted(.dateTime.weekday(.wide).day().month().year().locale(.app))
        // first letter only - .capitalized would capitalise the month mid-phrase too
        return s.prefix(1).uppercased() + s.dropFirst()
    }

    // "12 → 80 %", nil when the levels are missing so list rows can skip the label
    static func battery(_ details: DriveBattery?) -> String? {
        guard let start = details?.startBatteryLevel, let end = details?.endBatteryLevel else { return nil }
        return "\(start) → \(end) %"
    }

    static func date(_ date: Date?) -> String {
        guard let date else { return "–" }
        return date.formatted(.dateTime.year().month().day().locale(.app))
    }

    // the year only when it is not this one
    static func shortDate(_ date: Date) -> String {
        if Calendar.current.isDate(date, equalTo: .now, toGranularity: .year) {
            return date.formatted(.dateTime.day().month().locale(.app))
        }
        return self.date(date)
    }

    static func since(_ date: Date?) -> String {
        guard let date else { return "–" }
        if Calendar.current.isDateInToday(date) { return time(date) }
        return date.formatted(.dateTime.day().month().hour().minute().locale(.app))
    }
}

enum CarState {
    static func label(_ state: String?, charging: String?) -> (text: String, color: Color, icon: String) {
        // teslamateapi lowercases the charging state on its way through
        if charging?.lowercased() == "charging" { return (String(localized: "Charging"), .green, "bolt.fill") }
        switch state {
        case "driving": return (String(localized: "Driving"), .blue, "steeringwheel")
        case "charging": return (String(localized: "Charging"), .green, "bolt.fill")
        case "online": return (String(localized: "Online"), .primary, "car.fill")
        case "asleep": return (String(localized: "Asleep"), .secondary, "moon.zzz.fill")
        case "suspended": return (String(localized: "Falling asleep"), .secondary, "moon.fill")
        // newer cars report offline whenever they sleep, so from the outside it is the same
        // rest as asleep and wears the same moon. the word stays TeslaMate's
        case "offline": return (String(localized: "Offline"), .secondary, "moon.zzz.fill")
        case "updating": return (String(localized: "Updating"), .purple, "arrow.down.circle.fill")
        default: return (state ?? String(localized: "Unknown"), .secondary, "questionmark.circle")
        }
    }

    // TeslaMate's scale: 100 % is rated consumption, higher is better
    static func efficiencyColor(_ percent: Double?) -> Color {
        guard let percent else { return .secondary }
        // round as the display does, otherwise a printed "90 %" comes out yellow
        let shown = percent.rounded()
        if shown >= 90 { return .green }
        if shown >= 71 { return .yellow }
        return .red
    }

    static func batteryColor(_ level: Int?) -> Color {
        guard let level else { return .gray }
        if level <= 15 { return .red }
        if level <= 30 { return .orange }
        return .green
    }
}
