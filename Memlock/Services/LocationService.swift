import CoreLocation
import MapKit

/// Knows which city the phone is in, for the date stamp on new photos.
///
/// Only a city name such as "Boston, MA" is ever saved. Coordinates stay in
/// memory while the camera is open and are never written anywhere.
@MainActor @Observable
final class LocationService: NSObject, CLLocationManagerDelegate {
    private(set) var authorization: CLAuthorizationStatus = .notDetermined
    /// The city the phone was last seen in, or nil if unknown or not allowed.
    private(set) var currentCity: String?

    var isAuthorized: Bool {
        authorization == .authorizedWhenInUse || authorization == .authorizedAlways
    }

    @ObservationIgnored private let manager = CLLocationManager()
    @ObservationIgnored private var wantsUpdates = false
    @ObservationIgnored private var lastGeocoded: CLLocation?
    @ObservationIgnored private var geocodeTask: Task<Void, Never>?

    /// A city older than this is dropped when the camera opens again,
    /// so a photo is never stamped with a place you've since left.
    private static let maxCityAge: TimeInterval = 30 * 60
    /// Look the city up again only after moving this far (meters).
    private static let regeocodeDistance: CLLocationDistance = 1_000

    override init() {
        super.init()
        manager.delegate = self
        // A city only needs a rough fix, which is quicker and easier on the battery.
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
        manager.distanceFilter = 500
        authorization = manager.authorizationStatus
    }

    /// Shows the system prompt the first time. Does nothing after that.
    func requestAccessIfNeeded() {
        if authorization == .notDetermined {
            manager.requestWhenInUseAuthorization()
        }
    }

    /// Starts following the city (once access is allowed). Safe to call repeatedly.
    func start() {
        wantsUpdates = true
        if let last = lastGeocoded, -last.timestamp.timeIntervalSinceNow > Self.maxCityAge {
            currentCity = nil
            lastGeocoded = nil
        }
        guard isAuthorized else { return }
        manager.startUpdatingLocation()
    }

    func stop() {
        wantsUpdates = false
        manager.stopUpdatingLocation()
    }

    // MARK: CLLocationManagerDelegate
    // The manager was created on the main thread, so it calls back on the main thread.

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        MainActor.assumeIsolated {
            authorization = status
            if isAuthorized {
                if wantsUpdates { self.manager.startUpdatingLocation() }
            } else {
                self.manager.stopUpdatingLocation()
                currentCity = nil
                lastGeocoded = nil
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        MainActor.assumeIsolated { didMove(to: location) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: any Error) {
        // Usually "location unknown" for a moment indoors. Keep the last city.
    }

    private func didMove(to location: CLLocation) {
        if let last = lastGeocoded, location.distance(from: last) < Self.regeocodeDistance, currentCity != nil {
            lastGeocoded = location   // Same area: just refresh the timestamp.
            return
        }
        lastGeocoded = location
        geocodeTask?.cancel()
        geocodeTask = Task {
            let city = await Self.city(for: location)
            guard !Task.isCancelled, let city else { return }
            currentCity = city
        }
    }

    // MARK: Reverse geocoding

    /// Turns coordinates into "City, State" (or "City, Country" abroad).
    static func city(for location: CLLocation) async -> String? {
        if #available(iOS 26, *) {
            guard
                let request = MKReverseGeocodingRequest(location: location),
                let item = try? await request.mapItems.first,
                let address = item.addressRepresentations
            else { return nil }
            return address.cityWithContext(.short) ?? address.cityName
        } else {
            guard let placemark = try? await CLGeocoder().reverseGeocodeLocation(location).first else { return nil }
            let parts = [placemark.locality, placemark.administrativeArea].compactMap { $0 }
            return parts.isEmpty ? nil : parts.joined(separator: ", ")
        }
    }
}
