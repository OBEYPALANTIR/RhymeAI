import SwiftUI

struct ExportSheet: View {
    @Environment(\.appAppearanceStyle) private var appearance

    var onPick: (ExportFormat) -> Void
    var onDismiss: () -> Void

    var body: some View {
        NavigationStack {
            // Scrolls so larger text sizes wrap instead of truncating.
            ScrollView {
                VStack(alignment: .leading, spacing: RhymeAITokens.Spacing.sm) {
                    Text("Pick a format. Save anywhere — Drive, Files, local — via the system picker.")
                        .font(.callout)
                        .foregroundStyle(appearance.palette.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, RhymeAITokens.Spacing.xxs)

                    ForEach(ExportFormat.allCases) { format in
                        Button {
                            onPick(format)
                        } label: {
                            // The Templates card: the same icon tile, padding and radius.
                            HStack(spacing: RhymeAITokens.Spacing.lg) {
                                Image(systemName: format.iconSystemName)
                                    .font(.title2)
                                    .foregroundStyle(appearance.palette.action)
                                    .frame(width: RhymeAITokens.Touch.minimum, height: RhymeAITokens.Touch.minimum)
                                    .liquidGlassSurface(cornerRadius: RhymeAITokens.Radius.md)
                                VStack(alignment: .leading, spacing: RhymeAITokens.Spacing.xs) {
                                    Text(format.label)
                                        .font(.headline)
                                        .foregroundStyle(appearance.palette.primaryInk)
                                    Text(format.description)
                                        .font(.caption)
                                        .foregroundStyle(appearance.palette.secondaryInk)
                                }
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption)
                                    .foregroundStyle(appearance.palette.secondaryInk)
                            }
                            .padding(RhymeAITokens.Spacing.lg)
                            .frame(minHeight: RhymeAITokens.Touch.minimum)
                            .surfaceLevel(.raised, cornerRadius: RhymeAITokens.Radius.lg)
                        }
                        .buttonStyle(.rhymePress)
                    }
                }
                .padding(RhymeAITokens.Spacing.md)
                .liquidGlassGroup(spacing: RhymeAITokens.Spacing.sm)
            }
            .background(AppWritingBackground())
            .navigationTitle("Export Song")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: onDismiss)
                }
            }
        }
    }
}
