import SwiftUI

/// Placeholder first screen. It shows the shared pieces working on a real phone, so the first
/// TestFlight build proves the whole pipeline. Replace it with the app.
struct HomeView: View {
    @State private var showsSettings = false
    @State private var note = ""
    @State private var halfFolded: Bool?

    private var tv: TVDisplay { .shared }

    var body: some View {
        DuoPanes {
            NavigationStack {
                list
                    .navigationTitle(AppInfo.name)
                    .keyboardDismissButton()
                    .toolbar {
                        ToolbarItem(placement: .primaryAction) {
                            Button("Settings", systemImage: "gearshape") { showsSettings = true }
                        }
                    }
            }
        } detail: {
            ContentUnavailableView("Second Pane", systemImage: "rectangle.split.2x1",
                                   description: Text("Shown when there\u{2019}s room, like on an open iPhone Duo."))
        }
        .onDuoHinge { halfFolded = $0 }
        .sheet(isPresented: $showsSettings) { SettingsView() }
        .onAppear { Haptics.shared.prepare() }
    }

    private var list: some View {
        Form {
            Section {
                TextField("Type on the TV", text: $note)
                    .onChange(of: note) { _, text in showOnTV(text) }
                Button("Tap for a Click") { Haptics.shared.play(.click) }
            }
            Section("This Device") {
                LabeledContent("TV", value: tv.isConnected ? "Connected" : "Not connected")
                LabeledContent("Hinge", value: hingeText)
                LabeledContent("Version", value: AppInfo.version)
            }
        }
    }

    private var hingeText: String {
        switch halfFolded {
        case .some(true): return "Half folded"
        case .some(false): return "Flat or closed"
        case .none: return "None"
        }
    }

    private func showOnTV(_ text: String) {
        guard !text.isEmpty else {
            tv.clear()
            return
        }
        tv.show {
            Text(text)
                .font(.system(size: 80, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .padding(60)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.accentColor.gradient)
        }
    }
}
