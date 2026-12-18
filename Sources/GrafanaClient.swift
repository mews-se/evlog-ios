import Foundation

struct TrackPoint {
    let date: Date
    let lat: Double
    let lon: Double
}

// the positions table is not reachable through teslamateapi — Grafana's datasource API (anonymous viewer) fills the gap
struct GrafanaClient {
    let baseURL: String
    var demo: Bool = Demo.isActive

    private var root: String {
        baseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/").union(.whitespacesAndNewlines))
    }

    private func endpoint(_ path: String) throws -> URL {
        if root.isEmpty { throw APIError.noGrafana }
        guard let url = URL(string: root + path) else { throw APIError.badURL }
        return url
    }

    // the one request shape every query shares - answers arrive as columns
    private func query(_ sql: String) async throws -> Data {
        let url = try endpoint("/api/ds/query")
        guard await ServerCheck.shared.reachable(root) else { throw APIError.unreachable }
        let uid = try await datasourceUID()
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "queries": [["refId": "A", "datasource": ["uid": uid], "rawSql": sql, "format": "table"]],
        ])
        let (data, response) = try await Net.session.data(for: request)
        try Self.checkStatus(response)
        return data
    }

    // TeslaMate ships Grafana with anonymous access off, and then every request gets a 401
    private static func checkStatus(_ response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) else { return }
        if http.statusCode == 401 || http.statusCode == 403 { throw APIError.grafanaRefused(http.statusCode) }
        throw APIError.http(http.statusCode)
    }

    // takes the same path as every query, so a pass means the views will get their data
    func test() async throws {
        _ = try await scalarText("select count(*)::text from cars")
    }

    func positions(carID: Int, condition: String, sampleSeconds: Int) async throws -> [TrackPoint] {
        // every demo period holds the same three weeks, so the condition carries nothing
        if demo { return Demo.trackPoints() }
        let sql = """
        select extract(epoch from date) as t, latitude, longitude from positions \
        where car_id = \(carID) and \(condition) \
        and mod(floor(extract(epoch from date))::bigint, \(sampleSeconds)) = 0 order by date
        """
        let decoded = try await JSONDecoder().decode(DSResponse.self, from: query(sql))
        guard let values = decoded.results["A"]?.frames.first?.data.values, values.count >= 3 else { return [] }

        let count = values.map(\.count).min() ?? 0
        var points: [TrackPoint] = []
        points.reserveCapacity(count)
        for i in 0..<count {
            guard let t = values[0][i], let lat = values[1][i], let lon = values[2][i] else { continue }
            points.append(TrackPoint(date: Date(timeIntervalSince1970: t), lat: lat, lon: lon))
        }
        return points
    }

    // marketing_name is only in the database, not in teslamateapi
    func marketingName(carID: Int) async throws -> String? {
        if demo { return Demo.marketingName }
        return try await scalarText("select marketing_name from cars where id = \(carID)")
    }

    // column-wise text answer - callers cast to text in the SQL
    func textColumns(_ sql: String) async throws -> [[String?]] {
        let decoded = try await JSONDecoder().decode(DSTextResponse.self, from: query(sql))
        return decoded.results["A"]?.frames.first?.data.values ?? []
    }

    func scalarText(_ sql: String) async throws -> String? {
        let value = try await textColumns(sql).first?.first ?? nil
        return value?.isEmpty == false ? value : nil
    }

    private func datasourceUID() async throws -> String {
        let url = try endpoint("/api/datasources")
        let (data, response) = try await Net.session.data(from: url)
        try Self.checkStatus(response)
        let sources = try JSONDecoder().decode([Datasource].self, from: data)
        guard let uid = sources.first(where: { $0.type.contains("postgres") })?.uid else {
            throw APIError.http(404)
        }
        return uid
    }
}

private struct Datasource: Decodable {
    let uid: String
    let type: String
}

private struct DSTextResponse: Decodable {
    let results: [String: DSTextResult]
}

private struct DSTextResult: Decodable {
    let frames: [DSTextFrame]
}

private struct DSTextFrame: Decodable {
    let data: DSTextData
}

private struct DSTextData: Decodable {
    let values: [[String?]]
}

private struct DSResponse: Decodable {
    let results: [String: DSResult]
}

private struct DSResult: Decodable {
    let frames: [DSFrame]
}

private struct DSFrame: Decodable {
    let data: DSData
}

private struct DSData: Decodable {
    let values: [[Double?]]
}
