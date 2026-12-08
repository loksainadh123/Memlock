import AppIntents
import SwiftUI
import WidgetKit

/// A Control Center (and Lock Screen / Action button) control that opens the camera.
struct OpenCameraControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.memlock.app.camera-control") {
            ControlWidgetButton(action: OpenCameraIntent()) {
                Label("Memlock Camera", systemImage: "camera.fill")
            }
        }
        .displayName("Memlock Camera")
        .description("Open Memlock straight to the camera.")
    }
}
