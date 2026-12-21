import CryptoKit
import Foundation
import UIKit
import XCTest
@testable import whereCanIGo

final class TravelCardAndFriendStoreTests: XCTestCase {
    private func makeJPEGData(color: UIColor = .systemBlue) -> Data {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 8, height: 8))
        let image = renderer.image { ctx in
            color.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
        }
        return image.jpegData(compressionQuality: 0.8)!
    }

    private func makePayload(
        key: P256.Signing.PrivateKey,
        revision: Int64 = 100,
        displayName: String = "Alex",
        photo: Data? = nil,
        been: [TravelCardVisit]? = [TravelCardVisit(countryCode: "JPN", startDate: "2026-04-01", endDate: "2026-04-03", days: 3, location: "Tokyo", purpose: "leisure")],
        wishlist: [TravelCardPlan]? = nil,
        shared: TravelCardShared = TravelCardShared(photo: false, been: TravelCardFields(dates: false, length: false, location: false, purpose: false), wishlist: nil)
    ) -> TravelCardPayload {
        TravelCardPayload(
            sharerID: TravelCardCrypto.sharerID(forPublicKey: key.publicKey.rawRepresentation),
            cardRevision: revision,
            createdAt: BackupTimestamp.string(from: Date(timeIntervalSince1970: 1_760_000_000)),
            displayName: displayName,
            photo: photo,
            been: been,
            wishlist: wishlist,
            shared: shared
        )
    }

    func testSignVerifyRejectsTamperingWrongKeyInvalidVersionAndStripsUnsharedFields() throws {
        let keyA = P256.Signing.PrivateKey()
        let keyB = P256.Signing.PrivateKey()

        // Valid card strips unshared fields & bidi/control characters.
        let payload = makePayload(
            key: keyA,
            displayName: "Alex\u{202E}Test\n",
            been: [TravelCardVisit(countryCode: "JPN", startDate: "2026-04-01", endDate: "2026-04-03", days: 3, location: "Secret\u{202E}Loc", purpose: "leisure")],
            shared: TravelCardShared(photo: false, been: TravelCardFields(dates: false, length: false, location: true, purpose: false), wishlist: nil)
        )
        let envelope = try TravelCardEnvelope.make(payload: payload, signingKey: keyA)
        let verified = try TravelCardEnvelope.decodeAndVerify(envelope.encodedData())
        XCTAssertEqual(verified.payload.displayName, "AlexTest")
        XCTAssertNil(verified.payload.been?.first?.startDate)
        XCTAssertNil(verified.payload.been?.first?.days)
        XCTAssertNil(verified.payload.been?.first?.purpose)
        XCTAssertEqual(verified.payload.been?.first?.location, "SecretLoc")

        // Tampered payload bytes fail signature verification.
        var tamperedPayload = envelope
        tamperedPayload.payload = Data("{}".utf8)
        XCTAssertThrowsError(try TravelCardEnvelope.decodeAndVerify(tamperedPayload.encodedData())) { error in
            XCTAssertEqual(error as? TravelCardError, .invalidSignature)
        }

        // Wrong public key fails signature verification.
        var wrongKey = envelope
        wrongKey.publicKey = keyB.publicKey.rawRepresentation
        XCTAssertThrowsError(try TravelCardEnvelope.decodeAndVerify(wrongKey.encodedData())) { error in
            XCTAssertEqual(error as? TravelCardError, .invalidSignature)
        }

        // schemaVersion <= 0 rejected as not a travel card; future version rejected as unsupportedVersion.
        var zeroVersion = envelope
        zeroVersion.schemaVersion = 0
        XCTAssertThrowsError(try TravelCardEnvelope.decodeAndVerify(zeroVersion.encodedData())) { error in
            XCTAssertEqual(error as? TravelCardError, .notATravelCard)
        }

        var futureVersion = envelope
        futureVersion.schemaVersion = 9
        XCTAssertThrowsError(try TravelCardEnvelope.decodeAndVerify(futureVersion.encodedData())) { error in
            XCTAssertEqual(error as? TravelCardError, .unsupportedVersion(9))
        }
    }

    @MainActor
    func testFriendStoreReceiptsSaveMergeAndLoadErrorGuard() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let fileURL = dir.appendingPathComponent("friends.json")
        let store = FriendStore(fileURL: fileURL)
        let friendKey = P256.Signing.PrivateKey()
        let ownKey = P256.Signing.PrivateKey()
        let ownID = TravelCardCrypto.sharerID(forPublicKey: ownKey.publicKey.rawRepresentation)

        let cardV10 = try TravelCardEnvelope.decodeAndVerify(
            TravelCardEnvelope.make(payload: makePayload(key: friendKey, revision: 10), signingKey: friendKey).encodedData()
        )
        let ownCard = try TravelCardEnvelope.decodeAndVerify(
            TravelCardEnvelope.make(payload: makePayload(key: ownKey, revision: 1), signingKey: ownKey).encodedData()
        )

        if case .ownCard = store.receipt(for: ownCard, ownSharerID: ownID) {} else {
            XCTFail("Expected .ownCard")
        }
        if case .new = store.receipt(for: cardV10, ownSharerID: ownID) {} else {
            XCTFail("Expected .new")
        }

        let saved = try store.save(cardV10, now: Date(timeIntervalSince1970: 1_760_000_000))
        try store.setNickname("Bestie", for: saved.sharerID)

        let cardV9 = try TravelCardEnvelope.decodeAndVerify(
            TravelCardEnvelope.make(payload: makePayload(key: friendKey, revision: 9), signingKey: friendKey).encodedData()
        )
        let cardV11 = try TravelCardEnvelope.decodeAndVerify(
            TravelCardEnvelope.make(payload: makePayload(key: friendKey, revision: 11, displayName: "Alexander"), signingKey: friendKey).encodedData()
        )

        if case .older = store.receipt(for: cardV9, ownSharerID: ownID) {} else { XCTFail("Expected .older") }
        if case .unchanged = store.receipt(for: cardV10, ownSharerID: ownID) {} else { XCTFail("Expected .unchanged") }
        if case .update = store.receipt(for: cardV11, ownSharerID: ownID) {} else { XCTFail("Expected .update") }

        // Saving older revision is a no-op.
        _ = try store.save(cardV9)
        XCTAssertEqual(store.friend(id: saved.sharerID)?.card.cardRevision, 10)

        // Merge with newer card preserves local nickname.
        let incomingFriend = Friend(
            sharerID: cardV11.sharerID,
            publicKey: cardV11.publicKey,
            nickname: "RemoteNick",
            addedAt: Date(timeIntervalSince1970: 1_760_000_000),
            lastReceivedAt: Date(timeIntervalSince1970: 1_760_000_100),
            card: cardV11.payload
        )
        let changed = try store.merge([incomingFriend])
        XCTAssertEqual(changed, 1)
        XCTAssertEqual(store.friend(id: saved.sharerID)?.card.cardRevision, 11)
        XCTAssertEqual(store.friend(id: saved.sharerID)?.nickname, "Bestie")

        // Corrupt JSON triggers loadError and blocks writes so the file is never clobbered.
        let corruptURL = dir.appendingPathComponent("corrupt_friends.json")
        let corruptBytes = Data("{not json".utf8)
        try corruptBytes.write(to: corruptURL)
        let corruptStore = FriendStore(fileURL: corruptURL)
        XCTAssertNotNil(corruptStore.loadError)
        XCTAssertThrowsError(try corruptStore.save(cardV11))
        XCTAssertThrowsError(try corruptStore.remove(id: saved.sharerID))
        XCTAssertEqual(try Data(contentsOf: corruptURL), corruptBytes)
    }

    @MainActor
    func testExternalPhotoMigrationForFriendStoreAndUserProfileStore() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let jpeg = makeJPEGData()

        // 1. FriendStore legacy inline photo migrates to friend_photos/<sharerID>.jpg
        let key = P256.Signing.PrivateKey()
        let payload = makePayload(
            key: key,
            revision: 1,
            photo: jpeg,
            shared: TravelCardShared(photo: true, been: nil, wishlist: nil)
        )
        let legacyFriend = Friend(
            sharerID: payload.sharerID,
            publicKey: key.publicKey.rawRepresentation,
            nickname: nil,
            addedAt: Date(timeIntervalSince1970: 1_760_000_000),
            lastReceivedAt: Date(timeIntervalSince1970: 1_760_000_000),
            card: payload
        )
        struct LegacyFriendsFile: Codable {
            var schemaVersion = 1
            var friends: [Friend]
        }
        let friendsURL = dir.appendingPathComponent("friends.json")
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(LegacyFriendsFile(friends: [legacyFriend])).write(to: friendsURL)

        let friendStore = FriendStore(fileURL: friendsURL)
        let migratedPhotoURL = dir.appendingPathComponent("friend_photos/\(payload.sharerID).jpg")
        XCTAssertTrue(FileManager.default.fileExists(atPath: migratedPhotoURL.path))
        XCTAssertEqual(friendStore.friend(id: payload.sharerID)?.card.photo, jpeg)
        // Confirm JSON on disk no longer embeds the photo.
        let rewrittenFriendsJSON = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: friendsURL)) as? [String: Any])
        let rewrittenFriends = try XCTUnwrap(rewrittenFriendsJSON["friends"] as? [[String: Any]])
        let rewrittenCard = try XCTUnwrap(rewrittenFriends.first?["card"] as? [String: Any])
        XCTAssertNil(rewrittenCard["photo"])

        // 2. UserProfileStore legacy inline photo migrates to profile_photos/
        struct LegacyProfile: Codable {
            var name: String
            var photoData: Data?
            var photoSourceData: Data?
        }
        let profileURL = dir.appendingPathComponent("user_profile.json")
        try JSONEncoder().encode(LegacyProfile(name: "Marco", photoData: jpeg, photoSourceData: jpeg)).write(to: profileURL)

        let profileStore = UserProfileStore(fileURL: profileURL)
        XCTAssertTrue(FileManager.default.fileExists(atPath: dir.appendingPathComponent("profile_photos/avatar.jpg").path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: dir.appendingPathComponent("profile_photos/source.jpg").path))
        XCTAssertEqual(profileStore.profile.name, "Marco")
        XCTAssertEqual(profileStore.profile.photoData, jpeg)
        XCTAssertEqual(profileStore.loadPhotoSource(), jpeg)
    }
}
