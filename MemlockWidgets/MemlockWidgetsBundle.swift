import SwiftUI
import WidgetKit

@main
struct MemlockWidgetsBundle: WidgetBundle {
    var body: some Widget {
        TodayWidget()
        StreakWidget()
        OpenCameraControl()
    }
}
