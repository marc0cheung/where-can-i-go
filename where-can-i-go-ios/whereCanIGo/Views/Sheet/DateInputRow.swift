import SwiftUI

enum DateInputPolicy {
    static func initialDate(value: Date?, preferredDate: Date?, range: ClosedRange<Date>,
                            calendar: Calendar = .current) -> Date {
        let candidate = calendar.startOfDay(for: value ?? preferredDate ?? Date())
        return min(max(candidate, range.lowerBound), range.upperBound)
    }

    static func isValidVisaPeriod(expiryDate: Date?, effectiveDate: Date?,
                                 requiresEffectiveDate: Bool, calendar: Calendar = .current) -> Bool {
        guard let expiryDate else { return false }
        guard requiresEffectiveDate else { return true }
        guard let effectiveDate else { return false }
        return calendar.startOfDay(for: effectiveDate) <= calendar.startOfDay(for: expiryDate)
    }
}

struct DateInputRow: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let title: LocalizedStringResource
    let clearLabel: LocalizedStringResource
    @Binding var date: Date?
    var range: ClosedRange<Date> = Date.distantPast...Date.distantFuture
    var preferredDate: Date? = nil
    var onPresent: () -> Void = {}

    @State private var selection: DateSelection?

    var body: some View {
        HStack(spacing: 4) {
            Text(title)
            Spacer(minLength: 8)
            Button {
                onPresent()
                selection = DateSelection(date: DateInputPolicy.initialDate(
                    value: date, preferredDate: preferredDate, range: range
                ))
            } label: {
                Group {
                    if let date {
                        Text(date, format: .dateTime.year().month(.abbreviated).day())
                    } else {
                        Text("Select date")
                    }
                }
                .font(.body)
                .foregroundStyle(selection != nil ? Color.accentColor : (date == nil ? .secondary : .primary))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
            }
            .buttonStyle(DatePillButtonStyle())
            .accessibilityLabel(Text(title))

            if date != nil {
                Button { date = nil } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(clearLabel))
                .help(Text(clearLabel))
                .transition(.opacity.combined(with: .scale(scale: 0.85, anchor: .trailing)))
            }
        }
        .frame(maxWidth: .infinity, minHeight: 44)
        .listRowInsets(.vertical, 4)
        .animation(reduceMotion ? nil : .smooth(duration: 0.22), value: date != nil)
        .popover(item: $selection, attachmentAnchor: .rect(.bounds), arrowEdge: .top) { selection in
            DateInputSheet(title: title, initialDate: selection.date, range: range) { date = $0 }
                .presentationCompactAdaptation(.sheet)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
    }
}

private struct DatePillButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                configuration.isPressed ? Color(.secondarySystemFill) : Color(.tertiarySystemFill),
                in: Capsule()
            )
            .opacity(configuration.isPressed ? 0.75 : 1)
            .padding(.vertical, 5)
            .contentShape(Rectangle())
    }
}

private struct DateSelection: Identifiable {
    let id = UUID()
    let date: Date
}

private struct DateInputSheet: View {
    @Environment(\.dismiss) private var dismiss

    let title: LocalizedStringResource
    let range: ClosedRange<Date>
    let onDone: (Date) -> Void
    @State private var selectedDate: Date

    init(title: LocalizedStringResource, initialDate: Date, range: ClosedRange<Date>,
         onDone: @escaping (Date) -> Void) {
        self.title = title
        self.range = range
        self.onDone = onDone
        _selectedDate = State(initialValue: initialDate)
    }

    var body: some View {
        NavigationStack {
            DatePicker(selection: $selectedDate, in: range, displayedComponents: .date) {
                Text(title)
            }
            .datePickerStyle(.wheel)
            .labelsHidden()
            .accessibilityLabel(Text(title))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
            .padding(.horizontal)
            .navigationTitle(Text(title))
            .centeredNavigationTitle(Text(title))
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .confirm) {
                        onDone(Calendar.current.startOfDay(for: selectedDate))
                        dismiss()
                    }
                }
            }
        }
        .frame(minWidth: 320, minHeight: 300)
    }
}

struct VisaValidityFields: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding var hasEffectiveDate: Bool
    @Binding var effectiveDate: Date?
    @Binding var expiryDate: Date?
    var onPresent: () -> Void = {}

    var body: some View {
        Group {
            Toggle("Has effective date", isOn: $hasEffectiveDate.animation(reduceMotion ? nil : .smooth(duration: 0.3)))

            if hasEffectiveDate {
                DateInputRow(
                    title: "Effective date", clearLabel: "Clear effective date", date: $effectiveDate,
                    range: Date.distantPast...(expiryDate.map { Calendar.current.startOfDay(for: $0) } ?? Date.distantFuture),
                    onPresent: onPresent
                )
                .transition(.opacity.combined(with: .move(edge: .top)))
            }

            DateInputRow(
                title: "Expiry date", clearLabel: "Clear expiry date", date: $expiryDate,
                range: ((hasEffectiveDate ? effectiveDate.map { Calendar.current.startOfDay(for: $0) } : nil) ?? Date.distantPast)...Date.distantFuture,
                preferredDate: Calendar.current.date(byAdding: .year, value: 1, to: Calendar.current.startOfDay(for: Date())),
                onPresent: onPresent
            )
        }
        .onChange(of: hasEffectiveDate) { _, enabled in
            if !enabled { effectiveDate = nil }
        }
    }
}