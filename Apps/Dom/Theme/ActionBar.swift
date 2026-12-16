import SwiftUI

extension View {
    /// Pins the screen's one clear button to the bottom on a solid Paper bar: full width with 20 pt sides on the
    /// iPhone, bottom-trailing at its own width with 24 pt sides on the Mac. Return presses it.
    func domActionBar(@ViewBuilder _ button: () -> some View) -> some View {
        safeAreaBar(edge: .bottom) {
            button()
                .buttonStyle(PrimaryButtonStyle())
                .keyboardShortcut(.defaultAction)
                #if os(macOS)
                .fixedSize()
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.horizontal, 24)
                #else
                .padding(.horizontal, 20)
                #endif
                .padding(.vertical, 12)
                .background(DomTheme.paper)
        }
    }
}

private struct ActionBarSample: View {
    var body: some View {
        ScrollView {
            SheetHeader(eyebrow: "New rule", title: Text("Letters from Lichtwerke go to Apartment › Bills"))
                .padding(20)
        }
        .background(DomTheme.paper)
        .domActionBar {
            Button("Add rule") {}
        }
    }
}

#Preview("Light") {
    ActionBarSample()
}

#Preview("Dark") {
    ActionBarSample()
        .preferredColorScheme(.dark)
}

#Preview("Largest text") {
    ActionBarSample()
        .dynamicTypeSize(.accessibility5)
}
