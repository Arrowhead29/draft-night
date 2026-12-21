# Draft Night

Snake draft anything with friends. The TV covers it like the real draft, and everyone picks from their own phone.

Native Swift (SwiftUI, with UIKit where it's needed), iOS 17 and later, no third-party packages. Made from Kyle's app-starter repo.

## Layout

- `DraftNight/App/`: the app's entry point, `AppInfo` and `AppSettings` (preference keys).
- `DraftNight/Kit/`: shared pieces that come with every app.
  - `Style.swift`: glass panels, button styles, settings icons.
  - `Keyboard.swift`: `.keyboardDismissButton()`. Put it in every NavigationStack with a text field, sheets included.
  - `Haptics.swift`: `Haptics.shared.play(.click)`.
  - `Duo.swift`: `DuoPanes` for two panes either side of the fold, and `.onDuoHinge`.
  - `Broadcast.swift`: the broadcast look for native screens: `Font.broadcast`, `GoldTab`, `ShowLogo`, `Crest`, `StudioBackdrop` and `AirButtonStyle`.
  - `TVDisplay.swift`: `TVDisplay.shared.show { … }` puts any view on a connected TV.
- `DraftNight/Game/`: the draft.
  - `rules.js.txt` is every rule of the game, in plain JavaScript with no idea about screens or networks. The app runs it with JavaScriptCore and `Tools/` runs it with Node, so whole games can be tested without a Mac. It's `.txt` because Xcode may leave `.js` files out of the app.
  - `topics.json`: 25 ready-made topics with 40 suggestions each, best first. Auto-picks take the best one left.
  - `Rules.swift` runs the rules, `WebServer.swift` is the Wi-Fi server, and `GameHost.swift` ties the two together. None of them know about the app, so `Tools/hosttest` can run them on a Mac.
  - `Show.swift` adds everything else: the TV, sound, QR code, saving. `Pages.swift` hosts the two web pages the app shows itself.
- `DraftNight/Web/`: `tv.html` is the broadcast and `phone.html` is what everyone plays on, the host included. Each is one file with no libraries.
- `DraftNight/Audio/`: the sounds, and `Booth.swift`, which plays them and the announcer.
- `DraftNight/Views/`: `RoomView` is the native setup screen, `DraftRoomView` the draft with the host's controls.
- `Config/Info.plist`: only what the build settings can't hold.

The Xcode project picks up new files in `DraftNight/` by itself, so never edit the project file to add one.

An app that talks to other devices on the Wi-Fi needs `NSLocalNetworkUsageDescription` in `Config/Info.plist`, plus `NSBonjourServices` for anything it finds by Bonjour. An app that uses the camera, microphone or similar needs that permission's text too, or iOS closes it.

## What Kyle wants it to be

- **A simple draft-anything game.** He looked at betting (House Odds), trash talk, mascots and written jokes, and turned all of them down. Don't bring them back. The fun comes from what people draft.
- **Everyone drafts solo.** Teams can share a phone if they like.
- **The TV should look like a real, premium sports broadcast.** He does sports graphics, so the look matters most. He picked the Prime time look: the team on the clock takes over the whole screen with its color, with huge condensed type, petrol blue and a little gold.
- 2 to 8 people, 10 to 15 minutes. No servers, accounts, installs for friends, or running costs.

## How the draft works

- `lobby` → `order` → `prep` → (`clock` → `reveal`) for every pick, with a `round` board between rounds and a `trade` break-in after any pick where a trade was agreed → `vote` → `champ`. `onward()` decides what comes after each pick. The times are at the top of `rules.js.txt`.
- A new draft is **4 rounds with 45 seconds a pick**. Kyle chose both.
- **Picks** are typed, or tapped from your list or the best available. The same words again are blocked (`alike` ignores case, plurals, accents, "the"). Close ones, like a typo or one inside the other, ask first. Numbers have to match, so Toy Story 2 and Toy Story 3 are different.
- **When the clock runs out:** whatever's half typed, then the top of your list, then the best available, and otherwise no pick, which can be made up any time before the vote ends.
- **Grades** are the room's average, A to F. Everyone giving an A makes it an A+. The vote decides the champion, and draft grade breaks ties. Two people skip the vote.
- **The room's topic vote:** in the lobby, the commish can put three ready-made topics to a vote (`poll`). Topics already played tonight are left out. The winner becomes the topic, and the TV shows it for a few seconds.
- **Big-board time** (`prep`) comes after the draft order, so everyone knows their spot. It's 2 minutes by default. When everyone taps Ready, it ends early, unless the commish chose "Until I start". Then only the commish starts it. A big board is the same list the clock falls back on.
- **Sniped:** a pick that was the top of someone else's big board. Their phone says so, and the TV shows how many boards it was on, never whose.
- **Positions** are off by default. Each ready-made topic in `topics.json` suggests four, and the commish can change them. There's one round per position, everyone fills each one once, and the picker chooses which. The clock puts an auto-pick in the first open position. The board's rows are positions instead of rounds.
- **Trades** can be turned off. They're one pick for one pick, and with positions, for the same position. An offer waits until it's answered, and saying yes locks both picks. The swap happens when the TV breaks in after the current pick. A trade swaps what's in the two picks, grades and all, and the picks keep their place on the board. `via` says who a pick came from.
- **Sharing:** at the end, `phone.html` draws the whole board as a picture (`picture()`). The app hands it to the share sheet. Friends' phones show it to press and hold, because sharing files needs https.
- **Joining:** each phone makes up a secret key and keeps it. Someone who loses theirs taps their name to take their seat back, but only once their old page is gone.
- Every screen gets its whole view again after each change (`Draft.view`), so there's nothing to keep in step. Never put another person's list or key in a view.

## The broadcast

- `tv.html` is layers, back to front: the moving studio, the scene, the pick tracker, the wipe, confetti, the bottom line, and the pause card. `pick()` says which scene belongs to this moment, and the loop wipes to it when that changes.
- Some phases have two scenes: the show open before the draft order, the draft grades after the round board, and the vote count before the champion.
- **The times are shared.** The rules send them in the view (`openFor`, `slotFor`, `suspense`, `gradeAt`, `boardFor`, `countWait`, `countEach`, `tally`), and the same numbers time the sounds. Change them in the rules, never in a page.
- The show open in `tv.html` lands on the hits in `open.m4a`. Change one and you have to change the other.
- The crests are drawn four times, from the same eight shapes: `tv.html`, `phone.html` (twice, once for the board picture) and `Broadcast.swift`. The shape goes with the color.
- `{cut: true}` from the rules drops any sound or line still waiting, for when the host skips ahead.

## Things that bite

- **Sizing text must use whole numbers.** `fit()` halves its way to a size, and with fractions it once looped forever and froze the TV with eight people in the room.
- **Newer fields in the host's view are optional in `DraftView`.** Swift's decoding fails on a missing key, and then the whole app stops updating.
- **Nothing moves forever on `phone.html`.** Friends' phones stay on this page all night, so motion is only for something that just happened.

- **The iPhone plays every sound.** A web page nobody has touched stays silent on a real iPhone, so `tv.html` must never make any. The rules send events and `Booth.swift` plays them. Screen Mirroring carries them to the TV.
- **Nothing slow on the main thread.** The rules, the server's answers and the clock all run there. Waking up audio took over ten seconds in a simulator and froze the draft, so `Booth` has its own queue.
- **The server uses plain sockets on purpose.** iOS asks for local network permission when an app reaches out, not when phones connect to it, so nobody sees a prompt. iOS also breaks the socket while the app is asleep, so `Show.open()` starts it again on the same port.
- **Friends' phones would dim.** Keeping a screen on needs https, which a phone on Wi-Fi can't offer. `stayAwake()` plays a tiny video with a silent sound track instead. It may pause music on that phone. Don't mute it or mark it as looping, or it stops working.
- **Lists in `phone.html` redraw only when they change** (`draw`). Rebuilding a button under someone's finger loses the tap.
- There's one pick box, and it moves between the room and the draft, so half-typed text and the keyboard survive a new turn.
- Wi-Fi that keeps devices apart (hotels, some guest networks) can't work. The iPhone's own hotspot can.
- Colors live in `PAINT` in the rules, and again in `ColorRow` in `RoomView.swift`.

## Trying it

- `node Tools/dev.mjs` runs it on a computer: phones at `localhost:8080`, TV at `/tv`.
- `python3 Tools/play.py 5 3` plays a whole draft with real browsers. The room votes on a topic, everyone sets a big board and taps Ready, and someone reloads, sleeps through a turn, comes back in a new browser and tries a pick that's taken. With 4 or more people and 3 or more rounds, two of them trade on their phones. At the end, the winner makes the board picture. Add `--positions` for positions, `--shots folder` for pictures and `--wide` for an open Duo.
- `python3 Tools/film.py "Kyle,Jess,Marcus" "Best snacks" 4 folder` photographs every moment of the TV show. Film it with 2, 5 and 8 people, some with long names, after any change to `tv.html`.
- Every push plays 3, 5 and 8 person drafts in WebKit against the app's real server, on a Mac runner.
- `gh workflow run look.yml -R Arrowhead29/draft-night --ref main` plays a draft on the real app in a Duo and an iPad simulator, and replaces the pictures on the `pictures-duo` and `pictures-ipad` branches. It also films the TV in WebKit to `pictures-tv`. It takes about 15 minutes.
- `python3 Tools/sounds.py` makes the sounds. `Booth` plays whatever `.m4a` has the same name.

## Building and shipping

There's no Mac. Everything compiles on GitHub's `xcode-27` runners.

- **Every push to main** compiles the app unsigned (`.github/workflows/ios.yml`). Follow it with `gh run watch <id> --exit-status`, and read a failure with `gh run view <id> --log-failed`.
- **TestFlight** builds run from the **app-starter** repo, which holds the signing secrets. Attach it with push access too, then:

  ```
  gh workflow run ship.yml -R Arrowhead29/app-starter --ref main -f repo=draft-night
  ```

- The first Ship for a new app registers `app.draft-night.ios` and stops, because only Kyle can make the app's record in App Store Connect. That's done: it's called **Draft Night Live** there, and Draft Night under the icon. Every run ships.
- The repo has to stay public: the `xcode-27` runners are free for public repos, and Ship can't read a private one.

## Working with Kyle

- Keep answers terse and direct.
- **Commit and ship without asking.** Kyle has given standing permission: push to main, wait for the compile to pass, then run Ship. Don't stop to ask first, and don't report build numbers.
- He tests on a real **iPhone Duo** and an iPad Pro. Say plainly what hasn't been tried on a device.
- Look up unfamiliar hardware and new iOS APIs rather than guessing.
- Secrets live only in app-starter's GitHub secrets, and Kyle sets them himself. Never ask for their values in chat.
- Never accept Apple's or anyone else's agreements or terms on his behalf.
- No running costs: no servers or paid services unless he says so.

## Design

- Clean and Apple-like. Premium, but not overdone.
- It has to work well on both Duo screens. The cover screen is about 466×678pt; the open inner screen is about 951×669pt with the fold down the middle. Nothing important sits on the fold.
- Held sideways, the Duo keeps the time and battery in a column down the right edge, so respect the right-hand safe area.
