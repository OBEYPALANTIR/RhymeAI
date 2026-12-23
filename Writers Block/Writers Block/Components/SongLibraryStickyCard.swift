import SwiftUI

extension SongSwatch {
    var color: Color { Color(hex: UInt32(rawValue.dropFirst(), radix: 16)!) }
}

#if os(iOS)
struct LibraryDrag {
    let id: String
    let start: CGPoint
    let center: CGPoint
    var offset: CGSize = .zero
    var moved = false

    mutating func move(to point: CGPoint) {
        offset = CGSize(width: point.x - start.x, height: point.y - start.y)
        moved = moved || hypot(offset.width, offset.height) > 10
    }

    func distance(to point: CGPoint) -> CGFloat {
        hypot(center.x + offset.width - point.x, center.y + offset.height - point.y)
    }

    func hovering(_ target: CGPoint) -> Bool { moved && distance(to: target) < 74 }
}

// UIKit arbitrates the hold against the enclosing scroll view's pan. Use
// window coordinates for deltas so rotating the paper never moves the finger.
private struct NoteHold: UIGestureRecognizerRepresentable {
    let enabled: Bool
    let handle: (UIGestureRecognizer.State, CGPoint) -> Void

    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let hold = UILongPressGestureRecognizer()
        hold.minimumPressDuration = 0.45
        hold.allowableMovement = 10
        return hold
    }

    func updateUIGestureRecognizer(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        recognizer.isEnabled = enabled
    }

    func handleUIGestureRecognizerAction(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        handle(recognizer.state, recognizer.location(in: nil))
    }
}

struct SongLibraryStickyCard: View {
    let song: SongProject
    let isCurrent: Bool
    let selecting: Bool
    let selected: Bool
    let target: CGPoint
    @Binding var drag: LibraryDrag?
    let tossIndex: Int?
    let crumpled: Bool
    let tap: () -> Void
    let customize: () -> Void
    let trash: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.appAppearanceStyle) private var appearance
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .headline) private var titleSize = 18.0
    @ScaledMetric(relativeTo: .caption2) private var footerSize = 12.0
    @State private var center = CGPoint.zero
    private let ink = Color(hex: 0x1a1917)
    private let shape = UnevenRoundedRectangle(topLeadingRadius: 8, bottomLeadingRadius: 8,
                                               bottomTrailingRadius: 20, topTrailingRadius: 8)

    private var paper: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(song.libraryTitle)
                .font(.system(size: titleSize, weight: .bold))
                .padding(.leading, selecting ? 22 : 0)
                .padding(.trailing, isCurrent ? 12 : 0)
            let preview = song.lyrics.split(whereSeparator: \.isNewline).prefix(2).joined(separator: "\n")
            if !preview.isEmpty {
                Text(preview)
                    .font(.footnote)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                    .opacity(0.72)
                    .padding(.top, 4)
            }
            if !song.tags.isEmpty {
                Text(song.tags.map { "#\($0)" }.joined(separator: "  "))
                    .font(.caption2.bold()).opacity(0.8).padding(.top, 6)
            }
            Spacer(minLength: 2)
            VStack(alignment: .leading, spacing: 0) {
                Text(song.updatedAt, format: .dateTime.month(.abbreviated).day().year())
                Text("\(SyllableCounter.wordCount(song.lyrics)) words")
            }
            .font(.system(size: footerSize))
            .opacity(0.68) // 4.5:1 or better on every note colour
        }
        .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
        .padding(.horizontal, 16).padding(.top, 18).padding(.bottom, 14)
        .frame(maxWidth: .infinity, minHeight: 152, alignment: .leading)
        .background(song.swatch.color)
        .overlay(alignment: .topTrailing) {
            if isCurrent {
                Circle().frame(width: 9, height: 9).padding(.top, 12).padding(.trailing, 14)
                    .accessibilityHidden(true)
            }
        }
        .overlay(alignment: .topLeading) {
            if selecting {
                Circle().fill(selected ? ink : .white.opacity(0.35))
                    .overlay { Circle().strokeBorder(ink.opacity(0.55), lineWidth: 2) }
                    .overlay {
                        if selected { Image(systemName: "checkmark").resizable().scaledToFit().padding(5).foregroundStyle(.white) }
                    }
                    .frame(width: 22, height: 22).padding(.top, 9).padding(.leading, 10)
            }
        }
        .foregroundStyle(ink)
        .clipShape(shape)
    }

    var body: some View {
        let held = drag?.id == song.id
        let moving = held && drag?.moved == true
        let near = moving ? max(0, 1 - (drag?.distance(to: target) ?? 240) / 240) : 0
        let tossing = tossIndex != nil
        let fold = reduced ? 0 : tossing && crumpled ? 1 : min(1, max(0, (near - 0.25) / 0.55))
        let offset = moving ? drag?.offset ?? .zero : .zero
        let tilt = moving ? min(6, max(-6, offset.width * 0.04)) * (1 - near) + fold * 140 : held ? -1.5 : 0
        let scale = held ? 1.05 - near * 0.45 : selected ? 0.96 : 1
        let delay = Double(tossIndex ?? 0) * 0.06
        let fly = Animation.timingCurve(0.5, 0, 0.9, 0.4, duration: 0.32).delay(delay)
        let delta = CGSize(width: target.x - center.x, height: target.y - center.y)
        let seed = song.id.utf8.reduce(0) { ($0 + Int($1)) % 360 }

        paper
            .overlay {
                if fold > 0 {
                    Creases(seed: seed).background(song.swatch.color).opacity(fold * 0.92)
                }
            }
            .clipShape(Crumple(amount: fold, seed: seed))
            .overlay {
                if selected && !tossing { shape.stroke(appearance.palette.action, lineWidth: 3).padding(-4) }
            }
            .shadow(color: appearance.palette.shadowInk.opacity(held ? 0.5 : 0.22), radius: held ? 18 : 7, y: held ? 18 : 6)
            .scaleEffect(reduced ? 1 : tossing ? (crumpled ? 0.18 : 0.12) : scale)
            .rotationEffect(.degrees(reduced ? 0 : tossing ? (crumpled ? 320 : 24) : Double(tilt)))
            .offset(tossing && !reduced ? delta : offset)
            .animation(tossing ? fly : reduced ? nil : moving ? .linear(duration: 0.09) : .timingCurve(0.2, 0.9, 0.3, 1.05, duration: held ? 0.22 : 0.42), value: offset)
            .animation(reduced ? nil : tossing ? fly : .timingCurve(0.2, 0.9, 0.3, 1.05, duration: 0.22), value: held)
            .animation(reduced ? nil : fly, value: tossing)
            .opacity(tossing ? 0 : drag != nil && !held ? 0.6 : 1)
            .animation(tossing && !reduced ? .easeIn(duration: 0.22).delay(delay + 0.1) : .easeInOut(duration: 0.2), value: tossing)
            .frame(maxWidth: .infinity)
            .onGeometryChange(for: CGPoint.self) { proxy in
                let frame = proxy.frame(in: .named("songBoard"))
                return CGPoint(x: frame.midX, y: frame.midY)
            } action: { center = $0 }
            .contentShape(Rectangle())
            .onTapGesture(perform: tap)
            .gesture(NoteHold(enabled: !selecting, handle: handle))
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
            .accessibilityValue(isCurrent ? "Currently open" : "")
            .accessibilityAction { tap() }
            .accessibilityAction(named: "Customize", customize)
            .accessibilityAction(named: "Move to Trash", trash)
            .zIndex(held || tossing ? 2 : 0)
    }

    private func handle(_ state: UIGestureRecognizer.State, point: CGPoint) {
        guard !selecting else { return }
        switch state {
        case .began:
            drag = LibraryDrag(id: song.id, start: point, center: center)
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        case .changed: drag?.move(to: point)
        case .ended:
            drag?.move(to: point)
            if drag?.hovering(target) == true { trash() }
            else if drag?.moved == false { customize() }
            drag = nil
        default: drag = nil
        }
    }
}

private struct Crumple: Shape {
    var amount: CGFloat
    let seed: Int
    var animatableData: CGFloat {
        get { amount }
        set { amount = newValue }
    }

    func path(in rect: CGRect) -> Path {
        guard amount > 0 else { return Path(rect) }
        func noise(_ k: Int) -> CGFloat {
            let value = sin(CGFloat(seed) * 12.9898 + CGFloat(k) * 78.233) * 43758.5453
            return value - floor(value)
        }
        var path = Path()
        for k in 0..<16 {
            let t = CGFloat(k % 4) / 4
            let x = [t, 1, 1 - t, 0][k / 4] * 168 - 84
            let y = [0, t, 1, 1 - t][k / 4] * 150 - 75
            let angle = atan2(y, x) + (noise(k) - 0.5) * 0.35
            let radius = 37 * (0.8 + 0.4 * noise(k + 31))
            let wobble = sin(.pi * min(1, amount * 1.4)) * 10 * (noise(k + 57) - 0.5)
            let dx = x + (cos(angle) * radius - x) * amount + wobble
            let dy = y + (sin(angle) * radius - y) * amount - wobble
            let point = CGPoint(x: rect.midX + dx * rect.width / 168, y: rect.midY + dy * rect.height / 150)
            if k == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        return path
    }
}

private struct Creases: View {
    let seed: Int

    var body: some View {
        Canvas { context, size in
            context.translateBy(x: size.width / 2, y: size.height / 2)
            let bands: [[Double]] = [[-0.22, 0.18, -0.12, 0.22, -0.2], [0.16, -0.18, 0.1, -0.16], [-0.12, 0.14, -0.1]]
            let stops: [[CGFloat]] = [[0, 0.18, 0.34, 0.52, 0.63, 1], [0, 0.28, 0.47, 0.71, 1], [0, 0.4, 0.58, 1]]
            for i in (0..<3).reversed() {
                var layer = context
                layer.rotate(by: .degrees(Double(seed + i * 70)))
                for (j, alpha) in bands[i].enumerated() {
                    let rect = CGRect(x: -size.width, y: (stops[i][j] - 0.5) * size.height,
                                      width: size.width * 2, height: (stops[i][j + 1] - stops[i][j]) * size.height)
                    layer.fill(Path(rect), with: .color((alpha < 0 ? Color.black : .white).opacity(abs(alpha))))
                }
            }
        }
    }
}

struct LibraryTrashTarget: View {
    let hover: Bool
    let gulp: Bool
    @Environment(\.appAppearanceStyle) private var appearance
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        let animateGulp = gulp && !reduced
        ZStack {
            Path { path in
                path.addLines([CGPoint(x: 6, y: 9), CGPoint(x: 7, y: 20), CGPoint(x: 17, y: 20), CGPoint(x: 18, y: 9)])
                for x in [10, 14] { path.addLines([CGPoint(x: x, y: 12), CGPoint(x: x, y: 17)]) }
            }.stroke(style: StrokeStyle(lineWidth: 1.9, lineCap: .round, lineJoin: .round))
            Path { path in
                path.addLines([CGPoint(x: 3.5, y: 6.5), CGPoint(x: 20.5, y: 6.5)])
                path.addRect(CGRect(x: 9, y: 4, width: 6, height: 2.5))
            }.stroke(style: StrokeStyle(lineWidth: 1.9, lineCap: .round, lineJoin: .round))
                .rotationEffect(.degrees(hover && !reduced ? -28 : 0), anchor: UnitPoint(x: 0.21, y: 0.33))
        }
        .frame(width: 24, height: 24).scaleEffect(1.25)
        .foregroundStyle(hover ? appearance.palette.canvas : appearance.palette.error)
        .frame(width: 72, height: 72)
        .background(hover ? appearance.palette.error : appearance.palette.surfaceHigh, in: Circle())
        .shadow(color: appearance.palette.shadowInk.opacity(0.35), radius: 11, y: 8)
        .scaleEffect(hover && !reduced ? 1.18 : 1)
        .animation(reduced ? nil : .timingCurve(0.2, 0.9, 0.3, 1.05, duration: 0.26), value: hover)
        .keyframeAnimator(initialValue: 1.0, trigger: gulp) { view, scale in
            view.scaleEffect(animateGulp ? scale : 1)
        } keyframes: { _ in
            MoveKeyframe(1.18)
            CubicKeyframe(0.92, duration: 0.135)
            CubicKeyframe(1, duration: 0.165)
        }
    }
}
#endif
