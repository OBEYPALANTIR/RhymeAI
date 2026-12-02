import CoreGraphics
import Testing
@testable import Writers_Block

struct EditorLayoutClearanceTests {
    @Test
    func frostedBarSurfacePolicyFallsBackToSolidOnlyWhenAccessibilityRequiresIt() {
        #expect(!FrostedBarSurfacePolicy.usesSolidFallback(reduceTransparency: false, increasedContrast: false))
        #expect(FrostedBarSurfacePolicy.usesSolidFallback(reduceTransparency: true, increasedContrast: false))
        #expect(FrostedBarSurfacePolicy.usesSolidFallback(reduceTransparency: false, increasedContrast: true))
        #expect(FrostedBarSurfacePolicy.usesSolidFallback(reduceTransparency: true, increasedContrast: true))
    }

    #if !os(macOS)
    @MainActor
    @Test
    func viewportBottomPaddingClearsOnlyKeyboardNeverFloatingButtons() {
        #expect(EditorView.viewportBottomPadding(keyboardVisible: false, keyboardHeight: 0) == 0)
        #expect(EditorView.viewportBottomPadding(keyboardVisible: false, keyboardHeight: 336) == 0)
        #expect(EditorView.viewportBottomPadding(keyboardVisible: true, keyboardHeight: 336) == 336)
    }

    @MainActor
    @Test
    func floatingActionClearanceReservesScrollSpaceWhenActionsAreVisible() {
        #expect(EditorView.iPhoneFloatingActionClearance(actionsVisible: false, keyboardVisible: false) == 0)
        #expect(EditorView.iPhoneFloatingActionClearance(actionsVisible: false, keyboardVisible: true) == 0)
        let phoneHiddenKeyboard = EditorView.iPhoneFloatingActionClearance(actionsVisible: true, keyboardVisible: false)
        let phoneShownKeyboard = EditorView.iPhoneFloatingActionClearance(actionsVisible: true, keyboardVisible: true)
        #expect(phoneHiddenKeyboard > RhymeAITokens.Touch.comfortable)
        #expect(phoneShownKeyboard > RhymeAITokens.Touch.comfortable)

        #expect(EditorView.iPadFloatingActionClearance(actionsVisible: false, isAccessibilitySize: false) == 0)
        let iPadStandard = EditorView.iPadFloatingActionClearance(actionsVisible: true, isAccessibilitySize: false)
        let iPadAccessibility = EditorView.iPadFloatingActionClearance(actionsVisible: true, isAccessibilitySize: true)
        #expect(iPadStandard > RhymeAITokens.Touch.comfortable)
        #expect(iPadAccessibility > iPadStandard)
    }
    #endif
}
