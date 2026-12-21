import Foundation

/// A friend saved on this device: the last verified card plus local settings.
nonisolated struct Friend: Codable, Identifiable, Equatable, Sendable {
    var id: String { sharerID }
    let sharerID: String
    /// Raw P-256 public key, trusted on first use.
    var publicKey: Data
    var nickname: String?
    var addedAt: Date
    var lastReceivedAt: Date
    var card: TravelCardPayload
    let safetyCode: String

    enum CodingKeys: String, CodingKey {
        case sharerID, publicKey, nickname, addedAt, lastReceivedAt, card
    }

    init(
        sharerID: String,
        publicKey: Data,
        nickname: String?,
        addedAt: Date,
        lastReceivedAt: Date,
        card: TravelCardPayload
    ) {
        self.sharerID = sharerID
        self.publicKey = publicKey
        self.nickname = nickname
        self.addedAt = addedAt
        self.lastReceivedAt = lastReceivedAt
        self.card = card
        self.safetyCode = TravelCardCrypto.safetyCode(forPublicKey: publicKey)
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            sharerID: try c.decode(String.self, forKey: .sharerID),
            publicKey: try c.decode(Data.self, forKey: .publicKey),
            nickname: try c.decodeIfPresent(String.self, forKey: .nickname),
            addedAt: try c.decode(Date.self, forKey: .addedAt),
            lastReceivedAt: try c.decode(Date.self, forKey: .lastReceivedAt),
            card: try c.decode(TravelCardPayload.self, forKey: .card)
        )
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(sharerID, forKey: .sharerID)
        try c.encode(publicKey, forKey: .publicKey)
        try c.encodeIfPresent(nickname, forKey: .nickname)
        try c.encode(addedAt, forKey: .addedAt)
        try c.encode(lastReceivedAt, forKey: .lastReceivedAt)
        try c.encode(card, forKey: .card)
    }

    var name: String {
        let trimmed = nickname?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? card.displayName : trimmed
    }

    static func normalizedNickname(_ nickname: String?) -> String? {
        let trimmed = nickname?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : String(trimmed.prefix(TravelCardLimits.displayNameLength))
    }
}

/// Result of checking a received card against the saved friends.
enum TravelCardReceipt {
    case ownCard
    case new(sameName: [Friend])
    case update(existing: Friend)
    case unchanged(existing: Friend)
    case older(existing: Friend)
}
