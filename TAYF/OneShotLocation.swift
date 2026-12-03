import Foundation
import CoreLocation

/// One location fix for the "send my current location" action.
final class OneShotLocation: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var cont: CheckedContinuation<CLLocation?, Never>?
    private var done = false

    func request() async -> CLLocation? {
        await withCheckedContinuation { c in
            cont = c
            manager.delegate = self
            manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
            let status = manager.authorizationStatus
            if status == .denied || status == .restricted { finish(nil); return }
            if status == .notDetermined { manager.requestWhenInUseAuthorization() }
            manager.requestLocation()
        }
    }

    private func finish(_ loc: CLLocation?) {
        guard !done else { return }
        done = true
        cont?.resume(returning: loc)
        cont = nil
    }

    func locationManager(_ m: CLLocationManager, didUpdateLocations locs: [CLLocation]) { finish(locs.last) }
    func locationManager(_ m: CLLocationManager, didFailWithError error: Error) { finish(nil) }
    func locationManagerDidChangeAuthorization(_ m: CLLocationManager) {
        switch m.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways: m.requestLocation()
        case .denied, .restricted: finish(nil)
        default: break
        }
    }
}
