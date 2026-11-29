import Foundation
import MapKit

struct Country: Identifiable, Hashable {
    let id = UUID()
    let name: String
    let flag: String
    let region: MKCoordinateRegion
    let continent: String

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }

    static func == (lhs: Country, rhs: Country) -> Bool {
        lhs.id == rhs.id
    }
}

struct MapPin: Identifiable {
    let id = UUID()
    var coordinate: CLLocationCoordinate2D
    var title: String
    var color: PinColor
}

enum PinColor: String, CaseIterable {
    case red = "Red"
    case blue = "Blue"
    case green = "Green"
    case orange = "Orange"
    case purple = "Purple"

    var color: Color {
        switch self {
        case .red: return .red
        case .blue: return .blue
        case .green: return .green
        case .orange: return .orange
        case .purple: return .purple
        }
    }

    var systemImage: String { "mappin.circle.fill" }
}

import SwiftUI

extension Country {
    static let all: [Country] = [
        // Europe
        Country(name: "France", flag: "🇫🇷",
                region: MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 46.6, longitude: 2.3),
                                           span: MKCoordinateSpan(latitudeDelta: 10, longitudeDelta: 10)),
                continent: "Europe"),
        Country(name: "Germany", flag: "🇩🇪",
                region: MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 51.2, longitude: 10.5),
                                           span: MKCoordinateSpan(latitudeDelta: 8, longitudeDelta: 8)),
                continent: "Europe"),
        Country(name: "Italy", flag: "🇮🇹",
                region: MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 41.9, longitude: 12.6),
                                           span: MKCoordinateSpan(latitudeDelta: 10, longitudeDelta: 10)),
                continent: "Europe"),
        Country(name: "Spain", flag: "🇪🇸",
                region: MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 40.4, longitude: -3.7),
                                           span: MKCoordinateSpan(latitudeDelta: 10, longitudeDelta: 10)),
                continent: "Europe"),
        Country(name: "Serbia", flag: "🇷🇸",
                region: MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 44.0, longitude: 21.0),
                                           span: MKCoordinateSpan(latitudeDelta: 5, longitudeDelta: 5)),
                continent: "Europe"),
        Country(name: "United Kingdom", flag: "🇬🇧",
                region: MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 55.4, longitude: -3.4),
                                           span: MKCoordinateSpan(latitudeDelta: 9, longitudeDelta: 9)),
                continent: "Europe"),
        Country(name: "Netherlands", flag: "🇳🇱",
                region: MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 52.4, longitude: 5.3),
                                           span: MKCoordinateSpan(latitudeDelta: 4, longitudeDelta: 4)),
                continent: "Europe"),
        Country(name: "Portugal", flag: "🇵🇹",
                region: MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 39.6, longitude: -8.0),
                                           span: MKCoordinateSpan(latitudeDelta: 6, longitudeDelta: 6)),
                continent: "Europe"),
        Country(name: "Greece", flag: "🇬🇷",
                region: MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 38.5, longitude: 23.8),
                                           span: MKCoordinateSpan(latitudeDelta: 8, longitudeDelta: 8)),
                continent: "Europe"),
        Country(name: "Sweden", flag: "🇸🇪",
                region: MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 62.0, longitude: 16.5),
                                           span: MKCoordinateSpan(latitudeDelta: 14, longitudeDelta: 14)),
                continent: "Europe"),

        // Americas
        Country(name: "United States", flag: "🇺🇸",
                region: MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 39.5, longitude: -98.4),
                                           span: MKCoordinateSpan(latitudeDelta: 40, longitudeDelta: 55)),
                continent: "Americas"),
        Country(name: "Canada", flag: "🇨🇦",
                region: MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 60.0, longitude: -96.0),
                                           span: MKCoordinateSpan(latitudeDelta: 40, longitudeDelta: 60)),
                continent: "Americas"),
        Country(name: "Brazil", flag: "🇧🇷",
                region: MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: -14.2, longitude: -51.9),
                                           span: MKCoordinateSpan(latitudeDelta: 35, longitudeDelta: 35)),
                continent: "Americas"),
        Country(name: "Argentina", flag: "🇦🇷",
                region: MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: -38.4, longitude: -63.6),
                                           span: MKCoordinateSpan(latitudeDelta: 30, longitudeDelta: 20)),
                continent: "Americas"),
        Country(name: "Mexico", flag: "🇲🇽",
                region: MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 23.6, longitude: -102.6),
                                           span: MKCoordinateSpan(latitudeDelta: 20, longitudeDelta: 20)),
                continent: "Americas"),

        // Asia
        Country(name: "Japan", flag: "🇯🇵",
                region: MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 36.2, longitude: 138.3),
                                           span: MKCoordinateSpan(latitudeDelta: 16, longitudeDelta: 16)),
                continent: "Asia"),
        Country(name: "China", flag: "🇨🇳",
                region: MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 35.9, longitude: 104.2),
                                           span: MKCoordinateSpan(latitudeDelta: 40, longitudeDelta: 40)),
                continent: "Asia"),
        Country(name: "India", flag: "🇮🇳",
                region: MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 20.6, longitude: 79.1),
                                           span: MKCoordinateSpan(latitudeDelta: 28, longitudeDelta: 28)),
                continent: "Asia"),
        Country(name: "South Korea", flag: "🇰🇷",
                region: MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 36.6, longitude: 127.9),
                                           span: MKCoordinateSpan(latitudeDelta: 5, longitudeDelta: 5)),
                continent: "Asia"),
        Country(name: "Turkey", flag: "🇹🇷",
                region: MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 38.9, longitude: 35.2),
                                           span: MKCoordinateSpan(latitudeDelta: 12, longitudeDelta: 18)),
                continent: "Asia"),

        // Africa
        Country(name: "Egypt", flag: "🇪🇬",
                region: MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 26.8, longitude: 30.8),
                                           span: MKCoordinateSpan(latitudeDelta: 18, longitudeDelta: 18)),
                continent: "Africa"),
        Country(name: "Nigeria", flag: "🇳🇬",
                region: MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 9.1, longitude: 8.7),
                                           span: MKCoordinateSpan(latitudeDelta: 12, longitudeDelta: 12)),
                continent: "Africa"),
        Country(name: "South Africa", flag: "🇿🇦",
                region: MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: -28.5, longitude: 24.7),
                                           span: MKCoordinateSpan(latitudeDelta: 16, longitudeDelta: 16)),
                continent: "Africa"),

        // Oceania
        Country(name: "Australia", flag: "🇦🇺",
                region: MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: -25.3, longitude: 133.8),
                                           span: MKCoordinateSpan(latitudeDelta: 38, longitudeDelta: 38)),
                continent: "Oceania"),
        Country(name: "New Zealand", flag: "🇳🇿",
                region: MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: -40.9, longitude: 174.9),
                                           span: MKCoordinateSpan(latitudeDelta: 16, longitudeDelta: 10)),
                continent: "Oceania"),
    ]

    static var continents: [String] {
        Array(Set(all.map { $0.continent })).sorted()
    }

    static func countries(for continent: String) -> [Country] {
        all.filter { $0.continent == continent }.sorted { $0.name < $1.name }
    }
}
