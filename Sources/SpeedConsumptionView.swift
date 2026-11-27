import Charts
import SwiftUI

// the bands follow the "Consumption vs. average speed" panel in jheredianet's
// Usage Stats dashboard: 10 km/h or mph wide, everything above 140 km/h or
// 90 mph in the last one
struct SpeedConsumptionView: View {
    let drives: [Drive]

    struct Sample {
        let date: Date
        let speed: Double
        let whPerKm: Double
        let km: Double
    }

    static let width = 10.0
    static var cap: Double { Units.miles ? 90 : 140 }

    // the distance over the whole drive, stops included, in display units
    static func samples(for drives: [Drive]) -> [Sample] {
        drives.compactMap { drive in
            guard let minutes = drive.durationMin, minutes > 0,
                  let whPerKm = drive.consumptionWhPerKm,
                  drive.distance >= 1 else { return nil }
            let speed = Units.distance(drive.distance / (minutes / 60))
            return Sample(date: drive.startDate, speed: speed, whPerKm: whPerKm, km: drive.distance)
        }
    }

    static func bands(for samples: [Sample]) -> [ConsumptionBand] {
        var byLower: [Double: ConsumptionBand] = [:]
        for sample in samples {
            let lower = min((sample.speed / width).rounded(.down) * width, cap)
            var band = byLower[lower] ?? ConsumptionBand(lower: lower, width: width)
            band.distance += sample.km
            band.energy += sample.whPerKm * sample.km / 1000
            band.count += 1
            byLower[lower] = band
        }
        return byLower.values.filter { $0.count >= 3 }.sorted { $0.lower < $1.lower }
    }

    // green through amber to red on a fixed scale up to the last band, so
    // town speeds never turn red just because the drives were all slow
    private static func speedColor(_ lower: Double) -> Color {
        let t = min(lower / cap, 1)
        return Color(hue: 0.36 - 0.36 * t, saturation: 0.7, brightness: 0.9)
    }

    private func plotted(_ whPerKm: Double) -> Double {
        Units.miles ? whPerKm * Units.kmPerMile : whPerKm
    }

    var body: some View {
        let samples = Self.samples(for: drives)
        let bands = Self.bands(for: samples)
        let average = ConsumptionBand.average(of: bands)
        List {
            if bands.isEmpty {
                ContentUnavailableView("No speed data", systemImage: "gauge.with.dots.needle.67percent")
            } else {
                Section {
                    consumptionChart(bands, average: average)
                        .frame(height: 260)
                        .padding(.vertical, 8)
                    LabeledContent(String(localized: "Average")) {
                        Text(verbatim: Fmt.consumption(average))
                            .monospacedDigit()
                    }
                    LabeledContent(String(localized: "Drives")) {
                        Text(verbatim: samples.count.formatted())
                            .monospacedDigit()
                    }
                    LabeledContent(String(localized: "Period")) {
                        Text(verbatim: ConsumptionBand.period(of: samples.map(\.date)))
                    }
                } footer: {
                    Text(verbatim: Units.miles
                        ? String(localized: "Net consumption for every drive of at least 0.6 miles, grouped by average speed: the distance over the whole drive, stops included. Groups with fewer than three drives are hidden. The dashed line marks the average.")
                        : String(localized: "Net consumption for every drive of at least a kilometre, grouped by average speed: the distance over the whole drive, stops included. Groups with fewer than three drives are hidden. The dashed line marks the average."))
                }

                Section {
                    shareChart(bands)
                        .frame(height: 140)
                        .padding(.vertical, 8)
                } footer: {
                    Text("How much of the driving happened at each speed.")
                }
            }
        }
        .navigationTitle("Speed and consumption")
        .navigationBarTitleDisplayMode(.inline)
        .appBackButton()
    }

    private func consumptionChart(_ bands: [ConsumptionBand], average: Double) -> some View {
        Chart {
            ForEach(bands) { band in
                BarMark(
                    xStart: .value("Speed" as String, band.lower + band.width * 0.06),
                    xEnd: .value("Speed" as String, band.upper - band.width * 0.06),
                    y: .value("Consumption" as String, plotted(band.whPerKm)),
                    height: .fixed(16)
                )
                .foregroundStyle(Self.speedColor(band.lower))
                .cornerRadius(8)
            }
            RuleMark(y: .value("Average" as String, plotted(average)))
                .foregroundStyle(.gray)
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                .annotation(position: .top, alignment: .leading) {
                    Text("Average")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
        }
        .chartXScale(domain: xDomain(bands))
        .chartXAxis { speedAxis(bands) }
        .chartYScale(domain: ConsumptionBand.yDomain(of: bands.map { plotted($0.whPerKm) } + [plotted(average)]))
        .chartYAxis {
            AxisMarks(values: .stride(by: 25.0))
        }
        .chartYAxisLabel(alignment: .trailing) {
            Text(verbatim: Units.miles ? "Wh/mi" : "Wh/km")
        }
    }

    private func shareChart(_ bands: [ConsumptionBand]) -> some View {
        let total = bands.reduce(0) { $0 + $1.distance }
        return Chart(bands) { band in
            RectangleMark(
                xStart: .value("Speed" as String, band.lower + band.width * 0.06),
                xEnd: .value("Speed" as String, band.upper - band.width * 0.06),
                yStart: .value("Share" as String, 0),
                yEnd: .value("Share" as String, total > 0 ? band.distance / total * 100 : 0)
            )
            .foregroundStyle(.blue.opacity(0.6).gradient)
            .cornerRadius(2)
        }
        .chartXScale(domain: xDomain(bands))
        .chartXAxis { speedAxis(bands) }
        .chartYAxisLabel(alignment: .trailing) {
            Text(verbatim: "%")
        }
    }

    // whole bands from the slowest to the fastest, so the edge labels are kept
    private func xDomain(_ bands: [ConsumptionBand]) -> ClosedRange<Double> {
        (bands.first?.lower ?? 0)...(bands.last?.upper ?? Self.width)
    }

    // every band edge while there are few bands, every other one beyond that;
    // the last band starts at the cap and has no upper edge to label
    private func speedTicks(_ bands: [ConsumptionBand]) -> [Double] {
        let domain = xDomain(bands)
        var edges = Array(stride(from: domain.lowerBound, through: domain.upperBound, by: Self.width))
        if bands.last?.lower == Self.cap { edges.removeLast() }
        guard edges.count > 8 else { return edges }
        return edges.filter { $0.truncatingRemainder(dividingBy: Self.width * 2) == 0 || $0 == Self.cap }
    }

    private func speedAxis(_ bands: [ConsumptionBand]) -> some AxisContent {
        // the cap is also where the band below it ends, so the plus waits for the last band
        let capped = bands.last?.lower == Self.cap
        let end = xDomain(bands).upperBound
        return AxisMarks(values: speedTicks(bands)) { value in
            AxisGridLine()
            if let speed = value.as(Double.self) {
                // the last edge's label hangs inward, or it is dropped for want of room
                AxisValueLabel(anchor: speed == end ? .topTrailing : .top) {
                    Text(verbatim: capped && speed == Self.cap ? "\(Int(speed))+" : "\(Int(speed))")
                }
            }
        }
    }
}
