import SwiftUI

struct JoinRoomSheet: View {
    @ObservedObject var session: RoomSessionStore
    let profile: PlayerProfile

    @Environment(\.dismiss) private var dismiss
    @State private var code: String = ""
    @State private var isJoining: Bool = false
    @State private var showScanner: Bool = false
    @FocusState private var isFocused: Bool

    var body: some View {
        ZStack {
            VPBackground()

            VStack(spacing: 22) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("JOIN TABLE")
                            .font(VPTypography.caption(11, weight: .semibold))
                            .tracking(2)
                            .foregroundColor(VPTheme.goldPrimary)
                        Text("加入好友房间")
                            .font(VPTypography.title(24))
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

                // 6-slot luxury code input
                VPLuxuryCard(padding: 20, highlightBorder: true) {
                    VStack(spacing: 16) {
                        Text("输入 6 位房间码")
                            .font(VPTypography.caption(12, weight: .semibold))
                            .foregroundColor(VPTheme.textSecondary)

                        ZStack {
                            HStack(spacing: 8) {
                                ForEach(0..<6, id: \.self) { index in
                                    let char = characterAt(index)
                                    let isActive = index == code.count && isFocused
                                    ZStack {
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .fill(VPTheme.bgElevated)
                                            .frame(height: 54)
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                                    .strokeBorder(
                                                        isActive ? VPTheme.goldPrimary : VPTheme.goldHairline,
                                                        lineWidth: isActive ? 1.4 : 0.8
                                                    )
                                            )
                                        Text(char)
                                            .font(VPTypography.code(24, weight: .bold))
                                            .foregroundColor(VPTheme.goldLight)
                                    }
                                }
                            }

                            // Invisible backing field capturing keyboard input
                            TextField("", text: $code)
                                .textInputAutocapitalization(.characters)
                                .autocorrectionDisabled()
                                .keyboardType(.asciiCapable)
                                .focused($isFocused)
                                .opacity(0.01)
                                .onChange(of: code) { newValue in
                                    let cleaned = String(
                                        newValue
                                            .uppercased()
                                            .filter { $0.isLetter || $0.isNumber }
                                            .prefix(6)
                                    )
                                    if cleaned != code {
                                        code = cleaned
                                    }
                                    if cleaned.count == 6 {
                                        VPHaptics.light()
                                    }
                                }
                        }
                        .onTapGesture {
                            isFocused = true
                        }

                        VPSecondaryButton(title: "扫描房间二维码", systemImage: "qrcode.viewfinder") {
                            showScanner = true
                        }
                    }
                }

                Spacer()

                if let error = session.toastError {
                    Text(error)
                        .font(VPTypography.caption(12, weight: .medium))
                        .foregroundColor(VPTheme.accentEvil)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                VPPrimaryButton(
                    title: "进入房间",
                    systemImage: "arrow.right.circle.fill",
                    isLoading: isJoining,
                    isDisabled: code.count < 6
                ) {
                    joinNow()
                }
            }
            .padding(VPTheme.pagePadding)
        }
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                isFocused = true
            }
        }
        .fullScreenCover(isPresented: $showScanner) {
            QRScannerView { scannedCode in
                code = scannedCode
                if scannedCode.count == 6 {
                    joinNow()
                }
            }
        }
    }

    private func characterAt(_ index: Int) -> String {
        guard index < code.count else { return "" }
        let idx = code.index(code.startIndex, offsetBy: index)
        return String(code[idx])
    }

    private func joinNow() {
        isJoining = true
        Task {
            let ok = await session.joinRoom(code: code, profile: profile)
            isJoining = false
            if ok { dismiss() }
        }
    }
}
