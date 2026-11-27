import Foundation

// one band of drives in the consumption views, which group the same drives
// by outside temperature and by average speed
struct ConsumptionBand: Identifiable {
    let lower: Double
    let width: Double
    var distance = 0.0
    var energy = 0.0
    var count = 0

    var id: Double { lower }
    var upper: Double { lower + width }
    // the aggregate is distance-weighted: total energy over total distance,
    // so a short errand cannot outvote the commute
    var whPerKm: Double { distance > 0 ? energy / distance * 1000 : 0 }

    static func average(of bands: [ConsumptionBand]) -> Double {
        let distance = bands.reduce(0) { $0 + $1.distance }
        let energy = bands.reduce(0) { $0 + $1.energy }
        return distance > 0 ? energy / distance * 1000 : 0
    }

    static func period(of dates: [Date]) -> String {
        guard let first = dates.min(), let last = dates.max() else { return "–" }
        let from = first.formatted(.dateTime.month(.abbreviated).year().locale(.app))
        let to = last.formatted(.dateTime.month(.abbreviated).year().locale(.app))
        return from == to ? from : "\(from) – \(to)"
    }

    // the marks float free of zero, so the axis follows the data instead of
    // dragging an empty 0-150 band along under every chart
    static func yDomain(of values: [Double]) -> ClosedRange<Double> {
        guard let low = values.min(), let high = values.max() else { return 0...1 }
        var lower = (low / 50).rounded(.down) * 50
        if low - lower < 10 { lower -= 25 }
        var upper = (high / 50).rounded(.up) * 50
        if upper - high < 10 { upper += 25 }
        return max(0, lower)...upper
    }
}
