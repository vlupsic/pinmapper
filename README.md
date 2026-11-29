# PinMapper

An iOS app built with SwiftUI and MapKit. You pick a country, drop your own color-coded pins on the map, and load **Bosch locations** in that country (service centers, dealers, offices, plants and stores) live from **OpenStreetMap** through the Overpass API.

## Features

- **Country picker**: 25 countries grouped by continent. The map opens centered on the chosen country.
- **Custom pins**: tap anywhere on the map to drop a pin, then give it a title and one of several colors. Pins can be edited, deleted, and browsed in a list sheet that jumps to them on the map.
- **Bosch locations from OSM**: an Overpass QL query finds nodes, ways and relations whose name contains "Bosch" inside the country's ISO-3166 area. Each result is classified by type (service, dealer, office, factory, store) and shows its address, phone, website and opening hours when OSM has them.
- Async/await networking with typed errors (bad response, decoding error, no results).

## Tech stack

Swift · SwiftUI · MapKit (`MKMapView` through `UIViewRepresentable`, with a custom tap-gesture coordinator) · async/await · Overpass API (OpenStreetMap)

## Project layout

```
PinMapper/
├── PinMapperApp.swift      # app entry point
├── ContentView.swift       # continent / country picker
├── MapView.swift           # map, pin editor, pin list, location details
├── Models.swift            # Country, MapPin, PinColor
└── OverpassService.swift   # Overpass QL query + response parsing
```

## Running

Open `PinMapper.xcodeproj` in Xcode 15+ and run it on an iOS simulator or device. No API key is needed, because Overpass is a free public endpoint.

---

*Personal project. Not affiliated with Robert Bosch GmbH. Location data © OpenStreetMap contributors (ODbL).*
