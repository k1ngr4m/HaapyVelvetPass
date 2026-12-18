import XCTest
@testable import VelvetPass

final class VelvetPassTests: XCTestCase {

    func testGameRegistryIncludesAvalon() {
        let registry = GameRegistry()
        let avalon = registry.plugin(for: "avalon")
        XCTAssertNotNil(avalon)
        XCTAssertEqual(avalon?.descriptor.minPlayers, 5)
        XCTAssertEqual(avalon?.descriptor.maxPlayers, 10)
        XCTAssertEqual(avalon?.descriptor.recommendedMin, 6)
        XCTAssertEqual(avalon?.descriptor.recommendedMax, 8)
    }

    func testPlayerProfilePersistence() {
        let suiteName = "VelvetPassTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store1 = PlayerProfileStore(defaults: defaults)
        XCTAssertFalse(store1.profile.isConfigured)
        store1.update(nickname: "圆桌骑士", avatarId: "shield")
        XCTAssertTrue(store1.profile.isConfigured)

        let store2 = PlayerProfileStore(defaults: defaults)
        XCTAssertEqual(store2.profile.id, store1.profile.id)
        XCTAssertEqual(store2.profile.nickname, "圆桌骑士")
        XCTAssertEqual(store2.profile.avatarId, "shield")
    }

    func testRoomStateDecoding() throws {
        let json = """
        {
          "roomCode": "K7M9P2",
          "status": "waiting",
          "hostId": "p1",
          "gameId": "avalon",
          "gameMeta": {
            "id": "avalon",
            "name": "阿瓦隆",
            "englishName": "The Resistance: Avalon",
            "tagline": "暗夜推理",
            "minPlayers": 5,
            "maxPlayers": 10,
            "recommendedMin": 6,
            "recommendedMax": 8,
            "durationText": "20–40 分钟",
            "status": "skeleton"
          },
          "maxPlayers": 10,
          "players": [
            {
              "id": "p1",
              "nickname": "亚瑟",
              "avatarId": "crown",
              "seat": 1,
              "isHost": true,
              "isReady": true,
              "isOnline": true
            }
          ],
          "createdAt": 1734480000000
        }
        """
        let state = try JSONDecoder().decode(RoomState.self, from: Data(json.utf8))
        XCTAssertEqual(state.roomCode, "K7M9P2")
        XCTAssertEqual(state.players.count, 1)
        XCTAssertFalse(state.isPlaying)
    }

    func testQRRoomCodeExtraction() {
        XCTAssertEqual(QRScannerView.extractRoomCode(from: "velvetpass://join?room=k7m9p2"), "K7M9P2")
        XCTAssertEqual(QRScannerView.extractRoomCode(from: "  ab34cd  "), "AB34CD")
    }

    func testAvalonRecommendedBoardConfigs() {
        let cfg5 = AvalonGameConfig.recommended(for: 5)
        XCTAssertTrue(cfg5.includePercival)
        XCTAssertTrue(cfg5.includeMorgana)
        XCTAssertFalse(cfg5.ladyOfLake)

        let cfg7 = AvalonGameConfig.recommended(for: 7)
        XCTAssertTrue(cfg7.includeOberon)
        XCTAssertTrue(cfg7.ladyOfLake)

        let cfg10 = AvalonGameConfig.recommended(for: 10)
        XCTAssertTrue(cfg10.includeMordred)
        XCTAssertTrue(cfg10.includeOberon)
        XCTAssertTrue(cfg10.ladyOfLake)
    }

    func testAppVersionFormatAndHealthDecoding() throws {
        XCTAssertFalse(AppVersion.current.isEmpty)
        XCTAssertFalse(AppVersion.build.isEmpty)
        XCTAssertTrue(AppVersion.fullDisplay.hasPrefix("v"))

        let healthJSON = """
        {
          "status": "ok",
          "service": "velvetpass-server",
          "version": "0.1.0",
          "gitCommit": "abc1234",
          "buildTime": "2026-12-18T03:43:08Z",
          "activeRooms": 2,
          "uptimeSec": 120,
          "games": []
        }
        """
        let health = try JSONDecoder().decode(HealthResponse.self, from: Data(healthJSON.utf8))
        XCTAssertEqual(health.version, "0.1.0")
        XCTAssertEqual(health.gitCommit, "abc1234")
        XCTAssertEqual(health.buildTime, "2026-12-18T03:43:08Z")
    }
}
