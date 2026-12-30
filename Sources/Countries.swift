import Foundation

struct CountryStat: Identifiable, Hashable {
    let code: String
    let name: String
    let drives: Int
    let km: Double
    let lastVisit: Date?

    var id: String { code }

    private static let isoDay: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.timeZone = TimeZone(identifier: "UTC")
        return f
    }()

    static func day(_ text: String?) -> Date? {
        text.flatMap { isoDay.date(from: $0) }
    }

    // the database holds the name in Nominatim's language - the app follows its own
    var displayName: String {
        Locale.app.localizedString(forRegionCode: code) ?? name
    }

    // regional indicator symbols: "se" becomes 🇸🇪
    var flag: String {
        code.uppercased().unicodeScalars.compactMap {
            UnicodeScalar(127397 + $0.value).map(String.init)
        }.joined()
    }
}

extension GrafanaClient {
    // road kilometres spent per kilometre as the crow flies, the median across own drives
    func detourFactor(carID: Int) async throws -> Double? {
        if demo { return Demo.detourFactor }
        let sql = """
        select round(percentile_cont(0.5) within group (order by ratio)::numeric, 2)::text
        from (
          select d.distance / nullif(
              6371 * acos(least(1, greatest(-1,
                sin(radians(ps.latitude)) * sin(radians(pe.latitude)) +
                cos(radians(ps.latitude)) * cos(radians(pe.latitude)) *
                cos(radians(pe.longitude - ps.longitude))))), 0) as ratio
          from drives d
            join positions ps on ps.id = d.start_position_id
            join positions pe on pe.id = d.end_position_id
          where d.car_id = \(carID) and d.distance > 5
        ) t where ratio between 1 and 5
        """
        return try await scalarText(sql).flatMap(Double.init)
    }

    // the drive list carries no climate data, so the heater drives are fetched in one go.
    // without a date that reads every position there is, with one the date index does the work
    func heaterDrives(carID: Int, since: Date? = nil) async throws -> Set<Int> {
        if demo { return Demo.heaterDrives }
        let bound = since.map { "and date >= '\(Self.sqlDate($0))'" } ?? ""
        let sql = """
        select distinct drive_id::text from positions
        where car_id = \(carID) and battery_heater and drive_id is not null \(bound)
        """
        let columns = try await textColumns(sql)
        guard let ids = columns.first else { return [] }
        return Set(ids.compactMap { $0.flatMap(Int.init) })
    }

    // the charge rows get their heater mark the same way. the samples carry no
    // car of their own - that lives on the process
    func heaterCharges(carID: Int) async throws -> Set<Int> {
        if demo { return Demo.heaterCharges }
        let sql = """
        select distinct s.charging_process_id::text from charges s
        join charging_processes c on c.id = s.charging_process_id
        where c.car_id = \(carID) and s.battery_heater
        """
        let columns = try await textColumns(sql)
        guard let ids = columns.first else { return [] }
        return Set(ids.compactMap { $0.flatMap(Int.init) })
    }

    // climate is absent from the charge samples, but the positions logged through the
    // window carry the flag at roughly five minute intervals - so minutes, not seconds
    func climateMinutes(carID: Int, from: Date, to: Date) async throws -> Double? {
        if demo { return Demo.climateMinutes(from: from, to: to) }
        let sql = """
        select round(sum(gap) / 60)::text from (
          select extract(epoch from date - lag(date) over (order by date)) as gap,
                 lag(is_climate_on) over (order by date) as was_on
          from positions
          where car_id = \(carID) and drive_id is null
            and date between '\(Self.sqlDate(from))' and '\(Self.sqlDate(to))'
        ) t where was_on and gap < 600
        """
        return try await scalarText(sql).flatMap(Double.init)
    }

    // positions store naive UTC timestamps
    private static func sqlDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter.string(from: date)
    }

    // the charge list carries no power, so each process's peak comes from its samples
    func chargePeakPower(carID: Int) async throws -> [Int: Double] {
        if demo { return Demo.chargePeakPower }
        let sql = """
        select s.charging_process_id::text, max(s.charger_power)::text from charges s
        join charging_processes c on c.id = s.charging_process_id
        where c.car_id = \(carID) group by s.charging_process_id
        """
        let columns = try await textColumns(sql)
        guard columns.count == 2 else { return [:] }
        var peaks: [Int: Double] = [:]
        for (id, kw) in zip(columns[0], columns[1]) {
            if let id = id.flatMap(Int.init), let kw = kw.flatMap(Double.init) { peaks[id] = kw }
        }
        return peaks
    }

    // a tyre's median per day: the readings move in steps of 0.1 bar and a single
    // one says little, a day's worth says where the tyre sits
    func tyreDays(carID: Int) async throws -> [TyreDay] {
        if demo { return Demo.tyreDays }
        let sql = """
        select extract(epoch from date_trunc('day', date))::bigint::text,
          percentile_cont(0.5) within group (order by tpms_pressure_fl)::text,
          percentile_cont(0.5) within group (order by tpms_pressure_fr)::text,
          percentile_cont(0.5) within group (order by tpms_pressure_rl)::text,
          percentile_cont(0.5) within group (order by tpms_pressure_rr)::text
        from positions
        where car_id = \(carID) and tpms_pressure_fl is not null and tpms_pressure_fr is not null
          and tpms_pressure_rl is not null and tpms_pressure_rr is not null
        group by 1 order by 1
        """
        let columns = try await textColumns(sql)
        guard columns.count == 5 else { return [] }
        // the days are UTC days. each goes on the same date in the phone's own zone,
        // or west of UTC the latest one would read as the day before
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = .gmt
        let local = Calendar(identifier: .gregorian)
        return columns[0].indices.compactMap { i in
            let values = columns.map { $0[i].flatMap(Double.init) }
            guard let epoch = values[0], let fl = values[1], let fr = values[2],
                  let rl = values[3], let rr = values[4] else { return nil }
            let date = utc.dateComponents([.year, .month, .day], from: Date(timeIntervalSince1970: epoch))
            guard let day = local.date(from: date) else { return nil }
            return TyreDay(day: day, bar: [fl, fr, rl, rr])
        }
    }

    // the car's own energy counter only goes back to zero when the cable comes out, so a
    // process whose first sample already counts energy began with the cable still in from
    // the one before. a fresh plug-in reads 0 to 0.4 by its first sample
    func stillPluggedCharges(carID: Int) async throws -> Set<Int> {
        if demo { return Demo.stillPluggedCharges }
        let sql = """
        select c.id::text from charging_processes c
        join lateral (
          select s.charge_energy_added from charges s
          where s.charging_process_id = c.id order by s.date limit 1
        ) first on true
        where c.car_id = \(carID) and first.charge_energy_added > 0.5
        """
        let columns = try await textColumns(sql)
        guard let ids = columns.first else { return [] }
        return Set(ids.compactMap { $0.flatMap(Int.init) })
    }

    // the charge list carries no usable level, so the cold starts are fetched the same way
    func coldChargeStarts(carID: Int) async throws -> Set<Int> {
        if demo { return Demo.coldChargeStarts }
        let sql = """
        select c.id::text from charging_processes c
        join positions p on c.position_id = p.id
        where c.car_id = \(carID) and p.battery_level > p.usable_battery_level
        """
        let columns = try await textColumns(sql)
        guard let ids = columns.first else { return [] }
        return Set(ids.compactMap { $0.flatMap(Int.init) })
    }

    // the status feed says nothing about the battery heater, but TeslaMate stores a
    // position every five minutes while the car is awake, and each one carries the flag.
    // a fresh row with the heater on is the heater running now
    func batteryHeaterNow(carID: Int) async throws -> Bool {
        if demo { return Demo.batteryHeaterNow }
        let sql = """
        select battery_heater::text from positions
        where car_id = \(carID) and date > now() at time zone 'utc' - interval '10 minutes'
        order by date desc limit 1
        """
        let columns = try await textColumns(sql)
        return columns.first?.first == "true"
    }

    // the drive and charge lists carry no country, so a country's ids come from the
    // addresses. a drive belongs to a country it started or ended in, so the drive home
    // across the border shows up on both sides; the charges by where they were
    func countryIDs(carID: Int, code: String) async throws -> (drives: Set<Int>, charges: Set<Int>) {
        if demo { return Demo.countryIDs(code) }
        let escaped = code.replacingOccurrences(of: "'", with: "''")
        let sql = """
        select 'd' as kind, d.id::text as id from drives d
          left join addresses s on s.id = d.start_address_id
          left join addresses e on e.id = d.end_address_id
        where d.car_id = \(carID)
          and '\(escaped)' in (s.raw->'address'->>'country_code', e.raw->'address'->>'country_code')
        union all
        select 'c', c.id::text from charging_processes c
          join addresses a on a.id = c.address_id
        where c.car_id = \(carID) and a.raw->'address'->>'country_code' = '\(escaped)'
        """
        let columns = try await textColumns(sql)
        guard columns.count >= 2 else { return ([], []) }
        var drives: Set<Int> = [], charges: Set<Int> = []
        for (kind, id) in zip(columns[0], columns[1]) {
            guard let id = id.flatMap(Int.init) else { continue }
            if kind == "d" { drives.insert(id) } else { charges.insert(id) }
        }
        return (drives, charges)
    }

    // the countries live in addresses.raw (Nominatim), not in teslamateapi
    func countries(carID: Int) async throws -> [CountryStat] {
        if demo { return Demo.countries }
        let sql = """
        select
          a.raw->'address'->>'country_code' as code,
          a.country as name,
          count(*)::text as drives,
          round(sum(d.distance)::numeric, 0)::text as km,
          to_char(max(d.start_date), 'YYYY-MM-DD') as last_visit
        from drives d
          join addresses a on a.id = d.end_address_id
        where d.car_id = \(carID)
          and a.country is not null
          and a.raw->'address'->>'country_code' is not null
        group by 1, 2
        order by sum(d.distance) desc
        """
        let columns = try await textColumns(sql)
        guard columns.count >= 5 else { return [] }
        let rows = columns.map(\.count).min() ?? 0
        return (0..<rows).compactMap { i in
            guard let code = columns[0][i], let name = columns[1][i] else { return nil }
            return CountryStat(
                code: code,
                name: name,
                drives: Int(columns[2][i] ?? "") ?? 0,
                km: Double(columns[3][i] ?? "") ?? 0,
                lastVisit: CountryStat.day(columns[4][i])
            )
        }
    }
}
