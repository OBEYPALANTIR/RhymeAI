#if os(iOS)
import SwiftUI

struct LibraryChip: View {
    let title: String
    let state: SongProject.TagState
    let action: () -> Void

    var body: some View {
        let on = state == .full
        let mixed = state == .mixed
        Button(action: action) {
            Text(title)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color(hex: on ? 0x141413 : 0xc4beb3))
                .padding(.horizontal, 14)
                .frame(minHeight: 36)
                .background(Color(hex: on ? 0xf6f2e8 : 0x1c1c1b), in: Capsule())
                .overlay {
                    Capsule().strokeBorder(Color(hex: mixed ? 0xc4beb3 : 0x3a3a37),
                                           style: StrokeStyle(lineWidth: on ? 0 : 1, dash: mixed ? [4, 3] : []))
                }
                .frame(minHeight: 44)
                .contentShape(Capsule())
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
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(heading).font(.headline)
                    Spacer()
                    if mode == .customize {
                        Button("Select more") { close(more: true) }
                            .foregroundStyle(Color(hex: 0xc4beb3))
                    }
                    Button("Done") { close(more: false) }
                }
                .font(.subheadline.weight(.semibold))
                .frame(minHeight: 44)

                if mode == .customize, let song = songs.first {
                    TextField("Song name", text: $name)
                        .padding(12)
                        .background(Color(hex: 0x1c1c1b), in: RoundedRectangle(cornerRadius: 14))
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

                if failed { Text("Couldn’t save changes. Try again.").foregroundStyle(Color(hex: 0xff8a80)) }
                if let feedback {
                    Text(feedback).font(.subheadline).foregroundStyle(Color(hex: 0x6ee7b7))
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
                HStack {
                    HStack {
                        Text("#")
                        TextField("new tag", text: $input)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .onSubmit { apply(input, adding: true) }
                    }
                    .padding(12)
                    .background(Color(hex: 0x1c1c1b), in: RoundedRectangle(cornerRadius: 14))
                    Button("Add") { apply(input, adding: true) }
                        .font(.subheadline.bold())
                        .foregroundStyle(Color(hex: 0x141413))
                        .padding(.horizontal, 16).frame(height: 44)
                        .background(Color(hex: 0xf6f2e8), in: Capsule())
                        .disabled(SongProject.normalizedTag(input).isEmpty)
                }
            }
            .padding(16)
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color(hex: 0xf6f2e8))
        .environment(\.colorScheme, .dark)
        .presentationBackground(Color(hex: 0x232322))
        .presentationCornerRadius(24)
        .presentationDetents([.medium, .large])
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
