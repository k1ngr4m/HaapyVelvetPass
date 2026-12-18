import SwiftUI

struct CreateRoomSheet: View {
    @ObservedObject var session: RoomSessionStore
    let profile: PlayerProfile
    let initialGameId: String

    @Environment(\.dismiss) private var dismiss
    @State private var selectedGameId: String = "avalon"
    @State private var isCreating: Bool = false

    private let registry = GameRegistry.shared

    private var selectedPlugin: GamePlugin? {
        registry.plugin(for: selectedGameId) ?? registry.allPlugins.first
    }

    var body: some View {
        ZStack {
            VPBackground()

            VStack(spacing: 20) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("CREATE TABLE")
                            .font(VPTypography.caption(11, weight: .semibold))
                            .tracking(2)
                            .foregroundColor(VPTheme.goldPrimary)
                        Text("创建好友房间")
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

                // Game Selector
                VStack(alignment: .leading, spacing: 10) {
                    Text("选择游戏")
                        .font(VPTypography.caption(12, weight: .semibold))
                        .foregroundColor(VPTheme.textSecondary)

                    ForEach(registry.allPlugins, id: \.id) { plugin in
                        let selected = plugin.id == selectedGameId
                        Button {
                            VPHaptics.light()
                            selectedGameId = plugin.id
                        } label: {
                            VPLuxuryCard(padding: 16, highlightBorder: selected) {
                                HStack(spacing: 12) {
                                    Image(systemName: plugin.descriptor.symbolName)
                                        .font(.system(size: 20, weight: .semibold))
                                        .foregroundColor(plugin.descriptor.accentColor)
                                        .frame(width: 40, height: 40)
                                        .background(RoundedRectangle(cornerRadius: 12).fill(plugin.descriptor.accentColor.opacity(0.14)))

                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(plugin.descriptor.name)
                                            .font(VPTypography.headline(16))
                                            .foregroundColor(VPTheme.textPrimary)
                                        Text("\(plugin.descriptor.playerRangeText) · \(plugin.descriptor.recommendedRangeText)")
                                            .font(VPTypography.caption(12))
                                            .foregroundColor(VPTheme.textSecondary)
                                    }
                                    Spacer()
                                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                                        .foregroundColor(selected ? VPTheme.goldPrimary : VPTheme.textTertiary)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }

                // Game-specific config preview from plugin
                if let plugin = selectedPlugin {
                    VPLuxuryCard(padding: 16) {
                        plugin.makeLobbyConfigPreview()
                    }
                }

                Spacer()

                VPPrimaryButton(
                    title: "立即开房",
                    systemImage: "sparkles",
                    isLoading: isCreating
                ) {
                    isCreating = true
                    Task {
                        let ok = await session.createAndJoinRoom(gameId: selectedGameId, profile: profile)
                        isCreating = false
                        if ok { dismiss() }
                    }
                }
            }
            .padding(VPTheme.pagePadding)
        }
        .onAppear {
            selectedGameId = initialGameId
        }
    }
}
