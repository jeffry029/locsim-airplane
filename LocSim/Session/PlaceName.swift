import CoreLocation
import MapKit

/// The name Apple Maps has for a place on the map: a building, an address or a road.
enum PlaceName {
    /// `coordinate` is a map position, also where the map is offset (mainland China), not the GPS one.
    /// nil when offline, throttled, at sea or cancelled.
    static func find(at coordinate: CLLocationCoordinate2D) async -> String? {
        let location = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        #if compiler(>=6.2)
        if #available(iOS 26, *) {
            guard let request = MKReverseGeocodingRequest(location: location) else { return nil }
            let item = try? await withTaskCancellationHandler {
                try await request.mapItems.first
            } onCancel: {
                request.cancel()
            }
            guard let item else { return nil }
            return first(item.name, item.address?.shortAddress, item.address?.fullAddress)
        }
        #endif
        let geocoder = CLGeocoder()
        let mark = try? await withTaskCancellationHandler {
            try await geocoder.reverseGeocodeLocation(location).first
        } onCancel: {
            geocoder.cancelGeocode()
        }
        guard let mark else { return nil }
        return first(mark.name, mark.thoroughfare, mark.subLocality, mark.locality)
    }

    private static func first(_ names: String?...) -> String? {
        names.lazy.compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }.first { !$0.isEmpty }
    }
}
