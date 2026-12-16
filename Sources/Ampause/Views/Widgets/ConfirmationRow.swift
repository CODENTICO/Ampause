import SwiftUI

struct ConfirmationRow: View {
    let title: String
    let cancel: () -> Void
    let confirm: () -> Void

    var body: some View {
        HStack(spacing: 20) {
            Spacer()
            Button(action: cancel) {
                Text(localized("Cancel")).frame(minHeight: 30).contentShape(Rectangle())
            }
            Button(action: confirm) {
                Text(title).fontWeight(.semibold).foregroundStyle(.tint)
                    .frame(minHeight: 30).contentShape(Rectangle())
            }
        }
        .buttonStyle(.plain)
        .frame(height: 32)
    }
}
