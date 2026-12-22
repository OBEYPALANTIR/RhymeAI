#if os(iOS)
import SwiftUI

struct LibraryChip: View {
    @Environment(\.appAppearanceStyle) private var appearance
    let title: String
    let state: SongProject.TagState
    let action: () -> Void

    var body: some View {
        let on = state == .full
        let mixed = state == .mixed
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(on ? appearance.palette.onAction : appearance.palette.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, 5).padding(.horizontal, 14)
                .frame(minHeight: 36)
                .background(on ? appearance.palette.action : appearance.palette.raisedSurface, in: RoundedRectangle(cornerRadius: 18))
                .overlay {
                    RoundedRectangle(cornerRadius: 18).strokeBorder(mixed ? appearance.palette.outlineStrong : appearance.palette.outline,
                                           style: StrokeStyle(lineWidth: on ? 0 : 1, dash: mixed ? [4, 3] : []))
                }
                .frame(minHeight: 44)
                .contentShape(RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityValue(mixed ? "Mixed" : "")
    }
}

enum LibrarySheet: Int, Identifiable {
    case customize, tag
    var id: Int { rawValue }
}

struct SongLibrarySheets: View {
    @Environment(\.appAppearanceStyle) private var appearance
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let mode: LibrarySheet
    let songs: [SongProject]
    let tags: [String]
    let finish: () -> Void
    @EnvironmentObject private var model: EditorViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var originalName = ""
    @State private var input = ""
    @State private var available: Set<String> = []
    @State private var feedback: String?
    @State private var failed = false

    private var heading: String {
        mode == .customize ? "Customize" : "Tag \(songs.count) \(songs.count == 1 ? "song" : "songs")"
    }

    var body: some View {
        let stacked = dynamicTypeSize.isAccessibilitySize
        let row = stacked ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout())
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                row {
                    Text(heading).font(.headline)
                    if !stacked { Spacer() }
                    if mode == .customize {
                        Button("Select more") { close(more: true) }
                            .foregroundStyle(appearance.palette.secondaryInk)
                    }
                    Button("Done") { close(more: false) }
                }
                .font(.subheadline.weight(.semibold))
                .frame(minHeight: 44)

                if mode == .customize, let song = songs.first {
                    TextField("", text: $name, prompt: Text("Song name").foregroundStyle(appearance.palette.placeholder))
                        .padding(12)
                        .background(appearance.palette.raisedSurface, in: RoundedRectangle(cornerRadius: 14))
                        .onSubmit { close(more: false) }
                    HStack(spacing: 0) {
                        ForEach(SongSwatch.allCases, id: \.self) { swatch in
                            let on = song.swatch == swatch
                            Button {
                                failed = !model.updateSong(song, color: swatch)
                            } label: {
                                Circle().fill(swatch.color)
                                    .frame(width: 36, height: 36)
                                    .overlay { if on { Circle().stroke(lineWidth: 2).padding(-3) } }
                                    .frame(maxWidth: .infinity, minHeight: 44)
                                    .contentShape(Rectangle())
                            }
                            .accessibilityLabel(swatch.name)
                            .accessibilityAddTraits(on ? .isSelected : [])
                        }
                    }
                }

                if failed { Text("Couldn’t save changes. Try again.").foregroundStyle(appearance.palette.error) }
                if let feedback {
                    Text(feedback).font(.subheadline).foregroundStyle(appearance.palette.success)
                        .task(id: feedback) {
                            try? await Task.sleep(for: .milliseconds(2200))
                            if !Task.isCancelled { self.feedback = nil }
                        }
                }

                TagFlow {
                    ForEach(available.union(tags).sorted(), id: \.self) { tag in
                        LibraryChip(title: "#\(tag)", state: SongProject.tagState(tag, in: songs)) {
                            apply(tag)
                        }
                    }
                }
                row {
                    HStack {
                        Text("#")
                        TextField("", text: $input, prompt: Text("new tag").foregroundStyle(appearance.palette.placeholder))
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .onSubmit { apply(input, adding: true) }
                    }
                    .padding(12)
                    .background(appearance.palette.raisedSurface, in: RoundedRectangle(cornerRadius: 14))
                    Button("Add") { apply(input, adding: true) }
                        .font(.subheadline.bold())
                        .foregroundStyle(appearance.palette.onAction)
                        .padding(.horizontal, 16).frame(minHeight: 44)
                        .background(appearance.palette.action, in: RoundedRectangle(cornerRadius: 18))
                        .disabled(SongProject.normalizedTag(input).isEmpty)
                }
            }
            .padding(16)
        }
        .buttonStyle(.plain)
        .foregroundStyle(appearance.palette.primaryInk)
        .environment(\.colorScheme, appearance.preferredColorScheme)
        .presentationBackground(appearance.palette.surface)
        .presentationCornerRadius(24)
        .presentationDetents(stacked ? [.large] : [.medium, .large])
        .interactiveDismissDisabled(name != originalName)
        .onAppear {
            originalName = songs.first?.title ?? ""
            name = originalName
            available = Set(tags)
        }
    }

    private func close(more: Bool) {
        if mode == .customize, name != originalName, let song = songs.first,
           !model.updateSong(song, title: name) {
            failed = true
            return
        }
        dismiss()
        if mode == .customize && !more { finish() }
    }

    private func apply(_ value: String, adding: Bool = false) {
        let tag = SongProject.normalizedTag(value)
        guard !tag.isEmpty else { return }
        let removing = !adding && SongProject.tagState(tag, in: songs) == .full
        failed = !model.toggleSongTag(tag, on: songs, addOnly: adding)
        guard !failed else { return }
        available.insert(tag)
        if adding { input = "" }
        feedback = (removing ? "Removed #\(tag) from " : "Added #\(tag) to ") +
            "\(songs.count) \(songs.count == 1 ? "song" : "songs")"
    }
}

private struct TagFlow: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        return layout(width, subviews, at: nil)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        _ = layout(bounds.width, subviews, at: bounds.origin)
    }

    private func layout(_ width: CGFloat, _ views: Subviews, at origin: CGPoint?) -> CGSize {
        var x: CGFloat = 0, y: CGFloat = 0, height: CGFloat = 0, used: CGFloat = 0
        for view in views {
            let size = view.sizeThatFits(.unspecified)
            let w = min(width, size.width)
            if x > 0 && x + w > width { x = 0; y += height; height = 0 }
            let proposal = ProposedViewSize(width: w, height: nil)
            if let origin { view.place(at: CGPoint(x: origin.x + x, y: origin.y + y), proposal: proposal) }
            height = max(height, view.sizeThatFits(proposal).height)
            used = max(used, x + w)
            x += w + 8
        }
        return CGSize(width: used, height: y + height)
    }
}
#endif
