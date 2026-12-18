import SwiftUI
import CoreImage.CIFilterBuiltins

struct RoomQRCodeSheet: View {
    let roomCode: String
    let gameName: String
    @Environment(\.dismiss) private var dismiss

    private let context = CIContext()
    private let filter = CIFilter.qrCodeGenerator()

    var body: some View {
        ZStack {
            VPBackground()

            VStack(spacing: 22) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("INVITE FRIENDS")
                            .font(VPTypography.caption(11, weight: .semibold))
                            .tracking(2)
                            .foregroundColor(VPTheme.goldPrimary)
                        Text("面对面扫码进房")
                            .font(VPTypography.title(22))
                            .foregroundColor(VPTheme.textPrimary)
                    }
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(VPTheme.textSecondary)
                            .frame(width: 34, height: 34)
                            .background(Circle().fill(VPTheme.bgElevated))
                    }
                }

                VPLuxuryCard(padding: 24, highlightBorder: true) {
                    VStack(spacing: 18) {
                        Text(gameName)
                            .font(VPTypography.headline(16))
                            .foregroundColor(VPTheme.goldLight)

                        if let image = generateQRCode(from: "velvetpass://join?room=\(roomCode)") {
                            Image(uiImage: image)
                                .interpolation(.none)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 210, height: 210)
                                .padding(14)
                                .background(
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .fill(VPTheme.textPrimary)
                                )
                        }

                        VStack(spacing: 4) {
                            Text("房间码")
                                .font(VPTypography.caption(12))
                                .foregroundColor(VPTheme.textSecondary)
                            Text(roomCode)
                                .font(VPTypography.code(30, weight: .bold))
                                .tracking(6)
                                .foregroundColor(VPTheme.goldPrimary)
                        }
                    }
                }

                VPPrimaryButton(title: "复制房间码", systemImage: "doc.on.doc") {
                    UIPasteboard.general.string = roomCode
                    VPHaptics.success()
                    dismiss()
                }

                Spacer()
            }
            .padding(VPTheme.pagePadding)
        }
    }

    private func generateQRCode(from string: String) -> UIImage? {
        filter.message = Data(string.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        let scaled = output.transformed(by: CGAffineTransform(scaleX: 10, y: 10))
        guard let cgImage = context.createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cgImage)
    }
}
