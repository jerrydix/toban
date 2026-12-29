import AVFoundation
import SwiftUI
import TobanKit
import VisionKit

/// Reads the QR code of an invite, and passes on the code in it.
struct ScanPage: View {
    /// Not in the simulator, nor on very old iPads.
    static var isSupported: Bool { DataScannerViewController.isSupported }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    let found: (String) -> Void
    /// Nil until the user has answered.
    @State private var isAllowed: Bool?
    @State private var isSomethingElse = false

    var body: some View {
        NavigationStack {
            Group {
                switch isAllowed {
                case nil:
                    Color.clear
                case true?:
                    Scanner(read: read).ignoresSafeArea().overlay(alignment: .bottom) { hint }
                case false?:
                    ContentUnavailableView {
                        Label("No Camera", systemImage: "camera")
                    } description: {
                        Text("Allow toban to use the camera in Settings, or type the code.")
                    } actions: {
                        Button("Open Settings") { openURL(URL(string: UIApplication.openSettingsURLString)!) }
                            .buttonStyle(.bordered)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.page)
            .navigationTitle("Scan QR Code")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
            }
        }
        .task { isAllowed = await AVCaptureDevice.requestAccess(for: .video) }
    }

    private var hint: some View {
        Text(
            isSomethingElse
                ? "This is not an invite to a shared apartment." : "Point the camera at the QR code of your invite."
        )
        .font(.subheadline)
        .multilineTextAlignment(.center)
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .background(.regularMaterial, in: .capsule)
        .padding()
    }

    private func read(_ text: String) {
        guard text.contains("/join/"), let code = Invite.code(in: text) else {
            isSomethingElse = true
            return
        }
        found(code)
        dismiss()
    }
}

/// The camera, with iOS marking the codes that it sees.
private struct Scanner: UIViewControllerRepresentable {
    let read: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(read: read) }

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: [.qr])], isHighlightingEnabled: true)
        scanner.delegate = context.coordinator
        return scanner
    }

    func updateUIViewController(_ scanner: DataScannerViewController, context: Context) {
        if !scanner.isScanning { try? scanner.startScanning() }
    }

    static func dismantleUIViewController(_ scanner: DataScannerViewController, coordinator: Coordinator) {
        scanner.stopScanning()
    }

    final class Coordinator: DataScannerViewControllerDelegate {
        private let read: (String) -> Void

        init(read: @escaping (String) -> Void) {
            self.read = read
        }

        func dataScanner(
            _ scanner: DataScannerViewController, didAdd items: [RecognizedItem], allItems: [RecognizedItem]
        ) {
            for case .barcode(let code) in items {
                if let text = code.payloadStringValue { read(text) }
            }
        }
    }
}
