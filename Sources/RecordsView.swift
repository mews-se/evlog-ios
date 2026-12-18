import SwiftUI

// the records are the ones in the Records table of jheredianet's Usage Stats
// dashboard, for all time or one year at a time
struct RecordsView: View {
    let drives: [Drive]
    let charges: [Charge]
    let carID: Int
    var tessieCosts: [Int: Double] = [:]
    var stillPlugged: Set<Int> = []

    @AppStorage(Pref.grafana.key) private var grafanaURL = Pref.grafana.value
    @State private var year: Int?
    @State private var peakPower: [Int: Double] = [:]

    struct Record: Identifiable {
        enum Target {
            case detail(DetailTarget)
            case day(Date)
        }

        let title: String
        let value: String
        let detail: String
        var tint: Color = .primary
        let target: Target

        var id: String { title }
    }

    private var years: [Int] {
        let calendar = Calendar.current
        let dates = drives.map(\.startDate) + charges.map(\.startDate)
        return Set(dates.map { calendar.component(.year, from: $0) }).sorted(by: >)
    }

    private func inScope(_ date: Date) -> Bool {
        guard let year else { return true }
        return Calendar.current.component(.year, from: date) == year
    }

    private static func route(_ drive: Drive) -> String {
        let places = [drive.startAddress, drive.endAddress].compactMap { $0 }
        return ([Fmt.date(drive.startDate)] + (places.isEmpty ? [] : [places.joined(separator: " → ")]))
            .joined(separator: " · ")
    }

    private static func place(_ group: ChargeGroup) -> String {
        [Fmt.date(group.startDate), group.address].compactMap { $0 }.joined(separator: " · ")
    }

    private static func target(_ drive: Drive) -> Record.Target {
        .detail(.drive(id: drive.driveId, day: drive.startDate))
    }

    private static func target(_ group: ChargeGroup) -> Record.Target {
        .detail(.charge(ids: group.parts.map(\.chargeId), address: group.address))
    }

    static func driving(_ drives: [Drive]) -> [Record] {
        let done = drives.filter { $0.endDate != nil && $0.distance > 0 }
        var records: [Record] = []

        if let d = done.max(by: { $0.distance < $1.distance }) {
            records.append(Record(title: String(localized: "Longest drive"), value: Fmt.distance(d.distance, decimals: 0),
                                  detail: route(d), target: target(d)))
        }
        if let d = done.filter({ $0.durationMin != nil }).max(by: { $0.durationMin! < $1.durationMin! }) {
            records.append(Record(title: String(localized: "Longest time behind the wheel"), value: Fmt.duration(d.durationMin),
                                  detail: route(d), target: target(d)))
        }
        let calendar = Calendar.current
        let days = Dictionary(grouping: done) { calendar.startOfDay(for: $0.startDate) }
            .mapValues { (km: $0.reduce(0) { $0 + $1.distance }, count: $0.count) }
        if let (day, total) = days.max(by: { $0.value.km < $1.value.km }) {
            let count = total.count == 1 ? String(localized: "1 drive") : String(localized: "\(total.count) drives")
            records.append(Record(title: String(localized: "Most distance in one day"), value: Fmt.distance(total.km, decimals: 0),
                                  detail: Fmt.date(day) + " · " + count, target: .day(day)))
        }
        if let d = done.filter({ $0.speedMax != nil }).max(by: { $0.speedMax! < $1.speedMax! }) {
            records.append(Record(title: String(localized: "Top speed"), value: Fmt.speed(d.speedMax),
                                  detail: route(d), target: target(d)))
        }
        if let d = done.filter({ $0.powerMax != nil }).max(by: { $0.powerMax! < $1.powerMax! }) {
            records.append(Record(title: String(localized: "Highest power"), value: Fmt.kw(d.powerMax),
                                  detail: route(d), target: target(d)))
        }
        if let d = done.filter({ ($0.powerMin ?? 0) < 0 }).min(by: { $0.powerMin! < $1.powerMin! }), let regen = d.powerMin {
            records.append(Record(title: String(localized: "Strongest regen"), value: Fmt.kw(-regen),
                                  detail: route(d), tint: .green, target: target(d)))
        }
        func mostEfficient(_ km: Range<Double>) -> Drive? {
            done.filter { km.contains($0.distance) && ($0.consumptionWhPerKm ?? 0) > 0 }
                .min { $0.consumptionWhPerKm! < $1.consumptionWhPerKm! }
        }
        if let d = mostEfficient(10..<50) {
            records.append(Record(title: String(localized: "Most efficient drive"), value: Fmt.consumption(d.consumptionWhPerKm),
                                  detail: route(d), target: target(d)))
        }
        if let d = mostEfficient(50..<Double.infinity) {
            records.append(Record(title: String(localized: "Most efficient long drive"), value: Fmt.consumption(d.consumptionWhPerKm),
                                  detail: route(d), target: target(d)))
        }
        let weather = done.filter { $0.distance >= 5 && $0.outsideTempAvg != nil }
        if let d = weather.min(by: { $0.outsideTempAvg! < $1.outsideTempAvg! }) {
            records.append(Record(title: String(localized: "Coldest drive"), value: Fmt.temp(d.outsideTempAvg),
                                  detail: route(d), tint: .cyan, target: target(d)))
        }
        if let d = weather.max(by: { $0.outsideTempAvg! < $1.outsideTempAvg! }) {
            records.append(Record(title: String(localized: "Hottest drive"), value: Fmt.temp(d.outsideTempAvg),
                                  detail: route(d), tint: .orange, target: target(d)))
        }
        return records
    }

    // charges as the timeline lists them, top-ups on the same cable joined into one
    static func charging(_ groups: [ChargeGroup], tessieCosts: [Int: Double], peakPower: [Int: Double]) -> [Record] {
        let done = groups.filter { $0.endDate != nil }
        var records: [Record] = []

        let peaks = done.compactMap { group in
            group.parts.compactMap { peakPower[$0.chargeId] }.max().map { (group: group, kw: $0) }
        }
        if let best = peaks.max(by: { $0.kw < $1.kw }) {
            records.append(Record(title: String(localized: "Fastest charge"), value: Fmt.kw(best.kw),
                                  detail: place(best.group), target: target(best.group)))
        }
        if let g = done.filter({ $0.energyAdded != nil }).max(by: { $0.energyAdded! < $1.energyAdded! }) {
            records.append(Record(title: String(localized: "Most energy in one charge"), value: Fmt.kwh(g.energyAdded),
                                  detail: place(g), target: target(g)))
        }
        let paid = done.compactMap { group in group.cost(tessieCosts: tessieCosts).map { (group: group, cost: $0) } }
        if let best = paid.max(by: { $0.cost < $1.cost }) {
            records.append(Record(title: String(localized: "Most expensive charge"), value: Fmt.cost(best.cost),
                                  detail: place(best.group), target: target(best.group)))
        }
        // the group's cost over all it took, the larger of added and used: a cost on
        // one part of a plug-in is the receipt for the whole of it
        let perKwh = paid.compactMap { item -> (group: ChargeGroup, price: Double)? in
            let energy = max(item.group.energyAdded ?? 0, item.group.energyUsed ?? 0)
            return energy >= 5 ? (item.group, item.cost / energy) : nil
        }
        if let best = perKwh.min(by: { $0.price < $1.price }) {
            records.append(Record(title: String(localized: "Cheapest charge per kWh"),
                                  value: Fmt.cost(best.price, decimals: 2) + "/kWh",
                                  detail: place(best.group), target: target(best.group)))
        }
        if let g = done.filter({ $0.batteryDetails?.startBatteryLevel != nil })
            .min(by: { $0.batteryDetails!.startBatteryLevel! < $1.batteryDetails!.startBatteryLevel! }),
           let level = g.batteryDetails?.startBatteryLevel {
            records.append(Record(title: String(localized: "Lowest level at plug-in"), value: "\(level) %",
                                  detail: place(g), target: target(g)))
        }
        return records
    }

    var body: some View {
        let groups = ChargeGroup.stitch(charges, drives: drives, stillPlugged: stillPlugged)
            .filter { inScope($0.startDate) }
        let driving = Self.driving(drives.filter { inScope($0.startDate) })
        let charging = Self.charging(groups, tessieCosts: tessieCosts, peakPower: peakPower)
        List {
            if years.count > 1 {
                Section {
                    Picker("Period", selection: $year) {
                        Text("All time").tag(Int?.none)
                        ForEach(years, id: \.self) { year in
                            Text(verbatim: String(year)).tag(Int?.some(year))
                        }
                    }
                    .pickerStyle(.segmented)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }
            }
            if driving.isEmpty && charging.isEmpty {
                ContentUnavailableView("No records yet", systemImage: "trophy")
            }
            if !driving.isEmpty {
                Section {
                    rows(driving)
                } header: {
                    Text("Driving")
                } footer: {
                    Text(verbatim: Units.miles
                        ? String(localized: "The most efficient drive counts drives of 6.2 to 31.1 miles, the most efficient long drive those of 31.1 miles or more, the coldest and the hottest those of at least 3.1 miles.")
                        : String(localized: "The most efficient drive counts drives of 10 to 50 km, the most efficient long drive those of 50 km or more, the coldest and the hottest those of at least 5 km."))
                }
            }
            if !charging.isEmpty {
                Section {
                    rows(charging)
                } header: {
                    Text("Charging")
                } footer: {
                    Text("A charge is counted the way the timeline shows it, with top-ups on the same cable joined. The cheapest per kWh counts charges of at least 5 kWh that have a cost.")
                }
            }
        }
        .navigationTitle("Personal records")
        .navigationBarTitleDisplayMode(.inline)
        .appBackButton()
        .task {
            peakPower = (try? await GrafanaClient(baseURL: grafanaURL).chargePeakPower(carID: carID)) ?? [:]
        }
    }

    @ViewBuilder
    private func rows(_ records: [Record]) -> some View {
        ForEach(records) { record in
            switch record.target {
            case .detail(let target):
                NavigationLink(value: DetailRoute(targets: [target], index: 0)) {
                    PlaceRow(name: record.title, detail: record.detail, value: record.value, tint: record.tint)
                }
            case .day(let day):
                NavigationLink(value: StatsRoute.day(day)) {
                    PlaceRow(name: record.title, detail: record.detail, value: record.value, tint: record.tint)
                }
            }
        }
    }
}
