import Foundation

/// Coarse continent grouping used only for the travel-summary "continents" stat.
nonisolated enum Continent: String, CaseIterable, Sendable {
    case africa        = "Africa"
    case asia          = "Asia"
    case europe        = "Europe"
    case northAmerica  = "North America"
    case southAmerica  = "South America"
    case oceania       = "Oceania"

    /// Continent for an ISO3 country code, if known.
    static func of(_ iso3: String) -> Continent? {
        lookup[iso3.uppercased()]
    }

    /// Localized display name for filter pills and labels.
    var localizedTitle: String {
        switch self {
        case .africa: String(localized: "Africa")
        case .asia: String(localized: "Asia")
        case .europe: String(localized: "Europe")
        case .northAmerica: String(localized: "North America")
        case .southAmerica: String(localized: "South America")
        case .oceania: String(localized: "Oceania")
        }
    }

    private static let lookup: [String: Continent] = {
        var map: [String: Continent] = [:]
        func add(_ continent: Continent, _ codes: [String]) {
            for code in codes { map[code] = continent }
        }

        add(.africa, ["DZA","AGO","BEN","BWA","BFA","BDI","CPV","CMR","CAF","TCD","COM","COG","COD","DJI","EGY","GNQ","ERI","SWZ","ETH","GAB","GMB","GHA","GIN","GNB","CIV","KEN","LSO","LBR","LBY","MDG","MWI","MLI","MRT","MUS","MAR","MOZ","MYT","NAM","NER","NGA","REU","RWA","STP","SEN","SYC","SHN","SLE","SOM","ZAF","SSD","SDN","TZA","TGO","TUN","UGA","ZMB","ZWE"])

        add(.asia, ["AFG","ARM","AZE","BHR","BGD","BTN","BRN","KHM","CHN","CYP","GEO","HKG","IND","IDN","IRN","IRQ","ISR","JPN","JOR","KAZ","KWT","KGZ","LAO","LBN","MAC","MYS","MDV","MNG","MMR","NPL","PRK","OMN","PAK","PSE","PHL","QAT","SAU","SGP","KOR","LKA","SYR","TWN","TJK","THA","TLS","TUR","TKM","ARE","UZB","VNM","YEM"])

        add(.europe, ["ALB","AND","AUT","BLR","BEL","BIH","BGR","HRV","CZE","DNK","EST","FIN","FRA","FRO","DEU","GIB","GRC","HUN","ISL","IRL","ITA","XKX","LVA","LIE","LTU","LUX","MLT","MDA","MCO","MNE","NLD","MKD","NOR","POL","PRT","ROU","RUS","SMR","SRB","SVK","SVN","ESP","SWE","CHE","UKR","GBR","VAT"])

        add(.northAmerica, ["ABW","AIA","ATG","BES","BHS","BLM","BLZ","BMU","BRB","CAN","CRI","CUB","CUW","DMA","DOM","SLV","GLP","GRD","GRL","GTM","HTI","HND","JAM","MAF","MEX","MSR","MTQ","NIC","PAN","KNA","LCA","SPM","SXM","TCA","TTO","USA","VCT","VGB"])

        add(.southAmerica, ["ARG","BOL","BRA","CHL","COL","ECU","FLK","GUF","GUY","PRY","PER","SUR","URY","VEN"])

        add(.oceania, ["AUS","COK","FJI","KIR","MHL","FSM","MNP","NCL","NIU","NRU","NZL","PLW","PNG","PYF","WSM","SLB","TON","TUV","VUT","WLF"])

        return map
    }()
}
