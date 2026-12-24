import SwiftUI
import AVFoundation

struct QRScannerView: View {
    let onCodeScanned: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var cameraUnavailableMessage: String?

    var body: some View {
        ZStack {
            VPTheme.bgCanvas.ignoresSafeArea()

            if let message = cameraUnavailableMessage {
                VStack(spacing: 16) {
                    Image(systemName: "camera.fill")
                        .font(.system(size: 36))
                        .foregroundColor(VPTheme.goldPrimary)
                    Text(message)
                        .font(VPTypography.body(15))
                        .foregroundColor(VPTheme.textSecondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 32)
                    VPSecondaryButton(title: "返回输入房间号") {
                        dismiss()
                    }
                    .frame(width: 220)
                }
            } else {
                QRCameraRepresentable(
                    onCode: { raw in
                        let parsed = Self.extractRoomCode(from: raw)
                        VPHaptics.success()
                        onCodeScanned(parsed)
                        dismiss()
                    },
                    onFailure: { msg in
                        cameraUnavailableMessage = msg
                    }
                )
                .ignoresSafeArea()

                // Luxury gold viewfinder overlay
                VStack {
                    HStack {
                        Spacer()
                        Button { dismiss() } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(VPTheme.textPrimary)
                                .frame(width: 40, height: 40)
                                .background(Circle().fill(VPTheme.bgCanvas.opacity(0.75)))
                        }
                    }
                    .padding(20)

                    Spacer()

                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .strokeBorder(VPTheme.goldGradient, lineWidth: 2)
                        .frame(width: 240, height: 240)
                        .shadow(color: VPTheme.goldPrimary.opacity(0.35), radius: 16)

                    Text("对准房主屏幕上的过牌二维码")
                        .font(VPTypography.body(14, weight: .medium))
                        .foregroundColor(VPTheme.textPrimary)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 8)
                        .background(Capsule().fill(VPTheme.bgCanvas.opacity(0.75)))
                        .padding(.top, 20)

                    Spacer()
                }
            }
        }
    }

    static func extractRoomCode(from raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let url = URL(string: trimmed),
           let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
           let code = components.queryItems?.first(where: { $0.name == "room" })?.value {
            return code.uppercased()
        }
        return String(trimmed.uppercased().filter { $0.isLetter || $0.isNumber }.prefix(6))
    }
}

private struct QRCameraRepresentable: UIViewControllerRepresentable {
    let onCode: (String) -> Void
    let onFailure: (String) -> Void

    func makeUIViewController(context: Context) -> QRScannerController {
        let vc = QRScannerController()
        vc.onCode = onCode
        vc.onFailure = onFailure
        return vc
    }

    func updateUIViewController(_ uiViewController: QRScannerController, context: Context) {}
}

private final class QRScannerController: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
    var onCode: ((String) -> Void)?
    var onFailure: ((String) -> Void)?

    private let session = AVCaptureSession()
    private var previewLayer: AVCaptureVideoPreviewLayer?
    private var didDeliver = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black

        let status = AVCaptureDevice.authorizationStatus(for: .video)
        switch status {
        case .authorized:
            configureSession()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    guard let self else { return }
                    if granted {
                        self.configureSession()
                    } else {
                        self.onFailure?("请在系统设置中允许过牌访问相机")
                    }
                }
            }
        default:
            DispatchQueue.main.async { [weak self] in
                self?.onFailure?("请在系统设置中允许过牌访问相机")
            }
        }
    }

    private func configureSession() {
        guard let device = AVCaptureDevice.default(for: .video) else {
            DispatchQueue.main.async { [weak self] in
                self?.onFailure?("当前设备无可用相机（模拟器请直接输入 6 位房间号）")
            }
            return
        }

        do {
            let input = try AVCaptureDeviceInput(device: device)
            guard session.canAddInput(input) else {
                DispatchQueue.main.async { [weak self] in
                    self?.onFailure?("无法初始化相机输入")
                }
                return
            }
            session.addInput(input)

            let output = AVCaptureMetadataOutput()
            guard session.canAddOutput(output) else {
                DispatchQueue.main.async { [weak self] in
                    self?.onFailure?("无法初始化二维码识别模块")
                }
                return
            }
            session.addOutput(output)
            output.setMetadataObjectsDelegate(self, queue: .main)
            output.metadataObjectTypes = [.qr]

            let layer = AVCaptureVideoPreviewLayer(session: session)
            layer.videoGravity = .resizeAspectFill
            layer.frame = view.bounds
            view.layer.addSublayer(layer)
            previewLayer = layer

            DispatchQueue.global(qos: .userInitiated).async {
                self.session.startRunning()
            }
        } catch {
            DispatchQueue.main.async { [weak self] in
                self?.onFailure?("请在系统设置中允许过牌访问相机")
            }
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        previewLayer?.frame = view.bounds
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if session.isRunning {
            DispatchQueue.global(qos: .userInitiated).async {
                self.session.stopRunning()
            }
        }
    }

    func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput metadataObjects: [AVMetadataObject], from connection: AVCaptureConnection) {
        guard !didDeliver,
              let obj = metadataObjects.first as? AVMetadataMachineReadableCodeObject,
              let value = obj.stringValue,
              !value.isEmpty else { return }
        didDeliver = true
        DispatchQueue.global(qos: .userInitiated).async {
            self.session.stopRunning()
        }
        onCode?(value)
    }
}
