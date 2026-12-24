import SwiftUI

struct ServerSettingsSheet: View {
    @ObservedObject var config: AppConfig
    @ObservedObject var session: RoomSessionStore
    @Environment(\.dismiss) private var dismiss

    @State private var hostText: String = ""
    @State private var portText: String = ""
    @State private var validationError: String? = nil

    var body: some View {
        ZStack {
            VPBackground()

            VStack(spacing: 20) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("SERVER CONNECTION")
                            .font(VPTypography.caption(11, weight: .semibold))
                            .tracking(2)
                            .foregroundColor(VPTheme.goldPrimary)
                        Text("服务端连接设置")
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

                VPLuxuryCard {
                    VStack(alignment: .leading, spacing: 14) {
                        field(title: "服务器地址 / IP", text: $hostText, keyboard: .URL)
                        field(title: "端口", text: $portText, keyboard: .numberPad)

                        HStack {
                            Text("当前状态")
                                .font(VPTypography.caption(12))
                                .foregroundColor(VPTheme.textSecondary)
                            Spacer()
                            if let online = session.serverOnline {
                                VPStatusPill(
                                    text: online ? "已连通 · \(session.serverActiveRooms) 个房间" : "无法连接",
                                    dotColor: online ? VPTheme.accentEmerald : VPTheme.accentEvil
                                )
                            } else {
                                VPStatusPill(text: "检测中...", dotColor: VPTheme.goldPrimary)
                            }
                        }

                        Divider().overlay(VPTheme.goldHairline)

                        HStack {
                            Text("客户端版本")
                                .font(VPTypography.caption(12))
                                .foregroundColor(VPTheme.textSecondary)
                            Spacer()
                            Text("iOS \(AppVersion.fullDisplay)")
                                .font(VPTypography.code(12, weight: .medium))
                                .foregroundColor(VPTheme.textPrimary)
                        }

                        HStack {
                            Text("服务端版本")
                                .font(VPTypography.caption(12))
                                .foregroundColor(VPTheme.textSecondary)
                            Spacer()
                            Text(session.serverVersion.map { "v\($0)" } ?? "—")
                                .font(VPTypography.code(12, weight: .medium))
                                .foregroundColor(session.serverVersion != nil ? VPTheme.goldPrimary : VPTheme.textTertiary)
                        }
                    }
                }

                HStack(spacing: 12) {
                    VPSecondaryButton(title: "恢复默认", systemImage: "arrow.counterclockwise") {
                        validationError = nil
                        config.resetToDefault()
                        hostText = config.serverHost
                        portText = "\(config.serverPort)"
                        Task { await session.refreshServerHealth() }
                    }
                    VPPrimaryButton(title: "保存并测速", systemImage: "antenna.radiowaves.left.and.right") {
                        guard let sanitizedHost = AppConfig.sanitizeHost(hostText) else {
                            validationError = "请输入有效的服务器域名或 IP 地址（无需包含路径或空格）"
                            VPHaptics.warning()
                            return
                        }
                        guard let port = Int(portText.trimmingCharacters(in: .whitespacesAndNewlines)),
                              AppConfig.isValidPort(port) else {
                            validationError = "端口需在 1–65535 之间"
                            VPHaptics.warning()
                            return
                        }
                        validationError = nil
                        hostText = sanitizedHost
                        config.serverHost = sanitizedHost
                        config.serverPort = port
                        Task { await session.refreshServerHealth() }
                    }
                }

                if let validationError {
                    Text(validationError)
                        .font(VPTypography.caption(12, weight: .medium))
                        .foregroundColor(VPTheme.accentEvil)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                Spacer()
            }
            .padding(VPTheme.pagePadding)
        }
        .onAppear {
            hostText = config.serverHost
            portText = "\(config.serverPort)"
        }
    }

    private func field(title: String, text: Binding<String>, keyboard: UIKeyboardType) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(VPTypography.caption(12, weight: .medium))
                .foregroundColor(VPTheme.textSecondary)
            TextField("", text: text)
                .keyboardType(keyboard)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .font(VPTypography.code(15, weight: .medium))
                .foregroundColor(VPTheme.textPrimary)
                .padding(.horizontal, 14)
                .frame(height: 44)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(VPTheme.bgElevated))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(VPTheme.goldHairline, lineWidth: 0.8))
        }
    }
}
