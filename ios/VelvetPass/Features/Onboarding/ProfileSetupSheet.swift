import SwiftUI

struct ProfileSetupSheet: View {
    @ObservedObject var profileStore: PlayerProfileStore
    var isDismissable: Bool = true
    @Environment(\.dismiss) private var dismiss

    @State private var nickname: String = ""
    @State private var selectedAvatarId: String = "crown"
    @FocusState private var isNameFocused: Bool

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 12), count: 4)

    var body: some View {
        ZStack {
            VPBackground()

            VStack(spacing: 22) {
                // Header
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("PLAYER IDENTITY")
                            .font(VPTypography.caption(11, weight: .semibold))
                            .tracking(2)
                            .foregroundColor(VPTheme.goldPrimary)
                        Text(profileStore.profile.isConfigured ? "修改玩家名片" : "创建你的牌桌名片")
                            .font(VPTypography.title(24))
                            .foregroundColor(VPTheme.textPrimary)
                    }
                    Spacer()
                    if isDismissable {
                        Button {
                            dismiss()
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(VPTheme.textSecondary)
                                .frame(width: 34, height: 34)
                                .background(Circle().fill(VPTheme.bgElevated))
                        }
                    }
                }

                // Live Preview Badge
                VStack(spacing: 10) {
                    VPAvatarView(avatarId: selectedAvatarId, size: 78, showGoldRing: true)
                    Text(nickname.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "未命名玩家" : nickname)
                        .font(VPTypography.headline(18))
                        .foregroundColor(VPTheme.textPrimary)
                }
                .padding(.vertical, 6)

                // Nickname Input
                VStack(alignment: .leading, spacing: 8) {
                    Text("昵称")
                        .font(VPTypography.caption(12, weight: .semibold))
                        .foregroundColor(VPTheme.textSecondary)

                    TextField("", text: $nickname, prompt: Text("输入你在牌桌上的称呼（最多16字）").foregroundColor(VPTheme.textTertiary))
                        .font(VPTypography.body(16, weight: .medium))
                        .foregroundColor(VPTheme.textPrimary)
                        .focused($isNameFocused)
                        .submitLabel(.done)
                        .padding(.horizontal, 16)
                        .frame(height: 50)
                        .background(
                            RoundedRectangle(cornerRadius: VPTheme.controlRadius, style: .continuous)
                                .fill(VPTheme.bgElevated)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: VPTheme.controlRadius, style: .continuous)
                                .strokeBorder(isNameFocused ? VPTheme.goldPrimary : VPTheme.goldHairline, lineWidth: 1)
                        )
                }

                // Avatar Emblem Picker
                VStack(alignment: .leading, spacing: 10) {
                    Text("选择专属徽章")
                        .font(VPTypography.caption(12, weight: .semibold))
                        .foregroundColor(VPTheme.textSecondary)

                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(VPAvatarOption.all) { option in
                            let selected = option.id == selectedAvatarId
                            Button {
                                VPHaptics.light()
                                selectedAvatarId = option.id
                            } label: {
                                VStack(spacing: 6) {
                                    VPAvatarView(avatarId: option.id, size: 46, showGoldRing: selected)
                                    Text(option.label)
                                        .font(VPTypography.caption(11, weight: selected ? .semibold : .regular))
                                        .foregroundColor(selected ? VPTheme.goldLight : VPTheme.textSecondary)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                                .background(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(selected ? VPTheme.goldPrimary.opacity(0.12) : VPTheme.bgSurface)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .strokeBorder(selected ? VPTheme.goldPrimary.opacity(0.7) : Color.clear, lineWidth: 1)
                                )
                            }
                        }
                    }
                }

                Spacer()

                VPPrimaryButton(
                    title: "保存名片",
                    systemImage: "checkmark",
                    isDisabled: nickname.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ) {
                    profileStore.update(nickname: nickname, avatarId: selectedAvatarId)
                    dismiss()
                }
            }
            .padding(VPTheme.pagePadding)
        }
        .onAppear {
            nickname = profileStore.profile.nickname
            selectedAvatarId = profileStore.profile.avatarId
        }
    }
}
