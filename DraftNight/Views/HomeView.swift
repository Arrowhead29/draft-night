import SwiftUI

/// The room until the draft starts, then this phone's own seat in it.
struct HomeView: View {
    @Environment(\.scenePhase) private var scenePhase
    private var show: Show { .shared }

    var body: some View {
        Group {
            if show.draft.inRoom {
                RoomView()
            } else {
                DraftRoomView()
            }
        }
        .tint(.gold)
        .preferredColorScheme(.dark)
        .onAppear {
            show.open()
            Haptics.shared.prepare()
        }
        .onChange(of: scenePhase) { _, phase in
            // Opening Control Center to pick the TV only makes the app inactive, and the show goes on.
            if phase == .background {
                wasAway = true
                show.close()
            } else if phase == .active, wasAway {
                wasAway = false
                show.open()
            }
        }
    }

    @State private var wasAway = false
}

extension Color {
    /// The studio behind everything.
    static let studio = Color(hex: "#08222B")
    static let studioPanel = Color(hex: "#0E3441")
    static let gold = Color(hex: "#E6CB95")

    init(hex: String) {
        let value = UInt32(hex.dropFirst(), radix: 16) ?? 0
        self.init(red: Double(value >> 16 & 255) / 255, green: Double(value >> 8 & 255) / 255, blue: Double(value & 255) / 255)
    }
}
