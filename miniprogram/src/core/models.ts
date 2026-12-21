// 对标 iOS RoomModels.swift & AvalonModels.swift，与 Go 后端协议 100% 一致

export const RoomMessageType = {
  roomState: 'room.state',
  roomClosed: 'room.closed',
  playerReady: 'player.ready',
  playerKick: 'player.kick',
  botAdd: 'bot.add',
  botRemove: 'bot.remove',
  roomConfig: 'room.config',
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
  gameConfig?: AvalonGameConfig | null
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
  gitCommit?: string
  buildTime?: string
  activeRooms: number
  uptimeSec: number
  games: ServerGameMeta[]
}

export interface CreateRoomResponse {
  roomCode: string
  gameId: string
  gameMeta: ServerGameMeta
  maxPlayers?: number
  gameConfig?: AvalonGameConfig | null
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

export interface AvalonRoleOption {
  id: string
  name: string
  faction: 'good' | 'evil'
  subtitle: string
  isUnique: boolean
}

export const AVALON_ROLE_OPTIONS: AvalonRoleOption[] = [
  { id: 'merlin', name: '梅林', faction: 'good', subtitle: '知晓所有坏人（除莫德雷德）', isUnique: true },
  { id: 'percival', name: '派西维尔', faction: 'good', subtitle: '看到梅林与莫甘娜候选', isUnique: true },
  { id: 'loyal_servant', name: '亚瑟忠臣', faction: 'good', subtitle: '普通蓝方骑士，可配置多名', isUnique: false },
  { id: 'assassin', name: '刺客', faction: 'evil', subtitle: '终局拥有一次刺杀梅林机会', isUnique: true },
  { id: 'morgana', name: '莫甘娜', faction: 'evil', subtitle: '伪装成梅林干扰派西维尔', isUnique: true },
  { id: 'mordred', name: '莫德雷德', faction: 'evil', subtitle: '梅林无法在夜晚看到你', isUnique: true },
  { id: 'oberon', name: '奥伯伦', faction: 'evil', subtitle: '独行坏人，不与红方互认', isUnique: true },
  { id: 'minion', name: '莫德雷德爪牙', faction: 'evil', subtitle: '普通红方随从，可配置多名', isUnique: false }
]

export const AVALON_GOOD_ROLES = AVALON_ROLE_OPTIONS.filter((r) => r.faction === 'good')
export const AVALON_EVIL_ROLES = AVALON_ROLE_OPTIONS.filter((r) => r.faction === 'evil')

export interface AvalonGameConfig {
  playerCount: number
  roleCounts: Record<string, number>
  includePercival: boolean
  includeMorgana: boolean
  includeMordred: boolean
  includeOberon: boolean
  ladyOfLake: boolean
  useDefault: boolean
}

export function standardAvalonSplit(playerCount: number): { good: number; evil: number } {
  switch (playerCount) {
    case 5:
      return { good: 3, evil: 2 }
    case 6:
      return { good: 4, evil: 2 }
    case 7:
      return { good: 4, evil: 3 }
    case 8:
      return { good: 5, evil: 3 }
    case 9:
      return { good: 6, evil: 3 }
    default:
      return { good: 6, evil: 4 }
  }
}

function buildRoleCountsFromLegacy(
  playerCount: number,
  flags: {
    includePercival: boolean
    includeMorgana: boolean
    includeMordred: boolean
    includeOberon: boolean
  }
): Record<string, number> {
  const split = standardAvalonSplit(playerCount)
  const counts: Record<string, number> = {}
  AVALON_ROLE_OPTIONS.forEach((r) => {
    counts[r.id] = 0
  })

  let goodUsed = 1
  counts.merlin = 1
  if (flags.includePercival && goodUsed < split.good) {
    counts.percival = 1
    goodUsed += 1
  }
  counts.loyal_servant = Math.max(0, split.good - goodUsed)

  let evilUsed = 1
  counts.assassin = 1
  if (flags.includeMorgana && evilUsed < split.evil) {
    counts.morgana = 1
    evilUsed += 1
  }
  if (flags.includeMordred && evilUsed < split.evil) {
    counts.mordred = 1
    evilUsed += 1
  }
  if (flags.includeOberon && evilUsed < split.evil) {
    counts.oberon = 1
    evilUsed += 1
  }
  counts.minion = Math.max(0, split.evil - evilUsed)
  return counts
}

export function recommendedAvalonConfig(rawPlayerCount: number): AvalonGameConfig {
  const playerCount = Math.min(Math.max(rawPlayerCount, 5), 10)
  const base =
    playerCount <= 6
      ? { includePercival: true, includeMorgana: true, includeMordred: false, includeOberon: false, ladyOfLake: false }
      : playerCount === 7
      ? { includePercival: true, includeMorgana: true, includeMordred: false, includeOberon: true, ladyOfLake: true }
      : playerCount === 8 || playerCount === 9
      ? { includePercival: true, includeMorgana: true, includeMordred: true, includeOberon: false, ladyOfLake: true }
      : { includePercival: true, includeMorgana: true, includeMordred: true, includeOberon: true, ladyOfLake: true }

  return {
    playerCount,
    roleCounts: buildRoleCountsFromLegacy(playerCount, base),
    ...base,
    useDefault: false
  }
}

export function normalizeAvalonConfig(
  cfg: Partial<AvalonGameConfig> | null | undefined,
  fallbackPlayerCount = 6
): AvalonGameConfig {
  const playerCount = Math.min(Math.max(cfg?.playerCount || fallbackPlayerCount, 5), 10)
  if (!cfg) {
    return recommendedAvalonConfig(playerCount)
  }
  const hasRoleCounts = cfg.roleCounts && Object.keys(cfg.roleCounts).length > 0
  const roleCounts: Record<string, number> = hasRoleCounts
    ? AVALON_ROLE_OPTIONS.reduce<Record<string, number>>((acc, r) => {
        acc[r.id] = Math.max(0, Number(cfg.roleCounts?.[r.id] || 0))
        return acc
      }, {})
    : buildRoleCountsFromLegacy(playerCount, {
        includePercival: cfg.includePercival ?? true,
        includeMorgana: cfg.includeMorgana ?? true,
        includeMordred: cfg.includeMordred ?? false,
        includeOberon: cfg.includeOberon ?? false
      })

  return {
    playerCount,
    roleCounts,
    includePercival: roleCounts.percival > 0,
    includeMorgana: roleCounts.morgana > 0,
    includeMordred: roleCounts.mordred > 0,
    includeOberon: roleCounts.oberon > 0,
    ladyOfLake: Boolean(cfg.ladyOfLake),
    useDefault: false
  }
}

export function getAvalonConfigStats(cfg: AvalonGameConfig): {
  goodCount: number
  evilCount: number
  totalRoles: number
  isValid: boolean
  validationMessage: string | null
} {
  const goodCount = AVALON_GOOD_ROLES.reduce((sum, r) => sum + (cfg.roleCounts[r.id] || 0), 0)
  const evilCount = AVALON_EVIL_ROLES.reduce((sum, r) => sum + (cfg.roleCounts[r.id] || 0), 0)
  const totalRoles = goodCount + evilCount
  let validationMessage: string | null = null
  if (totalRoles < cfg.playerCount) {
    validationMessage = `还需增加 ${cfg.playerCount - totalRoles} 个角色（当前 ${totalRoles}/${cfg.playerCount}）`
  } else if (totalRoles > cfg.playerCount) {
    validationMessage = `已超出 ${totalRoles - cfg.playerCount} 个角色（当前 ${totalRoles}/${cfg.playerCount}）`
  } else if (goodCount < 1 || evilCount < 1) {
    validationMessage = '蓝方与红方阵营各至少需要 1 名角色'
  }
  return {
    goodCount,
    evilCount,
    totalRoles,
    isValid: validationMessage === null,
    validationMessage
  }
}

export function updateAvalonRoleCount(
  cfg: AvalonGameConfig,
  roleId: string,
  newCount: number
): AvalonGameConfig {
  const role = AVALON_ROLE_OPTIONS.find((r) => r.id === roleId)
  if (!role) return cfg
  const maxAllowed = role.isUnique ? 1 : cfg.playerCount
  const clamped = Math.min(Math.max(newCount, 0), maxAllowed)
  const old = cfg.roleCounts[roleId] || 0
  if (clamped === old) return cfg

  const nextCounts = { ...cfg.roleCounts, [roleId]: clamped }
  if (role.isUnique) {
    const fillerId = role.faction === 'evil' ? 'minion' : 'loyal_servant'
    const delta = clamped - old
    const fillerCount = nextCounts[fillerId] || 0
    const nextTotal = AVALON_ROLE_OPTIONS.reduce((s, r) => s + (nextCounts[r.id] || 0), 0)
    if (delta > 0 && fillerCount >= delta) {
      nextCounts[fillerId] = fillerCount - delta
    } else if (delta < 0 && nextTotal < cfg.playerCount) {
      nextCounts[fillerId] = fillerCount + -delta
    }
  }

  return {
    ...cfg,
    roleCounts: nextCounts,
    includePercival: (nextCounts.percival || 0) > 0,
    includeMorgana: (nextCounts.morgana || 0) > 0,
    includeMordred: (nextCounts.mordred || 0) > 0,
    includeOberon: (nextCounts.oberon || 0) > 0,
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

// MARK: - Fool Killer Models

export interface FoolKillerGameConfig {
  playerCount: number
  killerCount: number
  mingleSeconds: number
  discussSeconds: number
}

export function recommendedFoolKillerConfig(rawPlayerCount = 6): FoolKillerGameConfig {
  const playerCount = Math.min(Math.max(rawPlayerCount, 4), 10)
  return {
    playerCount,
    killerCount: 1,
    mingleSeconds: 60,
    discussSeconds: 120
  }
}

export function normalizeFoolKillerConfig(
  cfg: Partial<FoolKillerGameConfig> | null | undefined,
  fallbackPlayerCount = 6
): FoolKillerGameConfig {
  const playerCount = Math.min(Math.max(cfg?.playerCount || fallbackPlayerCount, 4), 10)
  const killerCount = playerCount >= 8 && cfg?.killerCount === 2 ? 2 : 1
  return {
    playerCount,
    killerCount,
    mingleSeconds: cfg?.mingleSeconds || 60,
    discussSeconds: cfg?.discussSeconds || 120
  }
}

export function getFoolKillerConfigStats(cfg: FoolKillerGameConfig): {
  goodCount: number
  evilCount: number
  allowsTwoKillers: boolean
  isValid: boolean
  validationMessage: string | null
} {
  const evilCount = 1 + cfg.killerCount
  const goodCount = Math.max(0, cfg.playerCount - evilCount)
  const allowsTwoKillers = cfg.playerCount >= 8
  let validationMessage: string | null = null
  if (cfg.playerCount < 4 || cfg.playerCount > 10) {
    validationMessage = '人数需在 4–10 人之间'
  } else if (cfg.playerCount < 8 && cfg.killerCount > 1) {
    validationMessage = '8–10 人局才支持 2 名杀手'
  } else if (evilCount > goodCount) {
    validationMessage = '杀手阵营人数不能多于好人'
  }
  return {
    goodCount,
    evilCount,
    allowsTwoKillers,
    isValid: validationMessage === null,
    validationMessage
  }
}

export interface FoolKillerRoleInfo {
  id: 'boss' | 'killer' | 'civilian' | string
  name: string
  faction: 'good' | 'evil' | string
  description: string
}

export interface FoolKillerSecretSignal {
  id: string
  category: 'action' | 'phrase' | string
  title: string
  hint: string
}

export interface FoolKillerPlayerStatus {
  id: string
  nickname: string
  avatarId: string
  seat: number
  isHost: boolean
  isBot: boolean
  alive: boolean
  elimReason?: string
}

export interface FoolKillerPrivateInfo {
  role: FoolKillerRoleInfo
  secretSignal?: FoolKillerSecretSignal
  linked: boolean
  linkedPartnerIds?: string[]
  myLinkGuess?: string
  bossMarkedTargetId?: string
  hasSubmitted: boolean
  myNightTarget?: string
  myVoteTarget?: string
  hasVoted: boolean
}

export interface FoolKillerNightOutcome {
  round: number
  eliminatedIds: string[]
  friendlyFire: boolean
  friendlyKiller?: string
  summary: string
}

export interface FoolKillerVoteRecord {
  voterId: string
  targetId: string
}

export interface FoolKillerVoteOutcome {
  round: number
  records: FoolKillerVoteRecord[]
  tally: Record<string, number>
  abstainCount: number
  isTie: boolean
  eliminatedId?: string
  summary: string
}

export interface FoolKillerRoundSummary {
  round: number
  nightOutcome?: FoolKillerNightOutcome
  voteOutcome?: FoolKillerVoteOutcome
}

export interface FoolKillerRevealedRole {
  playerId: string
  role: FoolKillerRoleInfo
  linked?: boolean
}

export interface FoolKillerGameState {
  gameId: 'fool_killer' | string
  roomCode: string
  phase:
    | 'briefing'
    | 'mingle'
    | 'assassination'
    | 'night_result'
    | 'discussion'
    | 'voting'
    | 'vote_result'
    | 'game_over'
    | string
  currentRound: number
  phaseStartedAt: number
  config: FoolKillerGameConfig
  players: FoolKillerPlayerStatus[]
  aliveCount: number
  myPrivate: FoolKillerPrivateInfo
  briefingReadyIds: string[]
  nightSubmittedIds: string[]
  votedPlayerIds: string[]
  lastNightOutcome?: FoolKillerNightOutcome
  lastVoteOutcome?: FoolKillerVoteOutcome
  roundHistory: FoolKillerRoundSummary[]
  winner?: 'good' | 'evil' | string
  winReason?: string
  friendlyFireEnd?: boolean
  revealedSignal?: FoolKillerSecretSignal
  revealedRoles?: FoolKillerRevealedRole[]
  voiceCue: AvalonVoiceCue
  historyLog: string[]
}

export type AnyGameState = AvalonGameState | FoolKillerGameState
