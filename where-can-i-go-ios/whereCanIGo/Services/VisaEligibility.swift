import Foundation

nonisolated struct VisaEligibility: Equatable, Sendable {
    let category: VisaCategory
    let sourceVisa: PersonalVisa?

    init(countryCode: String,
         defaultCategory: VisaCategory,
         personalVisas: [PersonalVisa],
         date: Date = Date(),
         calendar: Calendar = .current) {
        if defaultCategory == .visaFree {
            category = .visaFree
            sourceVisa = nil
            return
        }

        let normalized = countryCode.uppercased()
        sourceVisa = personalVisas
            .filter { $0.covers(normalized) && $0.isValid(on: date, calendar: calendar) }
            .min { first, second in
                let firstIsDirect = first.countryCode == normalized
                let secondIsDirect = second.countryCode == normalized
                if firstIsDirect != secondIsDirect { return firstIsDirect }
                if first.expiryDate != second.expiryDate { return first.expiryDate > second.expiryDate }
                return first.id.uuidString < second.id.uuidString
            }
        category = sourceVisa == nil ? defaultCategory : .myVisa
    }

    var isAccessible: Bool {
        category == .visaFree || category == .visaOnArrival || category == .myVisa
    }
}