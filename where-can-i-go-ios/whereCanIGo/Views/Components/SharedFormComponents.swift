import SwiftUI

/// Standard uppercase muted label above form inputs across editor sheets.
struct FormSectionLabel: View {
    let title: LocalizedStringKey

    init(_ title: LocalizedStringKey) {
        self.title = title
    }

    var body: some View {
        Text(title)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .textCase(.uppercase)
    }
}

/// Reusable country picker row showing optional flag + localized country name + chevron.
struct CountryPickerRow: View {
    let country: Country?
    let placeholder: LocalizedStringKey
    var showsFlag: Bool = true
    let action: () -> Void

    init(
        country: Country?,
        placeholder: LocalizedStringKey = "Select a country…",
        showsFlag: Bool = true,
        action: @escaping () -> Void
    ) {
        self.country = country
        self.placeholder = placeholder
        self.showsFlag = showsFlag
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack {
                if let country {
                    if showsFlag {
                        Text(country.flag)
                            .accessibilityHidden(true)
                    }
                    Text(verbatim: country.localizedName())
                        .foregroundStyle(.primary)
                } else {
                    Text(placeholder)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 36)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Reusable empty-state placeholder card used inside Friends, Travels, Wishlist, and Detail views.
struct EmptyStateCard: View {
    let systemImage: String
    let title: LocalizedStringKey
    let message: LocalizedStringKey

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.largeTitle)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text(title)
                .font(.headline)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
        .padding(.horizontal, 16)
    }
}

/// Text field with an accessible 44pt clear button.
struct ClearableTextField: View {
    let prompt: LocalizedStringKey
    @Binding var text: String
    var clearLabel: LocalizedStringResource = "Clear"
    var axis: Axis = .horizontal

    var body: some View {
        HStack(spacing: 4) {
            TextField(prompt, text: $text, axis: axis)
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(clearLabel))
            }
        }
    }
}

/// Shared Set-membership Toggle binding helper.
func setMembershipBinding<Element: Hashable>(_ set: Binding<Set<Element>>, element: Element) -> Binding<Bool> {
    Binding(
        get: { set.wrappedValue.contains(element) },
        set: { isSelected in
            if isSelected {
                set.wrappedValue.insert(element)
            } else {
                set.wrappedValue.remove(element)
            }
        }
    )
}

/// Shared optional-error alert modifier eliminating boilerplate `Binding` closures.
struct OptionalErrorAlertModifier: ViewModifier {
    let title: LocalizedStringKey
    @Binding var message: String?

    func body(content: Content) -> some View {
        content.alert(
            title,
            isPresented: Binding(
                get: { message != nil },
                set: { if !$0 { message = nil } }
            )
        ) {
            Button("OK", role: .cancel) { message = nil }
        } message: {
            Text(verbatim: message ?? "")
        }
    }
}

extension View {
    func optionalErrorAlert(_ message: Binding<String?>, title: LocalizedStringKey = "Something Went Wrong") -> some View {
        modifier(OptionalErrorAlertModifier(title: title, message: message))
    }
}
