import SwiftUI

struct TemplatesView: View {
    @EnvironmentObject private var viewModel: EditorViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.appAppearanceStyle) private var appearance

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: RhymeAITokens.Spacing.sm) {
                    ForEach(SongTemplate.builtIn) { template in
                        Button {
                            viewModel.applyTemplate(template)
                            dismiss()
                        } label: {
                            HStack(spacing: RhymeAITokens.Spacing.lg) {
                                Image(systemName: template.icon)
                                    .font(.title2)
                                    .foregroundStyle(appearance.palette.action)
                                    .frame(width: RhymeAITokens.Touch.minimum, height: RhymeAITokens.Touch.minimum)
                                    .liquidGlassSurface(cornerRadius: RhymeAITokens.Radius.md)

                                VStack(alignment: .leading, spacing: RhymeAITokens.Spacing.xs) {
                                    Text(template.name)
                                        .font(.headline)
                                        .foregroundStyle(appearance.palette.primaryInk)
                                    Text(template.theme)
                                        .font(.caption)
                                        .foregroundStyle(appearance.palette.secondaryInk)
                                }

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
                .frame(maxWidth: RhymeAITokens.Layout.assistantReadableWidth)
                .frame(maxWidth: .infinity)
                .padding(RhymeAITokens.Spacing.md)
                .liquidGlassGroup(spacing: RhymeAITokens.Spacing.sm)
            }
            .background(AppWritingBackground())
            .navigationTitle("Song Templates")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                // Picking a template applies it at once, so the sheet ends with Done.
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

#Preview {
    TemplatesView()
        .environmentObject(EditorViewModel())
}
