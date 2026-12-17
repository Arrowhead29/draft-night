import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(AppSettings.hapticsKey) private var haptics = true
    @AppStorage(AppSettings.soundsKey) private var sounds = true
    @AppStorage(AppSettings.announcerKey) private var announcer = true

    var body: some View {
        NavigationStack {
            Form {
                Group {
                Section {
                    Toggle(isOn: $sounds) {
                        Label { Text("Sounds") } icon: { SettingsIcon(symbol: "speaker.wave.2.fill", color: .red) }
                    }
                    Toggle(isOn: $announcer) {
                        Label { Text("Announcer") } icon: { SettingsIcon(symbol: "mic.fill", color: .blue) }
                    }
                } footer: {
                    Text("The announcer reads each pick out loud.")
                }
                Section {
                    Toggle(isOn: $haptics) {
                        Label { Text("Haptics") } icon: { SettingsIcon(symbol: "hand.tap.fill", color: .pink) }
                    }
                }
                Section {
                    LabeledContent("Version", value: AppInfo.version)
                }
                }
                .listRowBackground(Color.studioPanel)
            }
            .scrollContentBackground(.hidden)
            .background(StudioBackdrop())
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
