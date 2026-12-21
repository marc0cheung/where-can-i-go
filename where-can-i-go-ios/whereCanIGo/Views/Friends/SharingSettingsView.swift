import CryptoKit
import SwiftUI

struct SharingSettingsView: View {
    @Environment(UserProfileStore.self) private var profileStore
    @State private var options = SharingOptions.load()
    @State private var safetyCode: String?
    @State private var identityError: String?
    @State private var confirmReset = false

    private var hasPhoto: Bool { profileStore.profile.photoData != nil }

    var body: some View {
        Form {
            Section {
                Text("These settings are the defaults for your next travel card. You can change them each time you share.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            SharingOptionsSections(options: $options,
                                   profileName: profileStore.profile.name,
                                   hasProfilePhoto: hasPhoto)

            Section {
                Label("Notes", systemImage: "note.text")
                Label("Passport", systemImage: "person.text.rectangle")
                Label("My Visas and Attachments", systemImage: "doc.on.doc")
            } header: {
                Text("Kept on This Device")
            }

            Section {
                if let identityError {
                    Text(verbatim: identityError)
                        .foregroundStyle(.red)
                }
                if let code = safetyCode {
                    LabeledContent("Safety Code") {
                        Text(verbatim: code).monospacedDigit()
                    }
                    Button("Reset Safety Code", role: .destructive) { confirmReset = true }
                        .confirmationDialog("Reset your safety code?", isPresented: $confirmReset, titleVisibility: .visible) {
                            Button("Reset", role: .destructive) {
                                do {
                                    try SharingIdentity.reset()
                                    safetyCode = nil
                                    identityError = nil
                                } catch {
                                    identityError = error.localizedDescription
                                }
                            }
                        } message: {
                            Text("Your next travel card will come from a new identity, and friends will see you as a new person. This can't be undone.")
                        }
                } else if identityError == nil {
                    Text("Your sharing identity is created the first time you share a card.")
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Sharing Identity")
            } footer: {
                Text("Friends can compare this code with the one shown on their device to confirm a card came from you. Your identity is kept in iCloud Keychain when it's turned on.")
            }
        }
        .navigationTitle("Sharing")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if !hasPhoto { options.includePhoto = false }
        }
        .onChange(of: options) { _, newValue in newValue.save() }
        .task {
            do {
                safetyCode = try SharingIdentity.currentKey().map {
                    TravelCardCrypto.safetyCode(forPublicKey: $0.publicKey.rawRepresentation)
                }
            } catch {
                identityError = error.localizedDescription
            }
        }
    }
}
