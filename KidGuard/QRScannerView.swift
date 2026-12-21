@preconcurrency import AVFoundation
import SwiftUI

struct QRScannerView: View {
    let found: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var isDenied = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            CameraPreview(found: found).ignoresSafeArea()
            RoundedRectangle(cornerRadius: 30, style: .continuous).strokeBorder(Theme.amber, lineWidth: 4).frame(width: 250, height: 250).accessibilityHidden(true)
            VStack {
                Text(isDenied ? t("scan.denied") : t("scan.hint")).font(.headline).foregroundStyle(.white).multilineTextAlignment(.center).padding(.top, 60)
                Spacer()
                Button(t("common.cancel")) { dismiss() }.buttonStyle(PrimaryButton(isWide: false))
            }
            .padding(Theme.Space.xl)
        }
        .task { isDenied = await !AVCaptureDevice.requestAccess(for: .video) }
    }
}

private struct CameraPreview: UIViewControllerRepresentable {
    let found: (String) -> Void
    func makeUIViewController(context: Context) -> ScannerController { ScannerController(found: found) }
    func updateUIViewController(_ controller: ScannerController, context: Context) {}
}

private final class ScannerController: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
    private let found: (String) -> Void
    // Starting and stopping block, so they happen on this queue and never on the main thread.
    private nonisolated(unsafe) let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "dev.ividi.KidGuard.scanner")
    private var preview: AVCaptureVideoPreviewLayer?
    private var isDone = false

    init(found: @escaping (String) -> Void) {
        self.found = found
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        guard let camera = AVCaptureDevice.default(for: .video), let input = try? AVCaptureDeviceInput(device: camera), session.canAddInput(input) else { return }
        session.addInput(input)
        let output = AVCaptureMetadataOutput()
        guard session.canAddOutput(output) else { return }
        session.addOutput(output)
        output.setMetadataObjectsDelegate(self, queue: .main)
        output.metadataObjectTypes = [.qr]
        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspectFill
        view.layer.addSublayer(layer)
        preview = layer
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        preview?.frame = view.bounds
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        queue.async { [session] in session.startRunning() }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        queue.async { [session] in session.stopRunning() }
    }

    nonisolated func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput objects: [AVMetadataObject], from connection: AVCaptureConnection) {
        guard let text = (objects.first as? AVMetadataMachineReadableCodeObject)?.stringValue else { return }
        MainActor.assumeIsolated {
            guard !isDone else { return }
            isDone = true
            Feedback.play(.success)
            found(text)
        }
    }
}
