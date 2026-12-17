import SwiftUI

/// Where a draft gets set up while everyone scans in.
struct RoomView: View {
    private enum Field { case topic, name }

    @AppStorage("name") private var name = ""
    @AppStorage("drafting") private var drafting = true
    @State private var topic = ""
    @State private var nameProblem: String?
    @State private var startProblem: String?
    @State private var showsTopics = false
    @State private var showsSettings = false
    @FocusState private var field: Field?

    private var show: Show { .shared }
    private var draft: DraftView { show.draft }

    var body: some View {
        GeometryReader { geo in
            // The same test DuoPanes makes.
            let wide = geo.size.width >= 700 && geo.size.width > geo.size.height
            DuoPanes {
                NavigationStack {
                    form(showsCode: !wide)
                        .navigationTitle(AppInfo.name)
                        .navigationBarTitleDisplayMode(.inline)
                        .keyboardDismissButton()
                        .toolbar {
                            ToolbarItem(placement: .principal) { ShowLogo(size: 27) }
                            ToolbarItem(placement: .primaryAction) {
                                Button("Settings", systemImage: "gearshape") { showsSettings = true }
                            }
                        }
                        .safeAreaInset(edge: .bottom) { if field == nil { startButton } }
                }
            } detail: {
                InvitePane(codeSize: 300, mark: true)
            }
        }
        .background(StudioBackdrop())
        .sheet(isPresented: $showsTopics) {
            TopicsView(names: show.topics) { choice in
                topic = choice
                show.run(["t": "setup", "topic": choice])
            }
        }
        .sheet(isPresented: $showsSettings) { SettingsView() }
        .onAppear {
            topic = draft.topic
            sit()
        }
        .onChange(of: topic) { _, text in
            if text != draft.topic { show.run(["t": "setup", "topic": text]) }
        }
        .onChange(of: draft.topic) { _, text in
            if field != .topic, text != topic { topic = text }
        }
        .onChange(of: drafting) { _, on in on ? sit() : show.leave() }
        // Wait for a pause in the typing, so the TV doesn't show half a name.
        .task(id: name) {
            try? await Task.sleep(for: .seconds(0.7))
            if !Task.isCancelled { sit() }
        }
    }

    private func sit() {
        let typed = name.trimmingCharacters(in: .whitespaces)
        guard drafting, !typed.isEmpty, show.me?.name != typed else {
            if typed.isEmpty { nameProblem = nil }
            return
        }
        nameProblem = show.join(as: typed)
    }

    // MARK: The form

    private func form(showsCode: Bool) -> some View {
        Form {
            Group {
                Section {
                    TextField("Best snacks, worst movies, anything", text: $topic, axis: .vertical)
                        .font(.broadcast(30))
                        .focused($field, equals: .topic)
                        .submitLabel(.done)
                        .onSubmit { field = nil }
                    Button("Browse Topics", systemImage: "list.bullet") {
                        field = nil
                        showsTopics = true
                    }
                } header: {
                    tab("Tonight\u{2019}s topic")
                }

                Section {
                    Toggle("I\u{2019}m Drafting", isOn: $drafting)
                    if drafting {
                        TextField("Your name", text: $name)
                            .focused($field, equals: .name)
                            .textContentType(.givenName)
                            .submitLabel(.done)
                            .onSubmit { field = nil }
                            .onChange(of: name) { _, text in if text.count > 14 { name = String(text.prefix(14)) } }
                        if let me = show.me { ColorRow(mine: me.color, players: draft.players) }
                    }
                } header: {
                    tab("Your team")
                } footer: {
                    if let nameProblem, drafting { Text(nameProblem).foregroundStyle(.red) }
                }

                if showsCode {
                    Section {
                        InvitePane(codeSize: 190)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                    } header: {
                        tab("Invite")
                    }
                }

                Section {
                    if draft.players.isEmpty {
                        Text("Nobody yet").foregroundStyle(.secondary)
                    }
                    ForEach(draft.players) { player in
                        PlayerRow(player: player)
                            .swipeActions {
                                if player.host != true {
                                    Button("Remove", role: .destructive) { show.run(["t": "remove", "id": player.id]) }
                                }
                            }
                    }
                } header: {
                    tab("In the room, \(draft.players.count) of 8")
                }

                Section {
                    Picker("Rounds", selection: rounds) {
                        ForEach(1...10, id: \.self) { Text("\($0)").tag($0) }
                    }
                    Picker("Time Per Pick", selection: clock) {
                        ForEach([15, 30, 45, 60, 90], id: \.self) { Text("\($0) seconds").tag($0) }
                        Text("No limit").tag(0)
                    }
                    Toggle("Room Grades Each Pick", isOn: grades)
                } header: {
                    tab("Format")
                }

                Section {
                    LabeledContent {
                        Text(TVDisplay.shared.isConnected ? "On the air" : "Not connected")
                            .foregroundStyle(TVDisplay.shared.isConnected ? Color.gold : .secondary)
                    } label: {
                        Label("TV", systemImage: TVDisplay.shared.isConnected ? "tv.fill" : "tv")
                    }
                } header: {
                    tab("Broadcast")
                } footer: {
                    if !TVDisplay.shared.isConnected {
                        Text("Open Control Center, tap Screen Mirroring and pick your TV. It also works without one.")
                    }
                }
            }
            .listRowBackground(LinearGradient(colors: [Color(hex: "#154656"), Color(hex: "#0D313D")], startPoint: .top, endPoint: .bottom))
        }
        .scrollContentBackground(.hidden)
        .background(StudioBackdrop())
        .scrollDismissesKeyboard(.interactively)
    }

    private func tab(_ text: String) -> some View {
        GoldTab(text)
            .listRowInsets(EdgeInsets(top: 10, leading: 0, bottom: 6, trailing: 0))
            .accessibilityAddTraits(.isHeader)
    }

    private var rounds: Binding<Int> { Binding { draft.rounds } set: { show.run(["t": "setup", "rounds": $0]) } }
    private var clock: Binding<Int> { Binding { draft.clock } set: { show.run(["t": "setup", "clock": $0]) } }
    private var grades: Binding<Bool> { Binding { draft.grades } set: { show.run(["t": "setup", "grades": $0]) } }

    // MARK: Starting

    private var missing: String? {
        if topic.trimmingCharacters(in: .whitespaces).isEmpty { return "Pick a topic to start" }
        if draft.players.count < 2 { return draft.players.isEmpty ? "Waiting for 2 people" : "Waiting for one more person" }
        return nil
    }

    private var startButton: some View {
        VStack(spacing: 8) {
            if let startProblem { Text(startProblem).font(.footnote).foregroundStyle(.red) }
            Button {
                Haptics.shared.play(.click)
                sit()
                startProblem = show.run(["t": "start"])
            } label: {
                Text(missing ?? "Start the Draft")
            }
            .buttonStyle(AirButtonStyle())
            .disabled(missing != nil)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .background {
            // Solid, so the button stays readable over the code, and soft at the top edge.
            LinearGradient(stops: [.init(color: .studio.opacity(0), location: 0), .init(color: .studio, location: 0.22)], startPoint: .top, endPoint: .bottom)
                .padding(.top, -14)
                .ignoresSafeArea()
        }
    }
}

/// One person in the room.
private struct PlayerRow: View {
    let player: DraftView.Player

    var body: some View {
        HStack(spacing: 12) {
            Crest(player, size: 38)
            Text(player.name.uppercased()).font(.broadcast(24))
            Spacer()
            if player.host == true {
                Text("You").foregroundStyle(.secondary)
            } else if !player.on {
                Text("Away").foregroundStyle(.secondary)
            }
        }
    }
}

private struct ColorRow: View {
    let mine: Int
    let players: [DraftView.Player]

    // The same eight as PAINT in rules.js.txt.
    private let colors = ["#C0202A", "#1B62D1", "#F2AB10", "#14793F", "#5A3FD0", "#CF2A7A", "#0A7F89", "#DE5C0B"]
    private let names = ["Red", "Blue", "Gold", "Green", "Violet", "Pink", "Teal", "Orange"]

    var body: some View {
        HStack(spacing: 8) {
            ForEach(colors.indices, id: \.self) { index in
                let taken = index != mine && players.contains { $0.color == index }
                Button {
                    Haptics.shared.play(.key)
                    Show.shared.setColor(index)
                } label: {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color(hex: colors[index]))
                        .frame(height: 34)
                        .overlay {
                            if index == mine { RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(.white, lineWidth: 3) }
                        }
                        .opacity(taken ? 0.22 : 1)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(taken)
                .accessibilityLabel(names[index])
                .accessibilityAddTraits(index == mine ? .isSelected : [])
            }
        }
        .padding(.vertical, 4)
    }
}

/// The code to scan, and where it goes.
struct InvitePane: View {
    var codeSize: CGFloat
    /// The wide screen's right side has room for the show's name.
    var mark = false

    private var show: Show { .shared }

    var body: some View {
        VStack(spacing: 14) {
            if mark { ShowLogo(size: 46).padding(.bottom, 18) }
            if let code = show.qrCode, let address = show.address {
                Image(uiImage: code)
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
                    .padding(codeSize * 0.07)
                    .background(.white)
                    .frame(width: codeSize, height: codeSize)
                    .accessibilityLabel("Code to join the draft")
                    .overlay { Corners().stroke(Color.gold, lineWidth: 4).padding(-10) }
                    .padding(10)
                Text("Scan to draft").font(.broadcast(mark ? 44 : 30))
                Text("Or type \(address)\nSame Wi-Fi, nothing to install")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .textSelection(.enabled)
            } else {
                ContentUnavailableView("No Wi-Fi", systemImage: "wifi.slash",
                                       description: Text("Connect this phone to the Wi-Fi your friends are on."))
            }
        }
        .frame(maxWidth: .infinity)
    }
}

/// Corner brackets around the code, like a camera's frame.
private struct Corners: Shape {
    func path(in rect: CGRect) -> Path {
        let arm = rect.width * 0.17
        return Path { p in
            for (x, y, dx, dy) in [(rect.minX, rect.minY, 1.0, 1.0), (rect.maxX, rect.minY, -1.0, 1.0), (rect.minX, rect.maxY, 1.0, -1.0), (rect.maxX, rect.maxY, -1.0, -1.0)] {
                p.move(to: CGPoint(x: x + arm * dx, y: y))
                p.addLine(to: CGPoint(x: x, y: y))
                p.addLine(to: CGPoint(x: x, y: y + arm * dy))
            }
        }
    }
}

/// The ready-made topics, which come with suggestions to pick from.
private struct TopicsView: View {
    let names: [String]
    let choose: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(names, id: \.self) { name in
                        Button {
                            Haptics.shared.play(.key)
                            choose(name)
                            dismiss()
                        } label: {
                            Text(name).font(.broadcast(22)).foregroundStyle(.primary).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                } footer: {
                    Text("These come with suggestions to pick from. Anything else works too. Just type it.")
                }
                .listRowBackground(Color.studioPanel)
            }
            .scrollContentBackground(.hidden)
            .background(StudioBackdrop())
            .navigationTitle("Topics")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    Button("Surprise Me", systemImage: "shuffle") {
                        if let name = names.randomElement() { choose(name) }
                        dismiss()
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
