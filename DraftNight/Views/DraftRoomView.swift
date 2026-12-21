import SwiftUI

/// The draft itself: this phone's own seat, with the host's controls in the menu.
struct DraftRoomView: View {
    @State private var showsInvite = false
    @State private var showsSettings = false
    @State private var asksToEnd = false

    private var show: Show { .shared }
    private var draft: DraftView { show.draft }

    var body: some View {
        NavigationStack {
            WebScreen(page: .phone)
                // The page handles the keyboard and the home bar itself.
                .ignoresSafeArea(.keyboard)
                .ignoresSafeArea(.container, edges: .bottom)
                .background(StudioBackdrop(drifts: false))
                .navigationTitle(draft.topic)
                .navigationBarTitleDisplayMode(.inline)
                .toolbarBackground(.hidden, for: .navigationBar)
                .toolbar {
                    ToolbarItem(placement: .principal) {
                        Text(draft.topic).font(.broadcast(22)).lineLimit(1).minimumScaleFactor(0.6)
                    }
                    if draft.isOver {
                        ToolbarItem(placement: .primaryAction) {
                            Button("New Draft") {
                                Haptics.shared.play(.click)
                                show.run(["t": "again"])
                            }
                            .fontWeight(.semibold)
                        }
                    } else {
                        if draft.phase == "prep" {
                            ToolbarItem(placement: .topBarTrailing) {
                                Button("Start") { run("skip") }
                                    .fontWeight(.bold)
                                    .tint(Color.gold)
                                    .accessibilityLabel("Start the picks")
                            }
                        }
                        ToolbarItem(placement: .topBarLeading) {
                            Button(draft.paused ? "Resume" : "Pause", systemImage: draft.paused ? "play.fill" : "pause.fill") { run("pause") }
                        }
                        ToolbarItem(placement: .primaryAction) { menu }
                    }
                }
        }
        .sheet(isPresented: $showsInvite) {
            NavigationStack {
                InvitePane(codeSize: 260)
                    .frame(maxHeight: .infinity)
                    .background(StudioBackdrop())
                    .navigationTitle("Rejoin")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { showsInvite = false } } }
            }
            .preferredColorScheme(.dark)
        }
        .sheet(isPresented: $showsSettings) { SettingsView() }
        .confirmationDialog("End this draft?", isPresented: $asksToEnd, titleVisibility: .visible) {
            Button("End Draft", role: .destructive) { run("again") }
        } message: {
            Text("Every pick so far is cleared.")
        }
    }

    private var menu: some View {
        Menu("Host Controls", systemImage: "ellipsis.circle") {
            Button(skipTitle, systemImage: "forward.end") { run("skip") }
            Button("Undo Last Pick", systemImage: "arrow.uturn.backward") { run("undo") }
            Divider()
            Button("Help Someone Rejoin", systemImage: "qrcode") { showsInvite = true }
            Button("Settings", systemImage: "gearshape") { showsSettings = true }
            Divider()
            Button("End Draft", systemImage: "xmark", role: .destructive) { asksToEnd = true }
        }
    }

    private var skipTitle: String {
        switch draft.phase {
        case "clock": return "End the Clock"
        case "vote": return "End the Vote"
        case "prep": return "Start the Picks"
        default: return "Move On"
        }
    }

    private func run(_ action: String) {
        Haptics.shared.play(.click)
        show.run(["t": action])
    }
}
