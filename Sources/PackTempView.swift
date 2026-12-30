import Charts
import SwiftUI

// celsius, the coldest and the warmest module of the battery
struct PackTemp: Identifiable {
    let date: Date
    let low: Double
    let high: Double

    var id: Date { date }
}

// sits under the charge curve and follows the same finger. a chart of its own, since
// degrees have no business on an axis that counts kilowatts and percent
struct PackTempCurve: View {
    let samples: [Sample]
    let span: ClosedRange<Date>
    @Binding var selection: Date?
    // the charge curve's own sample, so both charts are read at the same moment
    var marked: Date?

    struct Sample: Identifiable {
        let temp: PackTemp
        let part: Int

        var id: Date { temp.date }
    }

    // the band breaks where nothing was heard from the car. a long stretch is read at
    // wider steps, so what counts as silence grows with it.
    // Tessie repeats the last reading until the car sends a new one, so a car that wakes
    // up opens with the temperature it fell asleep at. that takes two or three minutes to
    // pass and can be ten degrees off, which is why the repeats are left out
    static func build(_ temps: [PackTemp], over span: ClosedRange<Date>) -> [Sample] {
        let silence = max(900, span.upperBound.timeIntervalSince(span.lowerBound) / 50)
        var samples: [Sample] = []
        var part = 0
        var last: PackTemp?
        var woke: PackTemp?
        for temp in temps.sorted(by: { $0.date < $1.date }) {
            if let last {
                let step = temp.date.timeIntervalSince(last.date)
                guard step > 0 else { continue }
                if step > silence {
                    part += 1
                    woke = temp
                }
            } else {
                woke = temp
            }
            last = temp
            if let first = woke {
                if temp.low == first.low, temp.high == first.high,
                   temp.date.timeIntervalSince(first.date) < 300 { continue }
                woke = nil
            }
            if span.contains(temp.date) { samples.append(Sample(temp: temp, part: part)) }
        }
        return samples
    }

    private var reading: PackTemp? {
        guard let marked else { return nil }
        return samples.min {
            abs($0.temp.date.timeIntervalSince(marked)) < abs($1.temp.date.timeIntervalSince(marked))
        }?.temp
    }

    // room above and below, or half a degree of drift overnight fills the whole height
    private var scale: ClosedRange<Double> {
        let low = samples.map(\.temp.low).min() ?? 0
        let high = samples.map(\.temp.high).max() ?? 0
        return Units.temperature(low - 3)...Units.temperature(high + 3)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Battery temperature")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                if let reading {
                    (Text(verbatim: Fmt.time(reading.date)).foregroundColor(.secondary)
                        + Text(verbatim: " · " + Fmt.tempSpan(reading)).foregroundColor(.orange))
                        .font(.caption.weight(.medium).monospacedDigit())
                } else if let first = samples.first, let last = samples.last {
                    Text(verbatim: Fmt.tempSpan(first.temp) + " → " + Fmt.tempSpan(last.temp))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Chart {
                ForEach(samples) { sample in
                    AreaMark(x: .value("Time", sample.temp.date),
                             yStart: .value("Coldest" as String, Units.temperature(sample.temp.low)),
                             yEnd: .value("Warmest" as String, Units.temperature(sample.temp.high)),
                             series: .value("Series" as String, "Band-\(sample.part)"))
                        .foregroundStyle(.orange.opacity(0.3))
                    LineMark(x: .value("Time", sample.temp.date),
                             y: .value("Coldest" as String, Units.temperature(sample.temp.low)),
                             series: .value("Series" as String, "Low-\(sample.part)"))
                        .foregroundStyle(.orange)
                        .lineStyle(StrokeStyle(lineWidth: 1.5))
                    LineMark(x: .value("Time", sample.temp.date),
                             y: .value("Warmest" as String, Units.temperature(sample.temp.high)),
                             series: .value("Series" as String, "High-\(sample.part)"))
                        .foregroundStyle(.orange)
                        .lineStyle(StrokeStyle(lineWidth: 1.5))
                }
                if let marked {
                    RuleMark(x: .value("Selected" as String, marked))
                        .foregroundStyle(.secondary.opacity(0.6))
                        .lineStyle(StrokeStyle(lineWidth: 1))
                }
            }
            .chartXSelection(value: $selection)
            .chartXScale(domain: span)
            .chartYScale(domain: scale)
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 4)) {
                    AxisValueLabel(format: span.upperBound.timeIntervalSince(span.lowerBound) > 24 * 3600
                        ? .dateTime.weekday(.abbreviated).hour() : .dateTime.hour().minute())
                }
            }
            .chartYAxis {
                AxisMarks(values: .automatic(desiredCount: 4)) { value in
                    AxisGridLine()
                    AxisValueLabel {
                        if let degrees = value.as(Double.self) {
                            Text(verbatim: "\(Int(degrees.rounded()))°")
                        }
                    }
                }
            }
            .frame(height: 110)
            Text("From the coldest to the warmest module, via Tessie.")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
    }
}
