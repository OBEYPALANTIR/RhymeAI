import CoreGraphics
import Testing
@testable import Writers_Block

struct MotionPolicyTests {
    /// Ink and Paper dissolve; any switch across light and dark applies at once.
    @Test func appearanceDissolvesOnlyWithinOnePolarity() {
        #expect(AppearanceCrossfade.dissolves(from: .ink, to: .paper))
        #expect(AppearanceCrossfade.dissolves(from: .paper, to: .ink))
        #expect(!AppearanceCrossfade.dissolves(from: .paper, to: .graphite))
        #expect(!AppearanceCrossfade.dissolves(from: .graphite, to: .ink))
    }

    /// The row asks for the widest label at every slot, so it only fits when all do.
    @Test func equalWidthRowIdealWidthUsesTheWidestChild() {
        let widestThreeTimesPlusGaps: CGFloat = 106 * 3 + 16
        #expect(EqualWidthRow.idealWidth(childWidths: [79, 106, 80], spacing: 8) == widestThreeTimesPlusGaps)
        #expect(EqualWidthRow.idealWidth(childWidths: [], spacing: 8) == 0)
    }
}
