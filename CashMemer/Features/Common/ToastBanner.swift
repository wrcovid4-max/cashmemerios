import SwiftUI

/// A short message that floats at the top of the screen and fades after a moment — used for quiet
/// confirmations that don't deserve an alert (for example "PDF saved to …").
@MainActor
final class ToastCenter: ObservableObject {
    static let shared = ToastCenter()
    @Published fileprivate(set) var message: String?

    func show(_ text: String) { message = text }
    fileprivate func clear() { message = nil }
}

struct ToastBanner: View {
    @ObservedObject private var center = ToastCenter.shared

    var body: some View {
        Group {
            if let message = center.message {
                Text(message)
                    .font(.subheadline.weight(.medium))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(.ultraThinMaterial, in: Capsule())
                    .shadow(radius: 6, y: 2)
                    .padding(.top, 8)
                    .padding(.horizontal, 16)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .accessibilityAddTraits(.updatesFrequently)
                    .task(id: message) {
                        try? await Task.sleep(nanoseconds: 3_000_000_000)
                        center.clear()
                    }
            }
        }
        .animation(.easeInOut(duration: 0.25), value: center.message)
        .allowsHitTesting(false)
    }
}
