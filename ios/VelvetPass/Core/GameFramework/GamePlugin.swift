import SwiftUI

/// Every tabletop game in VelvetPass conforms to GamePlugin so the lobby,
/// room management, QR invites, and real-time sync work uniformly.
protocol GamePlugin {
    var id: String { get }
    var descriptor: GameDescriptor { get }

    @MainActor
    func makeLobbyConfigPreview() -> AnyView

    @MainActor
    func makeStageView(session: RoomSessionStore, profile: PlayerProfile) -> AnyView
}
