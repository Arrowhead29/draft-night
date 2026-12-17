import SwiftUI

// iPhone Duo. The cover screen is about 466×678pt; the open inner screen is about 951×669pt
// with the fold down the middle.

/// Two panes side by side on a wide screen (an open Duo, an iPad on its side), with the gap
/// exactly on the fold when there is one. On anything narrower only the main pane shows, so
/// the caller opens the detail as a sheet or a pushed screen there.
struct DuoPanes<Main: View, Detail: View>: View {
    /// Narrower than this, there's one pane.
    var minimumWidth: CGFloat = 700
    @ViewBuilder var main: () -> Main
    @ViewBuilder var detail: () -> Detail

    var body: some View {
        GeometryReader { geo in
            let twoPanes = geo.size.width >= minimumWidth && geo.size.width > geo.size.height
            let split = Self.split(width: geo.size.width, crease: Duo.fold(in: geo)?.frame)
            // The main pane stays the same view either way, so folding the phone keeps its state.
            HStack(spacing: 0) {
                main()
                    .frame(width: twoPanes ? split.main : geo.size.width)
                if twoPanes {
                    Color.clear.frame(width: split.gap)
                    detail()
                        .frame(maxWidth: .infinity)
                }
            }
        }
    }

    private static func split(width: CGFloat, crease: CGRect?) -> (main: CGFloat, gap: CGFloat) {
        if let crease, crease.height > crease.width, crease.minX > 200, crease.maxX < width - 200 {
            let main = crease.minX.rounded(.down)
            return (main, (crease.maxX - main).rounded(.up))
        }
        return ((width * 0.42).rounded(), 0)
    }
}

enum Duo {
    /// The fold crease, in this view's coordinates. `isActive` is true while the phone is
    /// partly folded. Nil on phones without a fold.
    static func fold(in geo: GeometryProxy) -> (frame: CGRect, isActive: Bool)? {
        if #available(iOS 27.1, *) {
            guard let region = geo.reservedRegions(kind: .division, options: .includeInactive).first,
                  region.frame.width > 0 || region.frame.height > 0 else { return nil }
            return (region.frame, region.isActive)
        }
        return nil
    }
}

extension View {
    /// Calls back when the Duo's hinge moves: true = partly open (the laptop pose), false = flat
    /// or closed, nil = no hinge.
    func onDuoHinge(_ action: @escaping (Bool?) -> Void) -> some View {
        modifier(HingeObserver(onChange: action))
    }
}

private struct HingeObserver: ViewModifier {
    var onChange: (Bool?) -> Void

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 27.1, *) {
            content.onHingeChange { _, context in
                guard let hinge = context.hinge else {
                    onChange(nil)
                    return
                }
                onChange(hinge.status == .partiallyOpen)
            }
        } else {
            content
        }
    }
}
