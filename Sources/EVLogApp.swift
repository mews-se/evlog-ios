import SwiftUI

@main
struct EVLogApp: App {
    @Environment(\.scenePhase) private var scenePhase

    init() { Pref.splitUnits() }

    var body: some Scene {
        WindowGroup {
            RootView()
        }
        // back in the foreground the phone may be on another network
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { ServerCheck.shared.forget() }
        }
    }
}

// the keys and their defaults in one place. the literals were spread across five
// views, where the same key could pick up different defaults with nothing to say so
enum Pref {
    static let server = (key: "serverURL", value: "")
    static let grafana = (key: "grafanaURL", value: "")
    static let teslamate = (key: "teslamateURL", value: "")
    static let tessieToken = (key: "tessieToken", value: "")
    static let tessieTokenVerified = (key: "tessieTokenVerified", value: false)
    // the uk measures in miles but not in fahrenheit, so the degrees follow the
    // phone's own temperature setting rather than the measurement system
    static let distanceUnit = (key: "distanceUnit", value: Locale.current.measurementSystem == .metric ? "km" : "mi")
    static let temperatureUnit = (key: "temperatureUnit", value: UnitTemperature(forLocale: .current) == .fahrenheit ? "F" : "C")
    static let currency = (key: "currency", value: Locale.current.currency?.identifier ?? "USD")
    static let carID = (key: "carID", value: 1)
    static let timelinePeriod = (key: "timelinePeriod", value: TimelinePeriod.month.rawValue)
    static let demoMode = (key: "demoMode", value: false)
    static let visitedMapStyle = (key: "visitedMapStyle", value: VisitedView.MapStylePick.standard.rawValue)

    // up to 3.5 one setting covered both. a choice made there carries over; with none
    // stored the defaults above apply, as on a new install
    static func splitUnits() {
        let defaults = UserDefaults.standard
        guard let old = defaults.string(forKey: "units") else { return }
        defaults.set(old == "imperial" ? "mi" : "km", forKey: distanceUnit.key)
        defaults.set(old == "imperial" ? "F" : "C", forKey: temperatureUnit.key)
        defaults.removeObject(forKey: "units")
    }
}

struct RootView: View {
    @AppStorage(Pref.server.key) private var serverURL = Pref.server.value
    @AppStorage(Pref.carID.key) private var carID = Pref.carID.value

    // formatted strings read the choice outside SwiftUI's view state, so a change
    // rebuilds the tree the way the language picker used to
    @AppStorage(Pref.distanceUnit.key) private var distanceUnit = Pref.distanceUnit.value
    @AppStorage(Pref.temperatureUnit.key) private var temperatureUnit = Pref.temperatureUnit.value
    @AppStorage(Pref.currency.key) private var currency = Pref.currency.value
    @AppStorage(Pref.demoMode.key) private var demoMode = Pref.demoMode.value

    @State private var selection = 0
    @State private var overviewPath = NavigationPath()
    @State private var timelinePath = NavigationPath()
    @State private var statsPath = NavigationPath()

    var api: APIClient { APIClient(baseURL: serverURL) }

    var body: some View {
        TabView(selection: $selection) {
            DashboardView(api: api, carID: carID, path: $overviewPath)
                .tabItem { Label("Overview", systemImage: "gauge.with.dots.needle.50percent") }
                .tag(0)
            TimelineView(api: api, carID: carID, path: $timelinePath)
                .tabItem { Label("Timeline", systemImage: "calendar.day.timeline.left") }
                .tag(1)
            StatsView(api: api, carID: carID, path: $statsPath)
                .tabItem { Label("Statistics", systemImage: "chart.bar.fill") }
                .tag(2)
            SettingsView()
                .tabItem { Label("Settings", systemImage: "gearshape.fill") }
                .tag(3)
        }
        // switching tabs should land on the tab's root, not where you last stood
        .onChange(of: selection) { _, _ in
            overviewPath = NavigationPath()
            timelinePath = NavigationPath()
            statsPath = NavigationPath()
        }
        // flipping units, currency or demo rebuilds the tree so every view reloads its data
        .id("\(distanceUnit)|\(temperatureUnit)|\(currency)|\(demoMode)|\(serverURL.isEmpty)")
        .environment(\.locale, .app)
    }
}

enum OverviewRoute: Hashable {
    case visited(lat: Double?, lon: Double?)
    case software(version: String?)
    case batteryHealth
    case tyres
    case countries
    case country(CountryStat)
    case range(lat: Double?, lon: Double?, km: Double?)
}

enum StatsRoute: Hashable {
    case period(Date, StatsView.Granularity)
    case span(Date, Date)
    case day(Date)
    case charging
    case temperature
    case speed
    case records
    case destinations
    case destination(String)
    case place(String)
}

struct ErrorCard: View {
    let message: String
    let retry: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "wifi.exclamationmark")
                .font(.largeTitle)
                .foregroundStyle(.secondary)
            Text(verbatim: message)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            // trying again includes looking for the server again
            Button("Try again") {
                ServerCheck.shared.forget()
                retry()
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(32)
    }
}
