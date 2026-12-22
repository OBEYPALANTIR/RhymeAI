#if os(iOS)
import SwiftUI

enum LibraryAction: Int, CaseIterable {
    case newSong, importSong, template, oneLiners

    var title: String {
        switch self {
        case .newSong: "New Song"
        case .importSong: "Import Song"
        case .template: "Template"
        case .oneLiners: "One Liners"
        }
    }

    var icon: String {
        switch self {
        case .newSong: "plus"
        case .importSong: "square.and.arrow.down"
        case .template: "doc.text"
        case .oneLiners: "text.quote"
        }
    }

    static let radius: CGFloat = 128

    func angle(left: Bool) -> Angle {
        .degrees(Double(rawValue) * (left ? 30 : -30))
    }
}

struct SongLibraryFeatherMenu: View {
    @Binding var open: Bool
    let perform: (LibraryAction) -> Void
    @AppStorage(DominantHand.storageKey) private var hand = DominantHand.right.rawValue
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.appAppearanceStyle) private var appearance
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @AccessibilityFocusState private var focused: LibraryAction?
    @State private var armsMounted = false
    @State private var fannedOut = false
    private var left: Bool { DominantHand.resolve(hand) == .left }

    var body: some View {
        // The radial labels have fixed clearance between adjacent arms.
        let stacked = dynamicTypeSize > .large
        VStack(alignment: left ? .leading : .trailing, spacing: 12) {
            if stacked && open {
                ScrollView {
                    VStack(spacing: 12) {
                        ForEach(LibraryAction.allCases, id: \.self) { action in
                            Button {
                                open = false
                                perform(action)
                            } label: {
                                Label(action.title, systemImage: action.icon)
                                    .font(.headline)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .padding(12)
                                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                    .contentShape(Rectangle())
                            }
                            .accessibilityFocused($focused, equals: action)
                        }
                    }
                }
                .scrollBounceBehavior(.basedOnSize)
                .foregroundStyle(appearance.palette.primaryInk)
                .background(appearance.palette.surfaceHigh, in: RoundedRectangle(cornerRadius: 20))
            }
            ZStack {
                if !stacked && armsMounted {
                    ForEach(LibraryAction.allCases, id: \.self) { action in
                        arm(action)
                    }
                }
                Button { open.toggle() } label: {
                    Quill().fill(appearance.palette.onAction)
                        .frame(width: 64, height: 64)
                        .background(appearance.palette.action, in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(FeatherPress(reduced: reduced))
                .accessibilityLabel(open ? "Close new menu" : "New")
                .accessibilityValue(open ? "Expanded" : "Collapsed")
            }
        }
        .shadow(color: appearance.palette.shadowInk.opacity(0.25), radius: 7, y: 6)
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity, alignment: left ? .leading : .trailing)
        .environment(\.layoutDirection, .leftToRight)
        .task(id: open) {
            if open {
                armsMounted = true
                await Task.yield()
                guard !Task.isCancelled else { return }
                fannedOut = true
                try? await Task.sleep(for: .milliseconds(260))
                if !Task.isCancelled && open { focused = .newSong }
            } else {
                fannedOut = false
                try? await Task.sleep(for: .milliseconds(reduced ? 280 : 240))
                if !Task.isCancelled && !open { armsMounted = false }
            }
        }
    }

    private func arm(_ action: LibraryAction) -> some View {
        let travel = fannedOut || reduced
        let angle = travel ? action.angle(left: left) : Angle.zero
        let delay = fannedOut ? 0.06 + Double(action.rawValue) * 0.04 : Double(3 - action.rawValue) * 0.02
        let fade = Animation.timingCurve(0.4, 0, 0.2, 1, duration: 0.26)
        let close = Animation.timingCurve(0.4, 0, 1, 1, duration: 0.16)
        let motion = fannedOut ? Animation.spring(response: 0.42, dampingFraction: 0.80) : close
        let label = fannedOut ? Animation.timingCurve(0.4, 0, 0.2, 1, duration: 0.16).delay(delay + 0.26)
                              : Animation.timingCurve(0.4, 0, 1, 1, duration: 0.1)
        let icon = Image(systemName: action.icon)
            .font(.title2.weight(.medium))
            .foregroundStyle(appearance.palette.onAction)
            .frame(width: 48, height: 48)
            .background(appearance.palette.action, in: Circle())
            .opacity(fannedOut ? 1 : 0)
            .animation(reduced ? fade : (fannedOut ? .easeInOut(duration: 0.16) : close).delay(delay), value: fannedOut)
        let title = Text(action.title)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(appearance.palette.action)
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(appearance.palette.canvas, in: RoundedRectangle(cornerRadius: 8))
            .fixedSize()
            .opacity(fannedOut ? 1 : 0)
            .animation(reduced ? fade : label, value: fannedOut)
        return Button {
            open = false
            perform(action)
        } label: {
            // The title is part of the button's own bounds: a tap that ends outside them is cancelled.
            Group {
                if action == .newSong {
                    VStack(spacing: 5) { title; icon }
                } else {
                    HStack(spacing: 8) {
                        if left { icon; title } else { title; icon }
                    }
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(action.title)
        .accessibilityFocused($focused, equals: action)
        .accessibilityHidden(!open)
        .allowsHitTesting(open)
        // The icon alone sets the arm's place, so it scales and turns about its own centre.
        .frame(width: 48, height: 48, alignment: action == .newSong ? .bottom : left ? .leading : .trailing)
        .scaleEffect(travel ? 1 : 0.4)
        .rotationEffect(-angle)
        .offset(y: travel ? -LibraryAction.radius : 0)
        .rotationEffect(angle, anchor: .center)
        .animation(reduced ? nil : motion.delay(delay), value: fannedOut)
    }
}

private struct FeatherPress: ButtonStyle {
    let reduced: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduced ? 0.98 : 1)
            .animation(.timingCurve(0.4, 0, 0.2, 1, duration: 0.16), value: configuration.isPressed)
            .sensoryFeedback(.impact(weight: .light), trigger: configuration.isPressed) { _, pressed in pressed }
    }
}

private struct Quill: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        for polygon in [[(1063,580),(1296,765),(1240,836),(1007,651)],
                        [(805,769),(992,669),(1226,855),(1173,1060),(675,1352),(920,1041),
                         (975,1032),(968,941),(876,955),(881,1010),(635,1322)]] {
            path.addLines(polygon.map {
                CGPoint(x: CGFloat($0.0 - 244) * rect.width / 1444, y: CGFloat($0.1 - 244) * rect.height / 1444)
            })
            path.closeSubpath()
        }
        return path
    }
}
#endif
