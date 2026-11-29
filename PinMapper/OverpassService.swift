import Foundation
import CoreLocation

// MARK: - Overpass API Response Models

private struct OverpassResponse: Decodable {
    let elements: [OverpassElement]
}

private struct OverpassElement: Decodable {
    let type: String
    let id: Int
    let lat: Double?
    let lon: Double?
    let center: OverpassCenter?
    let tags: [String: String]?
}

private struct OverpassCenter: Decodable {
    let lat: Double
    let lon: Double
}

// MARK: - Bosch Location Model

struct BoschLocation: Identifiable {
    let id: Int               // OSM element id
    let coordinate: CLLocationCoordinate2D
    let name: String
    let type: BoschLocationType
    let address: String?
    let phone: String?
    let website: String?
    let openingHours: String?
}

enum BoschLocationType: String {
    case service    = "Service Center"
    case dealer     = "Dealer"
    case office     = "Office"
    case factory    = "Factory / Plant"
    case store      = "Store"
    case other      = "Bosch Location"

    var systemImage: String {
        switch self {
        case .service:  return "wrench.and.screwdriver.fill"
        case .dealer:   return "car.fill"
        case .office:   return "building.2.fill"
        case .factory:  return "building.columns.fill"
        case .store:    return "bag.fill"
        case .other:    return "mappin.circle.fill"
        }
    }
}

// MARK: - Service

enum OverpassError: Error, LocalizedError {
    case networkError(Error)
    case badResponse(Int)
    case decodingError(Error)
    case noResults

    var errorDescription: String? {
        switch self {
        case .networkError(let e): return "Network error: \(e.localizedDescription)"
        case .badResponse(let code): return "Server returned status \(code)"
        case .decodingError(let e): return "Could not parse response: \(e.localizedDescription)"
        case .noResults: return "No Bosch locations found in OSM for this country"
        }
    }
}

final class OverpassService {
    static let shared = OverpassService()

    // Overpass API public endpoint (no key required)
    private let endpoint = URL(string: "https://overpass-api.de/api/interpreter")!

    /// Fetch all Bosch-related locations in the given ISO 3166-1 alpha-2 country code.
    func fetchBoschLocations(countryCode: String) async throws -> [BoschLocation] {
        let query = buildQuery(countryCode: countryCode)
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = "data=\(query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? query)"
            .data(using: .utf8)
        request.timeoutInterval = 30

        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw OverpassError.networkError(error)
        }

        if let http = response as? HTTPURLResponse, http.statusCode != 200 {
            throw OverpassError.badResponse(http.statusCode)
        }

        let decoded: OverpassResponse
        do {
            decoded = try JSONDecoder().decode(OverpassResponse.self, from: data)
        } catch {
            throw OverpassError.decodingError(error)
        }

        let locations = decoded.elements.compactMap { parseElement($0) }
        return locations
    }

    // MARK: - Query Builder

    /// Builds an Overpass QL query that finds nodes, ways, and relations
    /// where the name contains "Bosch" (case-insensitive) in the given country.
    private func buildQuery(countryCode: String) -> String {
        // area lookup by ISO 3166-1 code, then search nodes/ways/relations within
        return """
        [out:json][timeout:25];
        area["ISO3166-1"="\(countryCode.uppercased())"]->.searchArea;
        (
          node["name"~"Bosch",i](area.searchArea);
          way["name"~"Bosch",i](area.searchArea);
          relation["name"~"Bosch",i](area.searchArea);
        );
        out center tags;
        """
    }

    // MARK: - Element Parser

    private func parseElement(_ element: OverpassElement) -> BoschLocation? {
        // Resolve coordinate — nodes have lat/lon directly; ways/relations use center
        let lat: Double
        let lon: Double

        if let elLat = element.lat, let elLon = element.lon {
            lat = elLat
            lon = elLon
        } else if let center = element.center {
            lat = center.lat
            lon = center.lon
        } else {
            return nil // can't place without coordinates
        }

        let tags = element.tags ?? [:]

        // Filter: must contain "Bosch" in the name
        let name = tags["name"] ?? tags["name:en"] ?? "Bosch"
        guard name.localizedCaseInsensitiveContains("Bosch") else { return nil }

        let type = resolveType(tags: tags)

        // Build a human-readable address from OSM addr:* tags
        let addressParts = [
            tags["addr:street"].map { street in
                let num = tags["addr:housenumber"].map { " \($0)" } ?? ""
                return street + num
            },
            tags["addr:city"],
            tags["addr:postcode"]
        ].compactMap { $0 }
        let address = addressParts.isEmpty ? nil : addressParts.joined(separator: ", ")

        return BoschLocation(
            id: element.id,
            coordinate: CLLocationCoordinate2D(latitude: lat, longitude: lon),
            name: name,
            type: type,
            address: address,
            phone: tags["phone"] ?? tags["contact:phone"],
            website: tags["website"] ?? tags["contact:website"] ?? tags["url"],
            openingHours: tags["opening_hours"]
        )
    }

    private func resolveType(tags: [String: String]) -> BoschLocationType {
        let amenity   = tags["amenity"]?.lowercased() ?? ""
        let shop      = tags["shop"]?.lowercased() ?? ""
        let office    = tags["office"]?.lowercased() ?? ""
        let landuse   = tags["landuse"]?.lowercased() ?? ""
        let building  = tags["building"]?.lowercased() ?? ""
        let name      = (tags["name"] ?? "").lowercased()

        if name.contains("service") || amenity == "car_repair" || amenity == "electronics_repair" {
            return .service
        }
        if landuse == "industrial" || building == "industrial" || name.contains("plant") || name.contains("werk") || name.contains("factory") {
            return .factory
        }
        if office == "company" || office == "yes" || name.contains("office") || name.contains("gmbh") || name.contains("d.o.o") {
            return .office
        }
        if shop == "car" || shop == "electronics" || shop == "hardware" || name.contains("dealer") {
            return .dealer
        }
        if shop.isEmpty == false {
            return .store
        }
        return .other
    }
}

// MARK: - ISO Country Code Map

extension Country {
    /// ISO 3166-1 alpha-2 code used by the Overpass area lookup
    var isoCode: String {
        switch name {
        case "France":        return "FR"
        case "Germany":       return "DE"
        case "Italy":         return "IT"
        case "Spain":         return "ES"
        case "Serbia":        return "RS"
        case "United Kingdom":return "GB"
        case "Netherlands":   return "NL"
        case "Portugal":      return "PT"
        case "Greece":        return "GR"
        case "Sweden":        return "SE"
        case "United States": return "US"
        case "Canada":        return "CA"
        case "Brazil":        return "BR"
        case "Argentina":     return "AR"
        case "Mexico":        return "MX"
        case "Japan":         return "JP"
        case "China":         return "CN"
        case "India":         return "IN"
        case "South Korea":   return "KR"
        case "Turkey":        return "TR"
        case "Egypt":         return "EG"
        case "Nigeria":       return "NG"
        case "South Africa":  return "ZA"
        case "Australia":     return "AU"
        case "New Zealand":   return "NZ"
        default:              return ""
        }
    }
}
