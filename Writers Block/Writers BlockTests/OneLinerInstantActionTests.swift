import Foundation
import Testing
@testable import Writers_Block

struct OneLinerInstantActionTests {
    @Test
    func preferenceDefaultsToKeyboardAndRoundTripsThroughDefaults() throws {
        let suiteName = "OneLinerInstantActionTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        #expect(OneLinerInstantAction.storageKey == "oneLinerInstantAction")
        // Nothing stored yet: Keyboard.
        #expect(OneLinerInstantAction.resolve(defaults.string(forKey: OneLinerInstantAction.storageKey)) == .keyboard)

        for action in OneLinerInstantAction.allCases {
            defaults.set(action.rawValue, forKey: OneLinerInstantAction.storageKey)
            #expect(OneLinerInstantAction.resolve(defaults.string(forKey: OneLinerInstantAction.storageKey)) == action)
        }
    }

    @Test
    func unknownValuesFallBackToKeyboard() {
        #expect(OneLinerInstantAction.resolve(nil) == .keyboard)
        #expect(OneLinerInstantAction.resolve("") == .keyboard)
        #expect(OneLinerInstantAction.resolve("Mic") == .keyboard, "Raw values are lowercase, as Android stores them")
        #expect(OneLinerInstantAction.resolve("camera") == .keyboard)
    }

    @Test
    func settingsListsKeyboardThenMicWithSharedRawValues() {
        #expect(OneLinerInstantAction.allCases.map(\.displayName) == ["Keyboard", "Mic"])
        #expect(OneLinerInstantAction.allCases.map(\.rawValue) == ["keyboard", "mic"])
        #expect(OneLinerInstantAction.allCases.map(\.id) == ["keyboard", "mic"])
    }

    @Test
    func eachActionOpensItsCaptureMode() {
        #expect(OneLinerInstantAction.keyboard.captureMode.id == OneLinerCaptureMode.type.id)
        #expect(OneLinerInstantAction.mic.captureMode.id == OneLinerCaptureMode.record.id)
    }
}
