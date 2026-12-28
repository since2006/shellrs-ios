import SwiftUI

/// A tool with the form open in `slot` over it, while there is one: what is
/// under it stays as it was.
struct ToolForms<Page: View, Tool: View>: View {
    let slot: FormSlot
    @ViewBuilder let page: (OpenForm) -> Page
    @ViewBuilder let tool: Tool

    var body: some View {
        ZStack {
            tool.accessibilityHidden(slot.form != nil)
            if let form = slot.form {
                page(form)
                    .id(ObjectIdentifier(form))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }
}
