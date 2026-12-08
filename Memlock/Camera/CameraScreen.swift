import AVFoundation
import SwiftUI
import SwiftData
import UIKit

/// The camera tab, and the first thing you see when Memlock opens.
struct CameraScreen: View {
    var showMemories: () -> Void

    @Environment(CameraModel.self) private var camera
    @Environment(LocationService.self) private var location
    @AppStorage(Prefs.stampPhotos) private var stampEnabled = true
    @AppStorage(Prefs.ghostOverlay) private var ghostEnabled = false
    @State private var showGhostHint = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL

    @Query(Self.latestMemoryDescriptor) private var latest: [Memory]

    @State private var draft: PhotoDraft?
    @State private var focus: FocusMark?
    @State private var showFlash = false
    @State private var showSavedToast = false
    @State private var pinchStartZoom: CGFloat = 1
    @State private var flipTurns = 0
    @State private var shutterTaps = 0
    /// The just-saved photo, flying from the middle of the screen into the thumbnail.
    @State private var savedPhoto: UIImage?
    @State private var flyingPhoto: UIImage?
    @State private var flyLanded = false
    @State private var thumbnailFrame: CGRect = .zero

    private static var latestMemoryDescriptor: FetchDescriptor<Memory> {
        var descriptor = FetchDescriptor<Memory>(sortBy: [SortDescriptor(\.createdAt, order: .reverse)])
        descriptor.fetchLimit = 1
        return descriptor
    }

    private var capturedToday: Bool {
        guard let date = latest.first?.createdAt else { return false }
        return Calendar.current.isDateInToday(date)
    }

    private var isLive: Bool { camera.status == .ready }

    var body: some View {
        ZStack {
            background
            VStack(spacing: 0) {
                topBar
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                Spacer(minLength: 0)
                if isLive {
                    ZoomStops()
                        .padding(.bottom, 14)
                }
                bottomPanel
            }
            if let countdown = camera.countdown {
                Text("\(countdown)")
                    .font(.system(size: 120, weight: .light, design: .serif))
                    .foregroundStyle(Theme.cream)
                    .shadow(color: .black.opacity(0.3), radius: 12)
                    .contentTransition(.numericText(countsDown: true))
                    .animation(.snappy, value: countdown)
                    .allowsHitTesting(false)
            }
            // The white blink when a photo is taken.
            Color.white
                .opacity(showFlash ? 0.85 : 0)
                .ignoresSafeArea()
                .allowsHitTesting(false)
            flyingPhotoLayer
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: shutterTaps)
        .sensoryFeedback(.selection, trigger: flipTurns)
        .task { await camera.start() }
        .onDisappear {
            camera.stop()
            if draft == nil { location.stop() }
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active where draft == nil:
                Task { await camera.start() }
                startLocationIfNeeded()
            case .background:
                camera.stop()
                location.stop()
            default: break
            }
        }
        // Ask for location once the camera works (so the two prompts don't pile up),
        // and only if the stamp is on, since that's the only thing location is used for.
        .onChange(of: camera.status, initial: true) { startLocationIfNeeded() }
        .onChange(of: stampEnabled) { startLocationIfNeeded() }
        .fullScreenCover(item: $draft, onDismiss: {
            Task { await camera.start() }
            flySavedPhoto()
        }) { draft in
            ReviewView(draft: draft) { image in
                savedPhoto = image
                withAnimation(.spring) { showSavedToast = true }
            }
        }
        .task(id: showGhostHint) {
            guard showGhostHint else { return }
            try? await Task.sleep(for: .seconds(2))
            withAnimation(.easeOut) { showGhostHint = false }
        }
        .task(id: showSavedToast) {
            guard showSavedToast else { return }
            try? await Task.sleep(for: .seconds(2.2))
            withAnimation(.easeOut) { showSavedToast = false }
        }
    }

    // MARK: Background: live preview or a permission card

    @ViewBuilder
    private var background: some View {
        switch camera.status {
        case .ready:
            ZStack {
                if CameraModel.isSimulator {
                    SimulatorPreview(front: camera.info?.position == .front)
                }
                CameraPreview(
                    session: CameraModel.isSimulator ? nil : camera.service.session,
                    onFocus: { point, devicePoint in
                        if !CameraModel.isSimulator { camera.service.focus(at: devicePoint) }
                        focus = FocusMark(point: point)
                    },
                    onDoubleTap: flip,
                    onPinch: { state, scale in
                        if state == .began { pinchStartZoom = camera.displayZoom }
                        camera.setZoom(display: pinchStartZoom * scale)
                    }
                )
                // Ghost: the last photo, faintly on top, so each day's shot lines up
                // with the one before (great for a growth time-lapse). Both fill the
                // screen the same way, so they line up exactly.
                if ghostEnabled, let memory = latest.first {
                    MemoryPhoto(memory: memory, maxPixel: 1400, contentMode: .fill)
                        .opacity(0.3)
                        .allowsHitTesting(false)
                        .transition(.opacity)
                }
                if let focus {
                    FocusIndicator(mark: focus) { self.focus = nil }
                        .allowsHitTesting(false)
                }
            }
            // A soft shade at the top keeps the light buttons readable on bright scenes.
            .overlay(alignment: .top) {
                LinearGradient(colors: [.black.opacity(0.28), .clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: 220)
                    .allowsHitTesting(false)
            }
            .ignoresSafeArea()
        case .checking:
            Theme.background.ignoresSafeArea()
        case .needsPermission, .denied, .unavailable:
            Theme.background.ignoresSafeArea()
                .overlay { permissionCard.padding(.horizontal, 28) }
        }
    }

    @ViewBuilder
    private var permissionCard: some View {
        VStack(spacing: 18) {
            Image(systemName: camera.status == .unavailable ? "camera.metering.unknown" : "camera.fill")
                .font(.system(size: 34, weight: .medium))
                .foregroundStyle(Theme.accent)
                .frame(width: 84, height: 84)
                .background(Theme.panel.opacity(0.6), in: Circle())

            switch camera.status {
            case .needsPermission:
                permissionText(title: "Capture a moment every day",
                               message: "Memlock uses your camera to take your daily photo. Your photos stay on this iPhone.")
                Button("Allow Camera") { Task { await camera.requestAccess() } }
                    .buttonStyle(PrimaryButtonStyle())
            case .denied:
                permissionText(title: "Camera access is off",
                               message: "Turn on camera access for Memlock in Settings to take photos.")
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
                .buttonStyle(PrimaryButtonStyle())
            default:
                permissionText(title: "Camera not available",
                               message: "You can still add photos from your library in Memories.")
                Button("Go to Memories", action: showMemories)
                    .buttonStyle(SecondaryButtonStyle())
            }
        }
        .padding(24)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 32, style: .continuous))
        .padding(.bottom, 80)
    }

    private func permissionText(title: String, message: String) -> some View {
        VStack(spacing: 8) {
            Text(title)
                .font(Theme.display(.title2, weight: .medium))
                .foregroundStyle(Theme.ink)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(Theme.muted)
        }
        .multilineTextAlignment(.center)
    }

    // MARK: Top bar

    private var topBar: some View {
        ZStack(alignment: .top) {
            VStack(spacing: 10) {
                Wordmark(color: isLive ? Theme.cream : Theme.ink)
                    .shadow(color: .black.opacity(isLive ? 0.25 : 0), radius: 6)
                todayPill
                if showGhostHint {
                    Label("Line up with your last photo", systemImage: "square.on.square.dashed")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.ink)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Theme.card.opacity(0.94), in: Capsule())
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
                if showSavedToast {
                    Label("Saved to Memories", systemImage: "checkmark.circle.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.onAccent)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Theme.accent, in: Capsule())
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            if isLive {
                HStack(alignment: .top) {
                    VStack(spacing: 12) {
                        CameraIconButton(icon: "timer", label: timerLabel,
                                         badge: camera.selfTimer == .off ? nil : "\(camera.selfTimer.rawValue)") {
                            camera.selfTimer = camera.selfTimer.next
                        }
                        if !latest.isEmpty {
                            CameraIconButton(icon: "square.on.square.dashed",
                                             label: ghostEnabled ? "Hide last photo outline" : "Show last photo outline",
                                             highlighted: ghostEnabled) {
                                withAnimation(.easeInOut(duration: 0.25)) { ghostEnabled.toggle() }
                                if ghostEnabled { withAnimation(.spring) { showGhostHint = true } }
                            }
                        }
                    }
                    Spacer()
                    if camera.info?.hasFlash == true {
                        CameraIconButton(icon: camera.flashIcon, label: camera.flashLabel,
                                         highlighted: camera.flashMode != .off) {
                            camera.cycleFlash()
                        }
                    }
                }
            }
        }
    }

    private var todayPill: some View {
        HStack(spacing: 6) {
            if capturedToday {
                Image(systemName: "checkmark")
                    .font(.caption.weight(.bold))
            }
            Text(capturedToday ? "Today's memory saved" : "Today's memory")
        }
        .font(.subheadline.weight(.medium))
        .foregroundStyle(Theme.ink)
        .padding(.horizontal, 16)
        .padding(.vertical, 7)
        .background(Theme.card.opacity(0.94), in: Capsule())
    }

    private var timerLabel: String {
        camera.selfTimer == .off ? "Self-timer off" : "Self-timer \(camera.selfTimer.rawValue) seconds"
    }

    // MARK: Bottom panel

    private var bottomPanel: some View {
        HStack {
            Button(action: showMemories) {
                Group {
                    if let memory = latest.first {
                        MemoryThumbnail(memory: memory)
                    } else {
                        Theme.card.overlay {
                            Image(systemName: "photo.on.rectangle")
                                .foregroundStyle(Theme.accent)
                        }
                    }
                }
                .frame(width: 58, height: 58)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(.white, lineWidth: 2)
                }
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { thumbnailFrame = $0 }
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel("Memories")

            Spacer()

            ShutterButton(isCountingDown: camera.countdown != nil, action: shoot)
                .disabled(!isLive || (camera.isCapturing && camera.countdown == nil))

            Spacer()

            Button(action: flip) {
                Image(systemName: "arrow.triangle.2.circlepath")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(Theme.accent)
                    .rotationEffect(.degrees(Double(flipTurns) * 180))
                    .frame(width: 58, height: 58)
                    .background(Theme.card.opacity(0.9), in: Circle())
            }
            .buttonStyle(PressableStyle())
            .disabled(!isLive)
            .opacity(isLive ? 1 : 0.5)
            .accessibilityLabel("Switch camera")
        }
        .padding(.horizontal, 34)
        .padding(.top, 22)
        .padding(.bottom, 20)
        .background {
            UnevenRoundedRectangle(topLeadingRadius: 34, topTrailingRadius: 34, style: .continuous)
                .fill(Theme.panel.opacity(isLive ? 0.82 : 1))
                .background(.ultraThinMaterial,
                            in: UnevenRoundedRectangle(topLeadingRadius: 34, topTrailingRadius: 34, style: .continuous))
        }
    }

    // MARK: Actions

    private func flip() {
        guard isLive else { return }
        withAnimation(.spring(response: 0.45, dampingFraction: 0.7)) { flipTurns += 1 }
        Task { await camera.flip() }
    }

    private func shoot() {
        // Tapping again during the self-timer cancels it.
        if camera.countdown != nil {
            camera.cancelCapture()
            return
        }
        shutterTaps += 1
        Task {
            guard let image = await camera.capture() else { return }
            withAnimation(.easeOut(duration: 0.08)) { showFlash = true }
            withAnimation(.easeIn(duration: 0.3).delay(0.08)) { showFlash = false }
            camera.stop()   // Turn the camera (and its green dot) off while reviewing.
            draft = PhotoDraft(image: image, date: .now, isImported: false, place: location.currentCity)
        }
    }

    // MARK: Saved photo animation

    private var flyingPhotoLayer: some View {
        GeometryReader { proxy in
            if let flyingPhoto {
                let screen = proxy.frame(in: .global)
                let bigWidth = screen.width * 0.78
                Image(uiImage: flyingPhoto)
                    .resizable()
                    .scaledToFill()
                    .frame(width: flyLanded ? 58 : bigWidth,
                           height: flyLanded ? 58 : bigWidth * 4 / 3)
                    .clipShape(RoundedRectangle(cornerRadius: flyLanded ? 14 : 28, style: .continuous))
                    .shadow(color: .black.opacity(0.25), radius: flyLanded ? 4 : 18, y: 8)
                    .position(flyLanded
                              ? CGPoint(x: thumbnailFrame.midX - screen.minX, y: thumbnailFrame.midY - screen.minY)
                              : CGPoint(x: screen.width / 2, y: screen.height * 0.45))
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    /// After saving, the photo shrinks into the Memories thumbnail, so you see where it went.
    private func flySavedPhoto() {
        guard let image = savedPhoto else { return }
        savedPhoto = nil
        flyLanded = false
        flyingPhoto = image
        Task {
            try? await Task.sleep(for: .milliseconds(60))
            withAnimation(.spring(response: 0.55, dampingFraction: 0.82)) { flyLanded = true }
            try? await Task.sleep(for: .milliseconds(600))
            withAnimation(.easeOut(duration: 0.18)) { flyingPhoto = nil }
        }
    }

    private func startLocationIfNeeded() {
        guard stampEnabled, camera.status == .ready else {
            location.stop()
            return
        }
        location.requestAccessIfNeeded()
        location.start()
    }
}

// MARK: - Pieces

/// Round moss-green button floating over the preview.
private struct CameraIconButton: View {
    let icon: String
    let label: String
    var badge: String?
    var highlighted = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 19, weight: .semibold))
                .foregroundStyle(highlighted ? Color(light: 0xFFE7A3, dark: 0xFFE7A3) : Theme.cream)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 50, height: 50)
                .background(Theme.moss.opacity(0.85), in: Circle())
                .overlay(alignment: .topTrailing) {
                    if let badge {
                        Text(badge)
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(Theme.onAccent)
                            .padding(.horizontal, 5)
                            .frame(minWidth: 20, minHeight: 20)
                            .background(Theme.accent, in: Capsule())
                            .offset(x: 4, y: -4)
                    }
                }
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(label)
    }
}

/// White button with an olive ring, like the design.
private struct ShutterButton: View {
    var isCountingDown: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle().fill(.white)
                Circle()
                    .strokeBorder(Theme.accent, lineWidth: 4)
                    .padding(5)
                if isCountingDown {
                    RoundedRectangle(cornerRadius: 6)
                        .fill(Theme.accent)
                        .frame(width: 26, height: 26)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .frame(width: 86, height: 86)
            .shadow(color: .black.opacity(0.12), radius: 8, y: 3)
            .animation(.spring(response: 0.3), value: isCountingDown)
        }
        .buttonStyle(PressableStyle(scale: 0.88))
        .accessibilityLabel(isCountingDown ? "Cancel self-timer" : "Take photo")
    }
}

/// 0.5× / 1× / 2× zoom buttons, like the iPhone Camera app.
private struct ZoomStops: View {
    @Environment(CameraModel.self) private var camera

    private var stops: [CGFloat] {
        guard let info = camera.info else { return [1] }
        var result: [CGFloat] = camera.canZoomOut ? [0.5, 1] : [1]
        if info.maxZoom / info.baseZoom >= 2 { result.append(2) }
        return result
    }

    /// The stop closest to the current zoom shows the exact value ("1.4×").
    private var activeStop: CGFloat {
        stops.last { camera.displayZoom >= $0 - 0.05 } ?? stops.first ?? 1
    }

    var body: some View {
        HStack(spacing: 6) {
            ForEach(stops, id: \.self) { stop in
                let isActive = stop == activeStop
                Button {
                    withAnimation(.snappy) { camera.setZoom(display: stop) }
                } label: {
                    Text(isActive ? Self.format(camera.displayZoom, active: true) : Self.format(stop, active: false))
                        .font(.system(size: isActive ? 13 : 12, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(isActive ? Theme.accent : Theme.cream)
                        .frame(width: isActive ? 40 : 32, height: isActive ? 40 : 32)
                        .background(isActive ? Theme.cream : Theme.moss.opacity(0.7), in: Circle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(5)
        .background(.black.opacity(0.18), in: Capsule())
        .animation(.snappy, value: activeStop)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Zoom")
    }

    private static func format(_ value: CGFloat, active: Bool) -> String {
        let rounded = (value * 10).rounded() / 10
        let text = rounded < 1 ? String(format: ".%d", Int((rounded * 10).rounded()))
            : (rounded == rounded.rounded() ? String(Int(rounded)) : String(format: "%.1f", rounded))
        return active ? text + "×" : text
    }
}

private struct FocusMark: Equatable {
    let id = UUID()
    let point: CGPoint
}

/// The square that appears where you tap to focus.
private struct FocusIndicator: View {
    let mark: FocusMark
    let onFinish: () -> Void
    @State private var settled = false

    var body: some View {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
            .strokeBorder(Theme.cream, lineWidth: 1.5)
            .frame(width: 74, height: 74)
            .scaleEffect(settled ? 1 : 1.4)
            .opacity(settled ? 1 : 0)
            .position(mark.point)
            .task(id: mark.id) {
                settled = false
                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { settled = true }
                try? await Task.sleep(for: .seconds(1.1))
                withAnimation(.easeOut(duration: 0.25)) { settled = false }
                try? await Task.sleep(for: .seconds(0.25))
                onFinish()
            }
    }
}

/// Stand-in for the camera feed in the Simulator, which has no camera.
private struct SimulatorPreview: View {
    var front: Bool

    var body: some View {
        LinearGradient(colors: front ? [Color(light: 0xF2D9C7, dark: 0xF2D9C7), Theme.panel]
                                     : [Theme.panel, Color(light: 0xF5F2E4, dark: 0xF5F2E4)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
            .overlay {
                Label(front ? "Simulator: front camera" : "Simulator: back camera",
                      systemImage: "camera.viewfinder")
                    .font(.headline)
                    .foregroundStyle(Theme.moss)
            }
    }
}
