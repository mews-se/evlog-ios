import Foundation

struct Envelope<T: Decodable>: Decodable {
    let data: T
}

// teslamateapi answers in the units picked in TeslaMate's settings and names them
// beside the data. the app works in km and °C throughout, so the client turns them back
struct ServerUnits: Decodable {
    let unitOfLength: String?
    let unitOfTemperature: String?
    let unitOfPressure: String?

    func km(_ value: Double?) -> Double? {
        guard let value, unitOfLength == "mi" else { return value }
        return value * Units.kmPerMile
    }

    func celsius(_ value: Double?) -> Double? {
        guard let value, unitOfTemperature == "F" else { return value }
        return (value - 32) * 5 / 9
    }

    func bar(_ value: Double?) -> Double? {
        guard let value, unitOfPressure == "psi" else { return value }
        return value / Units.psiPerBar
    }
}

// MARK: - /cars

struct CarsPayload: Decodable {
    let cars: [Car]
}

struct Car: Decodable, Identifiable {
    let carId: Int
    let name: String
    let carDetails: CarDetails?
    let carExterior: CarExterior?
    let teslamateDetails: TeslaMateDetails?
    let teslamateStats: TeslaMateStats?

    var id: Int { carId }
}

struct CarExterior: Decodable {
    let exteriorColor: String?
    let spoilerType: String?
    let wheelType: String?
}

struct TeslaMateDetails: Decodable {
    let insertedAt: String?
}

struct TeslaMateStats: Decodable {
    let totalCharges: Int?
    let totalDrives: Int?
    let totalUpdates: Int?
}

struct CarDetails: Decodable {
    let model: String?
    let trimBadging: String?
    let vin: String?
    let efficiency: Double?
}

// MARK: - /status

struct StatusPayload: Decodable {
    let status: CarStatus
    let units: ServerUnits?
}

struct CarStatus: Decodable {
    let displayName: String?
    let state: String?
    let stateSince: Date?
    var odometer: Double?
    let carStatus: CarFlags?
    let carDetails: CarDetails?
    let carGeodata: Geodata?
    let carVersions: Versions?
    var drivingDetails: DrivingDetails?
    var climateDetails: ClimateDetails?
    var batteryDetails: BatteryStatus?
    let chargingDetails: ChargingDetails?
    var tpmsDetails: TpmsDetails?

    func metric(_ units: ServerUnits?) -> CarStatus {
        guard let units else { return self }
        var status = self
        status.tpmsDetails?.tpmsPressureFl = units.bar(tpmsDetails?.tpmsPressureFl)
        status.tpmsDetails?.tpmsPressureFr = units.bar(tpmsDetails?.tpmsPressureFr)
        status.tpmsDetails?.tpmsPressureRl = units.bar(tpmsDetails?.tpmsPressureRl)
        status.tpmsDetails?.tpmsPressureRr = units.bar(tpmsDetails?.tpmsPressureRr)
        status.odometer = units.km(odometer)
        status.drivingDetails?.speed = units.km(drivingDetails?.speed)
        status.batteryDetails?.estBatteryRange = units.km(batteryDetails?.estBatteryRange)
        status.batteryDetails?.ratedBatteryRange = units.km(batteryDetails?.ratedBatteryRange)
        status.batteryDetails?.idealBatteryRange = units.km(batteryDetails?.idealBatteryRange)
        status.climateDetails?.insideTemp = units.celsius(climateDetails?.insideTemp)
        status.climateDetails?.outsideTemp = units.celsius(climateDetails?.outsideTemp)
        return status
    }
}

struct CarFlags: Decodable {
    let healthy: Bool?
    let locked: Bool?
    let sentryMode: Bool?
    let windowsOpen: Bool?
    let doorsOpen: Bool?
    let trunkOpen: Bool?
    let frunkOpen: Bool?
    let isUserPresent: Bool?
}

struct Geodata: Decodable {
    let geofence: String?
    let latitude: Double?
    let longitude: Double?
}

struct Versions: Decodable {
    let version: String?
    let updateAvailable: Bool?
    let updateVersion: String?
}

struct DrivingDetails: Decodable {
    let shiftState: String?
    let power: Double?
    var speed: Double?
}

struct ClimateDetails: Decodable {
    let isClimateOn: Bool?
    var insideTemp: Double?
    var outsideTemp: Double?
    let isPreconditioning: Bool?
    let climateKeeperMode: String?
}

struct BatteryStatus: Decodable {
    var estBatteryRange: Double?
    var ratedBatteryRange: Double?
    var idealBatteryRange: Double?
    let batteryLevel: Int?
    let usableBatteryLevel: Int?

    // the same arithmetic as TeslaMate's projected range dashboard: scales up to 100 %
    var projectedRatedRange: Double? {
        guard let range = ratedBatteryRange, let level = usableBatteryLevel ?? batteryLevel, level > 0 else { return nil }
        return range / Double(level) * 100
    }
}

struct ChargingDetails: Decodable {
    let pluggedIn: Bool?
    let chargingState: String?
    let chargeEnergyAdded: Double?
    let chargeLimitSoc: Int?
    let chargerPower: Double?
    let timeToFullCharge: Double?
    // kept as text: the feed's "none" is year one with an odd offset, not null
    let scheduledChargingStartTime: String?

    private static let iso = ISO8601DateFormatter()

    var scheduledStart: Date? {
        guard let raw = scheduledChargingStartTime,
              let date = Self.iso.date(from: raw),
              date.timeIntervalSince1970 > 0 else { return nil }
        return date
    }
}

struct TpmsDetails: Decodable {
    // bar; teslamateapi sends 0 for a tyre the car has not reported
    var tpmsPressureFl: Double?
    var tpmsPressureFr: Double?
    var tpmsPressureRl: Double?
    var tpmsPressureRr: Double?
    let tpmsSoftWarningFl: Bool?
    let tpmsSoftWarningFr: Bool?
    let tpmsSoftWarningRl: Bool?
    let tpmsSoftWarningRr: Bool?

    var anyWarning: Bool {
        [tpmsSoftWarningFl, tpmsSoftWarningFr, tpmsSoftWarningRl, tpmsSoftWarningRr]
            .contains { $0 == true }
    }

    // nil unless all four have a reading
    var pressures: [Double]? {
        let values = [tpmsPressureFl, tpmsPressureFr, tpmsPressureRl, tpmsPressureRr].compactMap { $0 }
        return values.count == 4 && values.allSatisfy({ $0 > 0 }) ? values : nil
    }
}

// MARK: - /drives

// teslamateapi writes null rather than an empty list when nothing matched
struct DrivesPayload: Decodable {
    private let list: [Drive]?
    let units: ServerUnits?
    var drives: [Drive] { list ?? [] }

    enum CodingKeys: String, CodingKey { case list = "drives", units }
}

struct DrivePayload: Decodable {
    let drive: Drive
    let units: ServerUnits?
}

struct Drive: Decodable, Identifiable {
    let driveId: Int
    let startDate: Date
    let endDate: Date?
    let startAddress: String?
    let endAddress: String?
    var odometerDetails: OdometerDetails?
    let durationMin: Double?
    var speedMax: Double?
    var speedAvg: Double?
    // kW, the strongest pull and the strongest regen (negative)
    let powerMax: Double?
    let powerMin: Double?
    let batteryDetails: DriveBattery?
    var outsideTempAvg: Double?
    let energyConsumedNet: Double?
    var consumptionNet: Double?
    var rangeRated: RangeDetails?
    var driveDetails: [DrivePoint]?

    var id: Int { driveId }

    func metric(_ units: ServerUnits?) -> Drive {
        guard let units else { return self }
        var drive = self
        drive.odometerDetails = odometerDetails?.metric(units)
        drive.speedMax = units.km(speedMax)
        drive.speedAvg = units.km(speedAvg)
        drive.rangeRated = rangeRated?.metric(units)
        // teslamateapi turns wh/km into miles with the distance factor, so the same factor undoes it
        drive.consumptionNet = units.km(consumptionNet)
        drive.outsideTempAvg = units.celsius(outsideTempAvg)
        drive.driveDetails = driveDetails?.map { point in
            var point = point
            point.speed = units.km(point.speed)
            return point
        }
        return drive
    }

    var distance: Double { odometerDetails?.odometerDistance ?? 0 }

    // streamed position rows carry no climate data, so only a subset holds the flag
    var batteryHeaterUsed: Bool {
        driveDetails?.contains { $0.batteryInfo?.batteryHeater == true } ?? false
    }

    // short rolls are dominated by idle losses - the measure is noise under a kilometre
    var efficiencyPct: Double? {
        guard let diff = rangeRated?.rangeDiff, diff > 0, distance >= 1 else { return nil }
        return distance / diff * 100
    }

    // teslamateapi gates consumption_net on a hidden battery buffer but leaves the energy ungated
    var consumptionWhPerKm: Double? {
        if let consumptionNet { return consumptionNet }
        guard let energyConsumedNet, distance >= 1 else { return nil }
        return energyConsumedNet / distance * 1000
    }

    // Grafana's Energy recovered: negative power integrated over the drive. teslamateapi
    // truncates its timestamps to whole seconds, so the sum lands a few percent off the panel's
    var regenKWh: Double? {
        guard let points = driveDetails, !points.isEmpty else { return nil }
        let regen = points
            .compactMap { p -> (date: Date, power: Double)? in
                guard let date = p.date, let power = p.power, power < 0 else { return nil }
                return (date, power)
            }
            .sorted { $0.date < $1.date }
        var total = 0.0
        for (previous, point) in zip(regen, regen.dropFirst()) {
            let seconds = point.date.timeIntervalSince(previous.date)
            // a gap means regen stopped in between, not that it carried on
            if seconds > 0, seconds < 1.5 { total -= point.power * seconds / 3600 }
        }
        return total
    }
}

struct RangeDetails: Decodable {
    let startRange: Double?
    let endRange: Double?
    let rangeDiff: Double?

    func metric(_ units: ServerUnits) -> RangeDetails {
        RangeDetails(startRange: units.km(startRange), endRange: units.km(endRange), rangeDiff: units.km(rangeDiff))
    }
}

struct OdometerDetails: Decodable {
    let odometerStart: Double?
    let odometerEnd: Double?
    let odometerDistance: Double?

    func metric(_ units: ServerUnits) -> OdometerDetails {
        OdometerDetails(odometerStart: units.km(odometerStart), odometerEnd: units.km(odometerEnd),
                        odometerDistance: units.km(odometerDistance))
    }
}

// charges carry no usable levels, so those decode nil there
struct DriveBattery: Decodable {
    let startBatteryLevel: Int?
    let startUsableBatteryLevel: Int?
    let endBatteryLevel: Int?
}

struct DrivePoint: Decodable, Identifiable {
    let detailId: Int
    let date: Date?
    let latitude: Double?
    let longitude: Double?
    var speed: Double?
    let power: Double?
    let batteryLevel: Int?
    // metres, null on a couple of percent of the points
    let elevation: Double?
    let batteryInfo: PointBattery?

    var id: Int { detailId }
}

struct PointBattery: Decodable {
    // the climate_state flag. charge_state's battery_heater_on never comes on for
    // some cars, so either one counts
    let batteryHeater: Bool?
    let batteryHeaterOn: Bool?

    var heaterRunning: Bool { batteryHeater == true || batteryHeaterOn == true }
}

// MARK: - /updates

struct UpdatesPayload: Decodable {
    let updates: [SoftwareUpdate]
}

struct SoftwareUpdate: Decodable, Identifiable {
    let updateId: Int
    let startDate: Date?
    let endDate: Date?
    let version: String?

    var id: Int { updateId }

    // the version string can carry a build hash, which notateslaapp does not want
    var shortVersion: String? {
        guard let first = version?.components(separatedBy: " ").first, !first.isEmpty else { return nil }
        return first
    }

    var releaseNotesURL: URL? {
        guard let shortVersion else { return nil }
        return URL(string: "https://www.notateslaapp.com/software-updates/version/\(shortVersion)/release-notes")
    }
}

// MARK: - /charges

struct ChargesPayload: Decodable {
    private let list: [Charge]?
    let units: ServerUnits?
    var charges: [Charge] { list ?? [] }

    enum CodingKeys: String, CodingKey { case list = "charges", units }
}

struct ChargePayload: Decodable {
    let charge: Charge
    let units: ServerUnits?
}

struct Charge: Decodable, Identifiable {
    let chargeId: Int
    let startDate: Date
    let endDate: Date?
    let address: String?
    let chargeEnergyAdded: Double?
    let chargeEnergyUsed: Double?
    let cost: Double?
    let durationMin: Double?
    let batteryDetails: DriveBattery?
    var rangeRated: RangeDetails?
    var outsideTempAvg: Double?
    var odometer: Double?
    let latitude: Double?
    let longitude: Double?
    let chargeDetails: [ChargePoint]?

    var id: Int { chargeId }

    func metric(_ units: ServerUnits?) -> Charge {
        guard let units else { return self }
        var charge = self
        charge.rangeRated = rangeRated?.metric(units)
        charge.outsideTempAvg = units.celsius(outsideTempAvg)
        charge.odometer = units.km(odometer)
        return charge
    }

    // what the charger delivered over the time it ran, the same side of the on-board
    // charger as the max, so a steady 11 kW AC charge reads 11 and not the 10 that
    // reached the battery. TeslaMate's own column divides the added energy instead
    var avgPowerKw: Double? {
        guard let minutes = durationMin, minutes > 0,
              let energy = chargeEnergyUsed ?? chargeEnergyAdded else { return nil }
        return energy / (minutes / 60)
    }

    // teslamateapi serialises a null cost as 0 — so 0 means "not recorded", not free
    var displayCost: Double? {
        guard let cost, cost > 0 else { return nil }
        return cost
    }

    // the list carries no power data — an average above 20 kW can only be DC (AC tops out at 11 kW on board)
    var isDC: Bool {
        if let points = chargeDetails {
            return points.contains { $0.fastChargerInfo?.fastChargerPresent == true }
        }
        return (avgPowerKw ?? 0) > 20
    }

    // added/used - the rest went to cooling, heating and charging losses
    var efficiency: Double? {
        guard let added = chargeEnergyAdded, let used = chargeEnergyUsed, added > 0, used > 0 else { return nil }
        return added / used
    }

    var maxPowerKw: Double? {
        chargeDetails?.compactMap { $0.chargerDetails?.chargerPower }.max()
    }

    // the heater flag rides the charge's own samples, so the minutes cost no extra
    // request. gaps between flagged samples count as heating; a long one does not
    var batteryHeaterMinutes: Double? {
        let heated = (chargeDetails ?? [])
            .compactMap { $0.batteryInfo?.heaterRunning == true ? $0.date : nil }
            .sorted()
        var seconds = 0.0
        for (previous, date) in zip(heated, heated.dropFirst()) {
            let gap = date.timeIntervalSince(previous)
            if gap > 0, gap < 120 { seconds += gap }
        }
        return seconds > 0 ? seconds / 60 : nil
    }
}

struct ChargePoint: Decodable, Identifiable {
    let detailId: Int
    let date: Date?
    let batteryLevel: Int?
    // the car's own running total for the session, not TeslaMate's per-process figure:
    // it only goes back to zero when the cable comes out
    let chargeEnergyAdded: Double?
    // below the level while the pack is too cold to give all of it
    let usableBatteryLevel: Int?
    let notEnoughPowerToHeat: Bool?
    let chargerDetails: ChargerDetails?
    let fastChargerInfo: FastChargerInfo?
    let batteryInfo: PointBattery?

    var id: Int { detailId }
}

// a car left plugged in does not charge once: standby runs off the cable, the level
// dips, charging resumes, and TeslaMate records a process for every top-up. joined
// back together the stretch gets numbers that mean something
struct ChargeGroup: Identifiable {
    let parts: [Charge]

    var id: Int { parts[0].chargeId }
    var first: Charge { parts[0] }
    var last: Charge { parts[parts.count - 1] }

    var startDate: Date { first.startDate }
    var endDate: Date? { last.endDate }
    var address: String? { first.address }
    var isDC: Bool { parts.contains { $0.isDC } }

    var batteryDetails: DriveBattery? {
        DriveBattery(startBatteryLevel: first.batteryDetails?.startBatteryLevel,
                     startUsableBatteryLevel: first.batteryDetails?.startUsableBatteryLevel,
                     endBatteryLevel: last.batteryDetails?.endBatteryLevel)
    }

    var energyAdded: Double? {
        let values = parts.compactMap(\.chargeEnergyAdded)
        return values.isEmpty ? nil : values.reduce(0, +)
    }

    var energyUsed: Double? {
        let values = parts.compactMap(\.chargeEnergyUsed)
        return values.isEmpty ? nil : values.reduce(0, +)
    }

    var efficiency: Double? {
        guard let added = energyAdded, let used = energyUsed, added > 0, used > 0 else { return nil }
        return added / used
    }

    // active charging only - the gaps in between are standby, not charging
    var chargeMinutes: Double? {
        let values = parts.compactMap(\.durationMin)
        return values.isEmpty ? nil : values.reduce(0, +)
    }

    var pluggedMinutes: Double? {
        guard let endDate else { return nil }
        return endDate.timeIntervalSince(startDate) / 60
    }

    var maxPowerKw: Double? { parts.compactMap(\.maxPowerKw).max() }

    var batteryHeaterMinutes: Double? {
        let values = parts.compactMap(\.batteryHeaterMinutes)
        return values.isEmpty ? nil : values.reduce(0, +)
    }

    var avgPowerKw: Double? {
        guard let minutes = chargeMinutes, minutes > 0, let energy = energyUsed ?? energyAdded else { return nil }
        return energy / (minutes / 60)
    }

    var outsideTempAvg: Double? {
        let values = parts.compactMap { part -> (temp: Double, weight: Double)? in
            guard let temp = part.outsideTempAvg else { return nil }
            return (temp, part.durationMin ?? 1)
        }
        let weight = values.reduce(0) { $0 + $1.weight }
        guard weight > 0 else { return nil }
        return values.reduce(0) { $0 + $1.temp * $1.weight } / weight
    }

    func cost(tessieCosts: [Int: Double]) -> Double? {
        let values = parts.compactMap { $0.displayCost ?? tessieCosts[$0.chargeId] }
        return values.isEmpty ? nil : values.reduce(0, +)
    }

    func usesTessieCost(_ tessieCosts: [Int: Double]) -> Bool {
        parts.contains { $0.displayCost == nil && tessieCosts[$0.chargeId] != nil }
    }

    // the join rule: same place, no drive in between, and a level that held still.
    // an unplugged car drifts, a plugged one does not, so the level is the plug signal
    // and no time cap is needed. a car on the cable can still drift a couple of percent
    // before it tops up again, so a charge that began with the cable already in
    // (stillPlugged, from Grafana) joins the one before whatever the level did
    static func stitch(_ charges: [Charge], drives: [Drive], stillPlugged: Set<Int> = []) -> [ChargeGroup] {
        let sorted = charges.sorted { $0.startDate < $1.startDate }
        let driveStarts = drives.map(\.startDate).sorted()
        var groups: [ChargeGroup] = []
        var current: [Charge] = []
        for charge in sorted {
            if let previous = current.last,
               joins(previous, charge, driveStarts: driveStarts, stillPlugged: stillPlugged) {
                current.append(charge)
            } else {
                if !current.isEmpty { groups.append(ChargeGroup(parts: current)) }
                current = [charge]
            }
        }
        if !current.isEmpty { groups.append(ChargeGroup(parts: current)) }
        return groups
    }

    private static func joins(_ previous: Charge, _ next: Charge, driveStarts: [Date],
                              stillPlugged: Set<Int>) -> Bool {
        guard let end = previous.endDate,
              let place = previous.address, place == next.address
        else { return false }
        if !stillPlugged.contains(next.chargeId) {
            guard let from = previous.batteryDetails?.endBatteryLevel,
                  let to = next.batteryDetails?.startBatteryLevel,
                  from - to <= 1
            else { return false }
        }
        // driveStarts arrives sorted, so the first start at or past the gap decides
        var low = 0, high = driveStarts.count
        while low < high {
            let mid = (low + high) / 2
            if driveStarts[mid] < end { low = mid + 1 } else { high = mid }
        }
        return !(low < driveStarts.count && driveStarts[low] <= next.startDate)
    }
}

struct FastChargerInfo: Decodable {
    let fastChargerPresent: Bool?
}

// teslamateapi writes 0 for a current or voltage the row lacks
struct ChargerDetails: Decodable {
    let chargerPower: Double?
    let chargerActualCurrent: Int?
    let chargerPilotCurrent: Int?
    let chargerVoltage: Int?
}
