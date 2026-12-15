import SwiftUI
import WidgetKit

@main
struct WritersBlockWidgets: WidgetBundle {
    var body: some Widget {
        OneLinersWidget()
        #if os(iOS)
        OneLinerRecordControl()
        OneLinerTypeControl()
        OneLinerRecordingActivity()
        VoiceMemoRecordingActivity()
        #endif
    }
}
