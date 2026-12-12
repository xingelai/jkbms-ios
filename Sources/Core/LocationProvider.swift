import Foundation
import Combine
import CoreLocation

final class LocationProvider: NSObject, ObservableObject, CLLocationManagerDelegate {

    enum Signal: String {
        case off = "关闭"
        case searching = "搜索中"
        case ready = "已定位"
        case denied = "未授权"
    }

    @Published private(set) var signal: Signal = .off
    @Published private(set) var speedKmh: Double?
    @Published private(set) var accuracy: Double?

    var onSpeed: ((Double) -> Void)?

    private let manager = CLLocationManager()
    private var running = false

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBestForNavigation
        manager.activityType = .automotiveNavigation
    }

    var isRunning: Bool { running }

    func start() {
        guard !running else { return }
        running = true
        switch manager.authorizationStatus {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
            signal = .searching
        case .authorizedWhenInUse, .authorizedAlways:
            beginUpdates()
        default:
            signal = .denied
        }
    }

    func stop() {
        guard running else { return }
        running = false
        manager.stopUpdatingLocation()
        signal = .off
        speedKmh = nil
        accuracy = nil
        onSpeed?(0)
    }

    private func beginUpdates() {
        signal = .searching
        manager.startUpdatingLocation()
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        switch manager.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways:
            if running { beginUpdates() }
        case .denied, .restricted:
            signal = .denied
        default:
            break
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        guard location.horizontalAccuracy >= 0, location.horizontalAccuracy <= 50 else { return }
        accuracy = location.horizontalAccuracy
        guard location.speed >= 0 else { return }
        let kmh = location.speed * 3.6
        speedKmh = kmh
        if signal != .ready { signal = .ready }
        onSpeed?(kmh)
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        if (error as? CLError)?.code == .denied {
            signal = .denied
        }
    }
}
