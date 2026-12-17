import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(AppSettings.hapticsKey) private var haptics = true

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle(isOn: $haptics) {
                        Label { Text("Haptics") } icon: { SettingsIcon(symbol: "hand.tap.fill", color: .pink) }
                    }
                }
                Section {
                    LabeledContent("Version", value: AppInfo.version)
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
