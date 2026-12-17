import SwiftUI

// The native side of the broadcast look. tv.html and phone.html draw the same pieces.

extension Font {
    /// The heavy condensed type the whole show is set in.
    static func broadcast(_ size: CGFloat, italic: Bool = false) -> Font {
        .custom(italic ? "BroadcastBlackItalic" : "BroadcastBlack", size: size)
    }
}

extension LinearGradient {
    static let goldPlate = LinearGradient(stops: [
        .init(color: Color(hex: "#F8E7BF"), location: 0), .init(color: Color(hex: "#E3C486"), location: 0.46),
        .init(color: Color(hex: "#C9A25C"), location: 0.54), .init(color: Color(hex: "#EBD29E"), location: 1),
    ], startPoint: .top, endPoint: .bottom)

    static let goldEdge = LinearGradient(stops: [
        .init(color: Color(hex: "#FFF6DF"), location: 0), .init(color: Color(hex: "#D9BA7C"), location: 0.48),
        .init(color: Color(hex: "#A97F3D"), location: 0.52), .init(color: Color(hex: "#EBD29E"), location: 1),
    ], startPoint: .top, endPoint: .bottom)
}

/// A label on a gold plate with a slanted end.
struct GoldTab: View {
    let text: String
    var size: CGFloat = 19

    init(_ text: String, size: CGFloat = 19) {
        self.text = text
        self.size = size
    }

    private struct Plate: Shape {
        func path(in rect: CGRect) -> Path {
            Path { p in
                p.addLines([rect.origin, CGPoint(x: rect.maxX, y: rect.minY), CGPoint(x: rect.maxX - rect.height * 0.3, y: rect.maxY), CGPoint(x: rect.minX, y: rect.maxY)])
                p.closeSubpath()
            }
        }
    }

    var body: some View {
        Text(text)
            .font(.broadcast(size))
            .foregroundStyle(Color(hex: "#05171D"))
            .textCase(nil)
            .lineLimit(1)
            .padding(.leading, size * 0.55)
            .padding(.trailing, size * 0.95)
            .padding(.vertical, size * 0.16)
            .background(LinearGradient.goldPlate, in: Plate())
    }
}

/// The show's mark: a gold draft card with a star on it.
struct ShowMark: View {
    var size: CGFloat

    var body: some View {
        Canvas { context, canvas in
            let k = canvas.width / 200
            func poly(_ points: [(CGFloat, CGFloat)]) -> Path {
                Path { p in
                    p.addLines(points.map { CGPoint(x: $0.0 * k, y: $0.1 * k) })
                    p.closeSubpath()
                }
            }
            let gold = GraphicsContext.Shading.linearGradient(
                Gradient(stops: [.init(color: Color(hex: "#FFF6DF"), location: 0.04), .init(color: Color(hex: "#EBD29E"), location: 0.36),
                                 .init(color: Color(hex: "#B88F4C"), location: 0.5), .init(color: Color(hex: "#F3DFB2"), location: 0.57),
                                 .init(color: Color(hex: "#D5B376"), location: 0.95)]),
                startPoint: .zero, endPoint: CGPoint(x: 0, y: canvas.height))
            context.fill(poly([(46, 10), (190, 10), (154, 190), (10, 190)]), with: gold)
            context.fill(poly([(57, 24), (173, 24), (143, 176), (27, 176)]), with: .color(Color(hex: "#071D25")))
            let star = (0..<10).map { i -> (CGFloat, CGFloat) in
                let angle = CGFloat(i) * .pi / 5 - .pi / 2, radius: CGFloat = i.isMultiple(of: 2) ? 54 : 23
                return (102 + cos(angle) * radius, 92 + sin(angle) * radius)
            }
            context.fill(poly(star), with: gold)
            context.fill(poly([(47, 154), (131, 154), (128.6, 166), (44.6, 166)]), with: gold)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// The mark and the name together.
struct ShowLogo: View {
    var size: CGFloat = 30

    var body: some View {
        HStack(spacing: size * 0.2) {
            ShowMark(size: size * 1.05)
            (Text("DRAFT ").foregroundStyle(.white) + Text("NIGHT").foregroundStyle(Color.gold))
                .font(.broadcast(size, italic: true))
                .lineLimit(1)
                .fixedSize()
        }
        .accessibilityElement()
        .accessibilityLabel("Draft Night")
    }
}

/// A team's crest: a shape and color for each seat, with their initial.
struct Crest: View {
    let name: String
    let color: Int
    let paint: [String]
    var size: CGFloat

    private struct Outline: Shape {
        let kind: Int

        func path(in rect: CGRect) -> Path {
            let k = rect.width / 200
            func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * k, y: rect.minY + y * k) }
            func poly(_ points: [(CGFloat, CGFloat)]) -> Path {
                Path { p in
                    p.addLines(points.map { at($0.0, $0.1) })
                    p.closeSubpath()
                }
            }
            switch kind {
            case 1: return Path(ellipseIn: CGRect(origin: at(8, 8), size: CGSize(width: 184 * k, height: 184 * k)))
            case 2: return poly([(100, 6), (182, 53), (182, 147), (100, 194), (18, 147), (18, 53)])
            case 3: return poly([(22, 14), (178, 14), (178, 120), (100, 194), (22, 120)])
            case 4: return poly([(100, 8), (190, 76), (158, 184), (42, 184), (10, 76)])
            case 5: return Path(roundedRect: CGRect(origin: at(12, 12), size: CGSize(width: 176 * k, height: 176 * k)), cornerRadius: 42 * k)
            case 6: return poly([(62, 10), (138, 10), (190, 62), (190, 138), (138, 190), (62, 190), (10, 138), (10, 62)])
            case 7: return poly([(18, 18), (100, 40), (182, 18), (182, 122), (100, 194), (18, 122)])
            default:
                return Path { p in
                    p.move(to: at(100, 8))
                    p.addLine(to: at(182, 34))
                    p.addLine(to: at(182, 104))
                    p.addCurve(to: at(100, 194), control1: at(182, 150), control2: at(146, 178))
                    p.addCurve(to: at(18, 104), control1: at(54, 178), control2: at(18, 150))
                    p.addLine(to: at(18, 34))
                    p.closeSubpath()
                }
            }
        }
    }

    var body: some View {
        let shape = Outline(kind: color % 8)
        ZStack {
            shape.fill(LinearGradient.goldEdge)
            shape.fill(Color(hex: paint[1])).scaleEffect(0.93)
            shape.fill(LinearGradient(colors: [Color(hex: paint[0]), Color(hex: paint[1])], startPoint: .top, endPoint: .bottom)).scaleEffect(0.87)
            shape.fill(LinearGradient(colors: [.white.opacity(0.24), .white.opacity(0)], startPoint: .top, endPoint: .center)).scaleEffect(0.87)
            Text(initial)
                .font(.broadcast(size * 0.62, italic: true))
                .foregroundStyle(.white)
                .shadow(color: Color(hex: paint[1]), radius: 0, x: size * 0.02, y: size * 0.025)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private var initial: String {
        (name.first { $0.isLetter || $0.isNumber } ?? name.first).map { String($0).uppercased() } ?? "?"
    }
}

extension Crest {
    init(_ player: DraftView.Player, size: CGFloat) {
        self.init(name: player.name, color: player.color, paint: player.paint, size: size)
    }
}

/// The studio: petrol blue with slow light moving through it.
struct StudioBackdrop: View {
    /// Off behind the draft, which lasts a while and has plenty moving already.
    var drifts = true

    @Environment(\.accessibilityReduceMotion) private var still
    @State private var swung = false

    private struct Ray: Shape {
        func path(in rect: CGRect) -> Path {
            Path { p in
                p.addLines([CGPoint(x: rect.midX - rect.width * 0.07, y: rect.minY), CGPoint(x: rect.midX + rect.width * 0.07, y: rect.minY),
                            CGPoint(x: rect.maxX, y: rect.maxY), CGPoint(x: rect.minX, y: rect.maxY)])
                p.closeSubpath()
            }
        }
    }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack(alignment: .topLeading) {
                Color.studio
                RadialGradient(colors: [Color(hex: "#1D5566"), .clear], center: UnitPoint(x: 0.8, y: 0), startRadius: 0, endRadius: max(w, h) * 0.75)
                ray(from: -22, to: -6, width: min(w * 0.5, 320), height: h * 1.3).offset(x: -w * 0.08, y: -h * 0.12)
                ray(from: 8, to: 24, width: min(w * 0.5, 320), height: h * 1.3).offset(x: w * 0.55, y: -h * 0.12)
            }
            .frame(width: w, height: h, alignment: .topLeading)
            .clipped()
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear {
            guard drifts, !still else { return }
            withAnimation(.easeInOut(duration: 17).repeatForever(autoreverses: true)) { swung = true }
        }
    }

    private func ray(from: Double, to: Double, width: CGFloat, height: CGFloat) -> some View {
        Ray()
            .fill(LinearGradient(colors: [Color(hex: "#56B2CC").opacity(0.26), .clear], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.8)))
            .frame(width: width, height: height)
            .rotationEffect(.degrees(swung ? to : from), anchor: .top)
    }
}

/// The big red button.
struct AirButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        configuration.label
            .font(.broadcast(26))
            .foregroundStyle(.white.opacity(isEnabled ? 1 : 0.55))
            .frame(maxWidth: .infinity, minHeight: 58)
            .background {
                shape.fill(isEnabled
                    ? LinearGradient(colors: [Color(hex: "#E5402B"), Color(hex: "#A81C10")], startPoint: .top, endPoint: .bottom)
                    : LinearGradient(colors: [Color(hex: "#1A4352"), Color(hex: "#102F3B")], startPoint: .top, endPoint: .bottom))
            }
            .overlay { shape.strokeBorder(LinearGradient(colors: [.white.opacity(isEnabled ? 0.5 : 0.16), .white.opacity(0.03)], startPoint: .top, endPoint: .bottom), lineWidth: 1.5) }
            .shadow(color: .black.opacity(0.35), radius: 12, y: 8)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.snappy(duration: 0.18), value: configuration.isPressed)
    }
}
