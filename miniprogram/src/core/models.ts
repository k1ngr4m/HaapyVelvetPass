// 对标 iOS RoomModels.swift & AvalonModels.swift，与 Go 后端协议 100% 一致

export const RoomMessageType = {
  roomState: 'room.state',
  roomClosed: 'room.closed',
  playerReady: 'player.ready',
  playerKick: 'player.kick',
  botAdd: 'bot.add',
  botRemove: 'bot.remove',
  gameSelect: 'game.select',
  gameStart: 'game.start',
  gameReturnLobby: 'game.return_lobby',
  gameAction: 'game.action',
  gameState: 'game.state',
  ping: 'ping',
  pong: 'pong',
  error: 'error'
} as const

export interface PlayerProfile {
  id: string
  nickname: string
  avatarId: string
}

export function isProfileConfigured(profile: PlayerProfile): boolean {
  return profile.nickname.trim().length > 0
}

export interface WireEnvelope<T = unknown> {
  type: string
  payload?: T
  ts: number
}

export interface RoomPlayer {
  id: string
  nickname: string
  avatarId: string
  seat: number
  isHost: boolean
  isReady: boolean
  isOnline: boolean
  isBot?: boolean
}

export interface ServerGameMeta {
  id: string
  name: string
  englishName: string
  tagline: string
  minPlayers: number
  maxPlayers: number
  recommendedMin: number
  recommendedMax: number
  durationText: string
  status: string
}

export interface RoomState {
  roomCode: string
  status: 'waiting' | 'playing' | string
  hostId: string
  gameId: string
  gameMeta: ServerGameMeta
  maxPlayers: number
  players: RoomPlayer[]
  createdAt: number
}

export interface ServerErrorPayload {
  code: string
  message: string
}

export interface HealthResponse {
  status: string
  service: string
  version: string
  activeRooms: number
  uptimeSec: number
  games: ServerGameMeta[]
}

export interface CreateRoomResponse {
  roomCode: string
  gameId: string
  gameMeta: ServerGameMeta
}

export interface RoomSummaryResponse {
  roomCode: string
  status: string
  gameId: string
  gameMeta: ServerGameMeta
  playerCount: number
  maxPlayers: number
}

export type ConnectionStatus =
  | { state: 'idle' }
  | { state: 'connecting' }
  | { state: 'connected' }
  | { state: 'reconnecting' }
  | { state: 'failed'; message: string }

// MARK: - Avalon Models

export interface AvalonGameConfig {
  includePercival: boolean
  includeMorgana: boolean
  includeMordred: boolean
  includeOberon: boolean
  ladyOfLake: boolean
  useDefault: boolean
}

export function recommendedAvalonConfig(playerCount: number): AvalonGameConfig {
  if (playerCount <= 6) {
    return {
      includePercival: true,
      includeMorgana: true,
      includeMordred: false,
      includeOberon: false,
      ladyOfLake: false,
      useDefault: false
    }
  }
  if (playerCount === 7) {
    return {
      includePercival: true,
      includeMorgana: true,
      includeMordred: false,
      includeOberon: true,
      ladyOfLake: true,
      useDefault: false
    }
  }
  if (playerCount === 8 || playerCount === 9) {
    return {
      includePercival: true,
      includeMorgana: true,
      includeMordred: true,
      includeOberon: false,
      ladyOfLake: true,
      useDefault: false
    }
  }
  return {
    includePercival: true,
    includeMorgana: true,
    includeMordred: true,
    includeOberon: true,
    ladyOfLake: true,
    useDefault: false
  }
}

export interface AvalonRoleInfo {
  id: string
  name: string
  englishName: string
  faction: 'good' | 'evil' | string
  description: string
}

export interface AvalonVisionHint {
  playerId: string
  label: string
  tone: 'evil' | 'mystic' | string
}

export interface AvalonQuestOutcome {
  round: number
  teamSize: number
  failsRequired: number
  status: 'pending' | 'success' | 'fail' | string
  failCount: number
  successCount: number
  teamIds?: string[]
}

export interface AvalonVoteRecord {
  playerId: string
  approve: boolean
}

export interface AvalonLadyResult {
  holderId: string
  targetId: string
  faction: 'good' | 'evil' | string
}

export interface AvalonRevealedRole {
  playerId: string
  role: AvalonRoleInfo
}

export interface AvalonVoiceCue {
  id: number
  text: string
  sequence?: string[]
}

export interface AvalonGameState {
  gameId: string
  roomCode: string
  phase:
    | 'night'
    | 'team_proposal'
    | 'team_vote'
    | 'vote_result'
    | 'quest_execution'
    | 'quest_result'
    | 'lady_of_lake'
    | 'assassination'
    | 'game_over'
    | string
  currentRound: number
  leaderId: string
  rejectCount: number
  quests: AvalonQuestOutcome[]
  players: RoomPlayer[]
  config: AvalonGameConfig
  myRole: AvalonRoleInfo
  myVision?: AvalonVisionHint[]
  nightReadyIds: string[]
  nightScript: string[]
  proposedTeamIds?: string[]
  votedPlayerIds: string[]
  lastVoteResult?: AvalonVoteRecord[]
  lastVotePassed: boolean
  questSubmittedIds: string[]
  lastQuestCards?: boolean[]
  ladyHolderId?: string
  ladyUsedIds?: string[]
  myLadyResult?: AvalonLadyResult
  assassinId?: string
  assassinatedId?: string
  winner?: 'good' | 'evil' | string
  winReason?: string
  revealedRoles?: AvalonRevealedRole[]
  voiceCue: AvalonVoiceCue
  historyLog: string[]
}
