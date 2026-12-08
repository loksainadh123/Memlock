import SwiftUI

enum AppTab: Hashable {
    case memories, camera, profile
}

/// The three tabs, with the camera in the middle and selected at launch
/// (so opening Memlock goes straight to the camera, like Snapchat).
struct MainView: View {
    @Environment(AppRouter.self) private var router
    @State private var tab: AppTab = .camera

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()

            switch tab {
            case .memories:
                MemoriesScreen(openCamera: { select(.camera) })
            case .camera:
                CameraScreen(showMemories: { select(.memories) })
            case .profile:
                ProfileScreen()
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            MemlockTabBar(selection: $tab)
        }
        .background { WidgetSyncer() }
        // The camera is full screen, so hide the clock and battery there.
        .statusBarHidden(tab == .camera)
        .sensoryFeedback(.selection, trigger: tab)
        // A reminder notification was tapped: go to the camera.
        .onChange(of: router.openCameraRequested, initial: true) { _, requested in
            guard requested else { return }
            router.openCameraRequested = false
            tab = .camera
        }
    }

    private func select(_ newTab: AppTab) {
        tab = newTab
    }
}

/// Custom tab bar matching the design: cream bar, olive selected item.
struct MemlockTabBar: View {
    @Binding var selection: AppTab

    var body: some View {
        HStack(spacing: 0) {
            item(.memories, title: "Memories", icon: "photo")
            item(.camera, title: "Camera", icon: "camera")
            item(.profile, title: "Profile", icon: "person")
        }
        .padding(.top, 10)
        .padding(.bottom, 2)
        .background {
            Theme.background
                .ignoresSafeArea(edges: .bottom)
                .shadow(color: .black.opacity(selection == .camera ? 0 : 0.06), radius: 8, y: -2)
        }
    }

    private func item(_ tab: AppTab, title: String, icon: String) -> some View {
        let isSelected = selection == tab
        return Button {
            selection = tab
        } label: {
            VStack(spacing: 4) {
                Image(systemName: isSelected ? "\(icon).fill" : icon)
                    .font(.system(size: 22, weight: isSelected ? .semibold : .regular))
                    .frame(height: 26)
                Text(title)
                    .font(.caption.weight(isSelected ? .semibold : .regular))
            }
            .foregroundStyle(isSelected ? Theme.accent : Theme.muted)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle(scale: 0.9))
        .accessibilityLabel(title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
