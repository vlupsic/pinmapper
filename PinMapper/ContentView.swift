import SwiftUI

struct ContentView: View {
    @State private var searchText = ""
    @State private var selectedCountry: Country? = nil
    @State private var showMap = false

    var filteredCountries: [Country] {
        if searchText.isEmpty { return Country.all.sorted { $0.name < $1.name } }
        return Country.all.filter { $0.name.localizedCaseInsensitiveContains(searchText) }.sorted { $0.name < $1.name }
    }

    var groupedByContinent: [String: [Country]] {
        Dictionary(grouping: filteredCountries, by: { $0.continent })
    }

    var sortedContinents: [String] {
        groupedByContinent.keys.sorted()
    }

    var body: some View {
        NavigationStack {
            ZStack {
                // Background
                Color(uiColor: UIColor.systemGroupedBackground)
                    .ignoresSafeArea()

                VStack(spacing: 0) {
                    // Hero header
                    VStack(alignment: .leading, spacing: 6) {
                        Text("PinMapper")
                            .font(.system(size: 34, weight: .bold, design: .rounded))
                            .foregroundStyle(
                                LinearGradient(colors: [Color(hex: "#1a6eff"), Color(hex: "#6e3bff")],
                                               startPoint: .leading, endPoint: .trailing)
                            )
                        Text("Pick a country and place your pins")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .padding(.bottom, 12)

                    // Search bar
                    HStack(spacing: 10) {
                        Image(systemName: "magnifyingglass")
                            .foregroundColor(.secondary)
                            .font(.system(size: 15))
                        TextField("Search countries…", text: $searchText)
                            .font(.system(size: 16))
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 11)
                    .background(Color(uiColor: UIColor.systemBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .shadow(color: Color.black.opacity(0.06), radius: 4, x: 0, y: 2)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 16)

                    // Country list
                    ScrollView {
                        LazyVStack(spacing: 0, pinnedViews: [.sectionHeaders]) {
                            ForEach(sortedContinents, id: \.self) { continent in
                                Section {
                                    ForEach(groupedByContinent[continent] ?? []) { country in
                                        CountryRow(country: country,
                                                   isSelected: selectedCountry == country)
                                            .onTapGesture {
                                                withAnimation(.spring(response: 0.3)) {
                                                    selectedCountry = country
                                                }
                                            }
                                    }
                                } header: {
                                    ContinentHeader(title: continent)
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, selectedCountry != nil ? 100 : 24)
                    }
                }
            }
            .navigationBarHidden(true)
            .overlay(alignment: .bottom) {
                if let country = selectedCountry {
                    ProceedButton(country: country) {
                        showMap = true
                    }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .navigationDestination(isPresented: $showMap) {
                if let country = selectedCountry {
                    MapView(country: country)
                }
            }
        }
    }
}

// MARK: - Continent Header
struct ContinentHeader: View {
    let title: String

    var body: some View {
        Text(title.uppercased())
            .font(.system(size: 11, weight: .semibold))
            .foregroundColor(.secondary)
            .tracking(1.2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4)
            .padding(.vertical, 8)
            .background(Color(uiColor: UIColor.systemGroupedBackground))
    }
}

// MARK: - Country Row
struct CountryRow: View {
    let country: Country
    let isSelected: Bool

    var body: some View {
        HStack(spacing: 14) {
            Text(country.flag)
                .font(.system(size: 30))
                .frame(width: 44, height: 44)
                .background(Color(uiColor: UIColor.secondarySystemGroupedBackground))
                .clipShape(RoundedRectangle(cornerRadius: 10))

            Text(country.name)
                .font(.system(size: 16, weight: .medium))
                .foregroundColor(.primary)

            Spacer()

            if isSelected {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundColor(Color(hex: "#1a6eff"))
                    .font(.system(size: 20))
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(isSelected
                      ? Color(hex: "#1a6eff").opacity(0.08)
                      : Color(uiColor: UIColor.systemBackground))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(isSelected ? Color(hex: "#1a6eff").opacity(0.35) : Color.clear, lineWidth: 1.5)
        )
        .padding(.vertical, 2)
        .animation(.spring(response: 0.3), value: isSelected)
    }
}

// MARK: - Proceed Button
struct ProceedButton: View {
    let country: Country
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Text(country.flag)
                    .font(.system(size: 20))
                Text("Explore \(country.name)")
                    .font(.system(size: 17, weight: .semibold))
                Spacer()
                Image(systemName: "arrow.right.circle.fill")
                    .font(.system(size: 22))
            }
            .foregroundColor(.white)
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
            .background(
                LinearGradient(colors: [Color(hex: "#1a6eff"), Color(hex: "#6e3bff")],
                               startPoint: .leading, endPoint: .trailing)
            )
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .shadow(color: Color(hex: "#1a6eff").opacity(0.4), radius: 12, x: 0, y: 6)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 32)
    }
}

// MARK: - Hex Color Extension
extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3:
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6:
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8:
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (255, 0, 0, 0)
        }
        self.init(.sRGB,
                  red: Double(r) / 255,
                  green: Double(g) / 255,
                  blue: Double(b) / 255,
                  opacity: Double(a) / 255)
    }
}
