import SwiftUI
import UIKit

extension View {
    /// Adds a hide-keyboard button above the keyboard. Put it on the content of every
    /// NavigationStack that has a text field, sheets included: number pads have no key of
    /// their own to close them.
    func keyboardDismissButton() -> some View {
        toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button {
                    UIApplication.shared.dismissKeyboard()
                } label: {
                    Image(systemName: "keyboard.chevron.compact.down")
                }
                .accessibilityLabel("Hide Keyboard")
            }
        }
    }
}

extension UIApplication {
    /// Closes the keyboard, whichever field has it open.
    func dismissKeyboard() {
        sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}
