import SwiftUI
import MapKit
import CoreLocation

/// Android parity: choose the receipt's location by moving a map under a pin.
struct MapPickerView: View {
    let onPick: (Double, Double, String?) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var position: MapCameraPosition
    @State private var latitude: Double
    @State private var longitude: Double
    @State private var geocoder = CLGeocoder()

    init(latitude: Double?, longitude: Double?, onPick: @escaping (Double, Double, String?) -> Void) {
        let centre = CLLocationCoordinate2D(latitude: latitude ?? 31.5204, longitude: longitude ?? 74.3587)
        _position = State(initialValue: .region(MKCoordinateRegion(center: centre, latitudinalMeters: 2000, longitudinalMeters: 2000)))
        _latitude = State(initialValue: centre.latitude)
        _longitude = State(initialValue: centre.longitude)
        self.onPick = onPick
    }

    var body: some View {
        NavigationStack {
            FoldSplit {
                Map(position: $position)
                    .onMapCameraChange { context in
                        latitude = context.region.center.latitude
                        longitude = context.region.center.longitude
                    }
                    .overlay {
                        Image(systemName: "mappin").font(.largeTitle).foregroundStyle(.red).offset(y: -18).allowsHitTesting(false)
                    }
            } side: {
                VStack(spacing: 12) {
                    Text("Selected point").font(.headline)
                    Text(String(format: "%.5f, %.5f", latitude, longitude)).monospacedDigit()
                    Button("Use location", systemImage: "checkmark") { finish() }.appButton(prominent: true)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel", systemImage: "xmark") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) { Button("Use location", systemImage: "checkmark") { finish() } }
                }
        }
    }

    private func finish() {
        let lat = latitude, lon = longitude
        geocoder.reverseGeocodeLocation(CLLocation(latitude: lat, longitude: lon)) { @Sendable places, _ in
            let place = places?.first
            let address = [place?.name, place?.locality, place?.country].compactMap { $0 }.joined(separator: ", ")
            Task { @MainActor in
                onPick(lat, lon, address.isEmpty ? nil : address)
                dismiss()
            }
        }
    }
}
