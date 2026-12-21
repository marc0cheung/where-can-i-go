import SwiftUI

struct AboutView: View {
    var body: some View {
        Form {
            Section {
                VStack(spacing: 10) {
                    Image("AppIconPreview")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 84, height: 84)
                        .clipShape(RoundedRectangle(cornerRadius: 19, style: .continuous))
                        .accessibilityHidden(true)
                    Text(verbatim: AppInfo.displayName)
                        .font(.title2.weight(.bold))
                    Text("Version \(AppInfo.version) (\(AppInfo.build))")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .listRowBackground(Color.clear)
            }

            Section {
                Text("about.mission")
                    .font(.body)
            }

            Section {
                Link(destination: AppInfo.instagramURL) {
                    LabeledContent {
                        Text(verbatim: "@\(AppInfo.instagramHandle)")
                    } label: {
                        Label("Instagram", systemImage: "camera")
                            .foregroundStyle(Color.primary)
                    }
                }
                Link(destination: AppInfo.repositoryURL) {
                    LabeledContent {
                        Image(systemName: "arrow.up.right")
                            .foregroundStyle(.secondary)
                    } label: {
                        Label("Source Code on GitHub", systemImage: "chevron.left.forwardslash.chevron.right")
                            .foregroundStyle(Color.primary)
                    }
                }
            } header: {
                Text("Follow Us")
            }

            Section {
                NavigationLink {
                    AcknowledgementsView()
                } label: {
                    Label("Acknowledgements & Sources", systemImage: "heart")
                        .foregroundStyle(Color.primary)
                }
                Link(destination: AppInfo.licenseURL) {
                    LabeledContent {
                        Text(verbatim: "MIT")
                    } label: {
                        Label("License", systemImage: "doc.text")
                            .foregroundStyle(Color.primary)
                    }
                }
            } footer: {
                Text("about.disclaimer")
            }
        }
        .navigationTitle("About")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct AcknowledgementsView: View {
    @Environment(\.locale) private var locale

    private struct Source: Identifiable {
        let id: String
        let title: LocalizedStringKey
        let url: URL?
    }

    private var sources: [Source] {
        let isChinese = locale.language.languageCode?.identifier == "zh"
        let hkgURL = isChinese
            ? URL(string: "https://www.immd.gov.hk/hkt/service/travel_document/visa_free_access.html")
            : URL(string: "https://www.immd.gov.hk/eng/service/travel_document/visa_free_access.html")
        let macURL = isChinese
            ? URL(string: "https://www.dsi.gov.mo/zh-hant/visa")
            : URL(string: "https://www.dsi.gov.mo/en/visa")
        return [
            Source(id: "HKG", title: "Hong Kong: Immigration Department", url: hkgURL),
            Source(id: "MAC", title: "Macao: Identification Services Bureau", url: macURL),
            Source(id: "CHN", title: "China: source summary",
                   url: URL(string: "https://github.com/marc0cheung/where-can-i-go/blob/main/where-can-i-go-ios/whereCanIGo/Resources/Source/default_visas_CHN.sources.md")),
            Source(id: "TWN", title: "Taiwan: source summary",
                   url: URL(string: "https://github.com/marc0cheung/where-can-i-go/blob/main/where-can-i-go-ios/whereCanIGo/Resources/Source/default_visas_TWN.sources.md")),
        ]
    }

    var body: some View {
        Form {
            Section {
                ForEach(sources) { source in
                    if let url = source.url {
                        Link(destination: url) {
                            LabeledContent {
                                Image(systemName: "arrow.up.right")
                                    .foregroundStyle(.secondary)
                            } label: {
                                Text(source.title)
                                    .foregroundStyle(Color.primary)
                            }
                        }
                    }
                }
            } header: {
                Text("Entry Policy Sources")
            } footer: {
                Text("acknowledgements.sources.footer")
            }

            Section {
                Text("acknowledgements.wikipedia.body")
                optionalLink("acknowledgements.wikipedia.chn", "https://en.wikipedia.org/wiki/Visa_requirements_for_Chinese_citizens")
                optionalLink("acknowledgements.wikipedia.chn.history", "https://en.wikipedia.org/w/index.php?title=Visa_requirements_for_Chinese_citizens&action=history")
                optionalLink("acknowledgements.wikipedia.twn", "https://en.wikipedia.org/wiki/Visa_requirements_for_Taiwanese_citizens")
                optionalLink("acknowledgements.wikipedia.twn.history", "https://en.wikipedia.org/w/index.php?title=Visa_requirements_for_Taiwanese_citizens&action=history")
                optionalVerbatimLink("CC BY-SA 4.0", "https://creativecommons.org/licenses/by-sa/4.0/")
                Link("acknowledgements.adapted.source", destination: AppInfo.repositoryURL)
            } header: {
                Text("acknowledgements.wikipedia.title")
            }

            Section {
                Text("acknowledgements.map.body")
                optionalVerbatimLink("Natural Earth", "https://www.naturalearthdata.com/")
                optionalLink("acknowledgements.map.terms", "https://www.naturalearthdata.com/about/terms-of-use/")
                optionalVerbatimLink("datasets/geo-countries", "https://github.com/datasets/geo-countries")
                optionalVerbatimLink("PDDL 1.0", "https://opendatacommons.org/licenses/pddl/1.0/")
            } header: {
                Text("acknowledgements.map.title")
            }

            Section {
                Text("acknowledgements.airports.body")
                optionalVerbatimLink("OurAirports", "https://ourairports.com/data/")
            } header: {
                Text("acknowledgements.airports.title")
            }
        }
        .navigationTitle("Acknowledgements & Sources")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private func optionalLink(_ key: LocalizedStringKey, _ urlString: String) -> some View {
        if let url = URL(string: urlString) {
            Link(key, destination: url)
        }
    }

    @ViewBuilder
    private func optionalVerbatimLink(_ label: String, _ urlString: String) -> some View {
        if let url = URL(string: urlString) {
            Link(destination: url) {
                Text(verbatim: label)
            }
        }
    }
}
