import Charts
import SwiftUI

struct TyreDay: Identifiable {
    let day: Date
    // bar: front left, front right, rear left, rear right
    let bar: [Double]

    var id: Date { day }
}

struct TyrePressureView: View {
    let carID: Int

    @AppStorage(Pref.grafana.key) private var grafanaURL = Pref.grafana.value
    @State private var days: [TyreDay] = []
    @State private var loaded = false
    @State private var failure: String?
    @State private var range: Span = .year

    enum Span: CaseIterable, Identifiable {
        case quarter, year, all

        var id: Self { self }

        var title: String {
            switch self {
            case .quarter: String(localized: "3 months")
            case .year: String(localized: "Year")
            case .all: String(localized: "All")
            }
        }

        var days: Int? {
            switch self {
            case .quarter: 92
            case .year: 366
            case .all: nil
            }
        }
    }

    static let wheels: [(name: String, color: Color)] = [
        (String(localized: "Front left"), .blue),
        (String(localized: "Front right"), .orange),
        (String(localized: "Rear left"), .green),
        (String(localized: "Rear right"), .pink),
    ]

    struct Drift {
        let wheel: Int
        let days: Int
        let gap: Double
    }

    // the weather moves all four together, a tyre losing air falls behind the
    // other three: 0.2 bar under the middle one of them on three of the last
    // seven days. the middle one, since their mean rises with one overfilled tyre
    static func drift(in days: [TyreDay]) -> Drift? {
        let recent = days.suffix(7)
        var found: Drift?
        for wheel in 0..<4 {
            let gaps = recent.map { day in
                let others = day.bar.indices.filter { $0 != wheel }.map { day.bar[$0] }.sorted()
                return others[1] - day.bar[wheel]
            }
            let low = gaps.filter { $0 >= 0.199 }
            guard low.count >= 3 else { continue }
            let drift = Drift(wheel: wheel, days: low.count, gap: low.reduce(0, +) / Double(low.count))
            if let current = found, (current.days, current.gap) >= (drift.days, drift.gap) { continue }
            found = drift
        }
        return found
    }

    // a week's average per tyre: the medians step by 0.1 bar and flip between two
    // steps from one day to the next, which drawn as they are bury the shape
    static func smoothed(_ days: [TyreDay]) -> [TyreDay] {
        days.indices.map { i in
            let week = days[max(0, i - 6)...i]
            let bar = (0..<4).map { wheel in week.reduce(0) { $0 + $1.bar[wheel] } / Double(week.count) }
            return TyreDay(day: days[i].day, bar: bar)
        }
    }

    private var shown: [TyreDay] {
        let smooth = Self.smoothed(days)
        guard let span = range.days, let last = days.last?.day,
              let start = Calendar.current.date(byAdding: .day, value: -span, to: last) else { return smooth }
        return smooth.filter { $0.day >= start }
    }

    var body: some View {
        List {
            if days.isEmpty {
                if let failure {
                    ContentUnavailableView(failure, systemImage: "tirepressure")
                } else if loaded {
                    ContentUnavailableView("No tyre pressures yet", systemImage: "tirepressure")
                } else {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                }
            } else if let latest = days.last {
                Section {
                    Grid(horizontalSpacing: 12, verticalSpacing: 14) {
                        GridRow {
                            wheel(0, of: latest)
                            wheel(1, of: latest)
                        }
                        GridRow {
                            wheel(2, of: latest)
                            wheel(3, of: latest)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    note
                } footer: {
                    Text(verbatim: String(localized: "The median of each tyre on \(Fmt.date(latest.day)), the last day with readings."))
                }

                Section {
                    Picker("Range", selection: $range) {
                        ForEach(Span.allCases) { Text(verbatim: $0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    chart
                        .frame(height: 240)
                        .padding(.vertical, 8)
                } footer: {
                    Text(verbatim: Units.miles
                        ? String(localized: "Each line is a tyre's daily median pressure, averaged over seven days with readings. Pressure follows the outside temperature, so the four rise and fall together and their lines lie close. The note above warns when one tyre's daily median sits 3 psi below the other three on three of the last seven such days.")
                        : String(localized: "Each line is a tyre's daily median pressure, averaged over seven days with readings. Pressure follows the outside temperature, so the four rise and fall together and their lines lie close. The note above warns when one tyre's daily median sits 0.2 bar below the other three on three of the last seven such days."))
                }
            }
        }
        .navigationTitle("Tyre pressure")
        .navigationBarTitleDisplayMode(.inline)
        .appBackButton()
        .task {
            do {
                days = try await GrafanaClient(baseURL: grafanaURL).tyreDays(carID: carID)
            } catch {
                failure = error.localizedDescription
            }
            loaded = true
        }
    }

    private func wheel(_ index: Int, of day: TyreDay) -> some View {
        VStack(spacing: 2) {
            Text(verbatim: Self.wheels[index].name)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(verbatim: Fmt.pressure(day.bar[index]))
                .font(.title3.weight(.semibold).monospacedDigit())
                .foregroundStyle(Self.wheels[index].color)
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private var note: some View {
        if let drift = Self.drift(in: days) {
            Label {
                Text(verbatim: String(localized: "\(Self.wheels[drift.wheel].name) has been \(Fmt.pressure(drift.gap)) below the other three on \(drift.days) of the last 7 days with readings."))
            } icon: {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
            }
            .font(.subheadline)
        } else {
            Label {
                Text("None of the four has fallen behind the other three over the last 7 days with readings.")
            } icon: {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            }
            .font(.subheadline)
        }
    }

    private var chart: some View {
        Chart {
            ForEach(Self.wheels.indices, id: \.self) { wheel in
                ForEach(shown) { day in
                    LineMark(
                        x: .value("Day" as String, day.day),
                        y: .value("Pressure" as String, Units.pressure(day.bar[wheel])),
                        series: .value("Tyre" as String, Self.wheels[wheel].name)
                    )
                    .foregroundStyle(by: .value("Tyre" as String, Self.wheels[wheel].name))
                    .interpolationMethod(.monotone)
                    .lineStyle(StrokeStyle(lineWidth: 1.5))
                }
            }
        }
        .chartForegroundStyleScale(domain: Self.wheels.map(\.name), range: Self.wheels.map(\.color))
        .chartYScale(domain: .automatic(includesZero: false))
        .chartYAxisLabel(alignment: .trailing) {
            Text(verbatim: Units.miles ? "psi" : "bar")
        }
        .chartLegend(position: .bottom, spacing: 8)
    }
}
