import Foundation
import Testing
@testable import Writers_Block

struct FirstRunTutorialTests {
    @Test
    func onlyAnEmptyUnseenLibraryOpensOnTheTutorial() {
        #expect(FirstRunTutorial.decide(seen: false, libraryCount: 0, busy: false) == .show)
        #expect(FirstRunTutorial.decide(seen: true, libraryCount: 0, busy: false) == .leave)
        // Someone with work here already is never treated as new, even while busy.
        #expect(FirstRunTutorial.decide(seen: false, libraryCount: 1, busy: false) == .markSeen)
        #expect(FirstRunTutorial.decide(seen: false, libraryCount: 1, busy: true) == .markSeen)
    }

    @Test
    func aBusyOrUnreadableLaunchAsksAgainNextTime() {
        #expect(FirstRunTutorial.decide(seen: false, libraryCount: 0, busy: true) == .leave)
        #expect(FirstRunTutorial.decide(seen: false, libraryCount: nil, busy: false) == .leave)
    }

    @Test
    func pagesRunInOrderAndEndOnWriting() {
        var page = TutorialPage.welcome
        var visited = [page]
        while let next = page.next {
            #expect(next.previous == page)
            page = next
            visited.append(page)
        }
        #expect(visited == TutorialPage.allCases)
        #expect(TutorialPage.welcome.previous == nil)
        #expect(page.primaryAction == "Start writing")
    }

    #if DEBUG
    @Test
    func uiTestLaunchesLeaveTheTutorialOutUnlessTheyAskForIt() {
        #expect(UITestFlags.suppressesTutorial(arguments: ["app", "--ui-test-in-memory-store"]))
        #expect(!UITestFlags.suppressesTutorial(arguments: ["app", "--ui-test-in-memory-store", UITestFlags.showTutorial]))
        #expect(!UITestFlags.suppressesTutorial(arguments: ["app"]))
    }
    #endif
}
