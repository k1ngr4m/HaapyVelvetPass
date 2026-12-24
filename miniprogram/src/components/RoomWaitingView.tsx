import { useEffect, useState } from 'react'
import Taro from '@tarojs/taro'
import { Button, Text, View } from '@tarojs/components'
import { VPHaptics } from '../core/haptics'
import {
  AVALON_ROLE_OPTIONS,
  AvalonGameConfig,
  ConnectionStatus,
  FoolKillerGameConfig,
  getAvalonConfigStats,
  getFoolKillerConfigStats,
  normalizeAvalonConfig,
  normalizeFoolKillerConfig,
  PlayerProfile,
  recommendedAvalonConfig,
  recommendedFoolKillerConfig,
  RoomPlayer,
  RoomState
} from '../core/models'
import { sessionStore } from '../core/sessionStore'
import { AvalonConfigEditor } from './AvalonConfigEditor'
import { FoolKillerConfigEditor } from './FoolKillerConfigEditor'
import { GameRulesEntryCard, GameRulesModal } from './GameRulesModal'
import {
  VPAvatarView,
  VPLuxuryCard,
  VPPrimaryButton,
  VPSecondaryButton,
  VPStatusPill
} from './VPComponents'

export function RoomWaitingView({
  room,
  profile,
  connectionStatus,
  onLeave
}: {
  room: RoomState | null
  profile: PlayerProfile
  connectionStatus: ConnectionStatus
  onLeave: () => void
}) {
  const [copied, setCopied] = useState(false)
  const [showRulesModal, setShowRulesModal] = useState(false)
  const [avalonConfig, setAvalonConfig] = useState<AvalonGameConfig>(() =>
    recommendedAvalonConfig(6)
  )
  const [foolKillerConfig, setFoolKillerConfig] = useState<FoolKillerGameConfig>(() =>
    recommendedFoolKillerConfig(6)
  )

  const players = room?.players || []
  const playerCount = players.length
  const targetPlayerCount =
    room?.maxPlayers ||
    (room?.gameId === 'fool_killer' ? foolKillerConfig.playerCount : avalonConfig.playerCount)
  const botCount = players.filter((p) => p.isBot).length
  const isHost = Boolean(room && room.hostId === profile.id)
  const me = players.find((p) => p.id === profile.id)
  const avalonStats = getAvalonConfigStats(avalonConfig)
  const foolKillerStats = getFoolKillerConfigStats(foolKillerConfig)

  const allGuestsReady =
    Boolean(room) && players.every((p) => p.isHost || p.isReady)
  const canStartGame =
    Boolean(room) &&
    isHost &&
    allGuestsReady &&
    (room?.gameId === 'avalon'
      ? avalonStats.isValid && playerCount === avalonConfig.playerCount
      : room?.gameId === 'fool_killer'
      ? foolKillerStats.isValid && playerCount === foolKillerConfig.playerCount
      : playerCount >= (room?.gameMeta.minPlayers || 5) &&
        playerCount <= (room?.maxPlayers || 10))

  useEffect(() => {
    if (room && room.gameId === 'avalon') {
      setAvalonConfig(normalizeAvalonConfig(room.gameConfig, room.maxPlayers))
    } else if (room && room.gameId === 'fool_killer') {
      setFoolKillerConfig(
        normalizeFoolKillerConfig(
          room.gameConfig as Partial<FoolKillerGameConfig> | undefined,
          room.maxPlayers
        )
      )
    }
  }, [room?.gameId, room?.maxPlayers, room?.gameConfig])

  const renderConnectionPill = () => {
    switch (connectionStatus.state) {
      case 'connected':
        return null
      case 'connecting':
      case 'reconnecting':
        return <VPStatusPill text='连接中...' dotColor='#D4AF6A' />
      case 'failed':
        return (
          <View onClick={() => sessionStore.reconnectIfNeeded()}>
            <VPStatusPill text='已断开 · 点击重连' dotColor='#A8424B' />
          </View>
        )
      default:
        return <VPStatusPill text='未连接' dotColor='#5F5B54' />
    }
  }

  const handleCopyCode = () => {
    if (!room?.roomCode) return
    Taro.setClipboardData({ data: room.roomCode })
    VPHaptics.success()
    setCopied(true)
    setTimeout(() => setCopied(false), 1500)
  }

  const handleAvalonConfigChange = (next: AvalonGameConfig) => {
    setAvalonConfig(next)
    const nextStats = getAvalonConfigStats(next)
    if (nextStats.isValid) {
      sessionStore.updateRoomConfig(next.playerCount, next)
    }
  }

  const handleFoolKillerConfigChange = (next: FoolKillerGameConfig) => {
    setFoolKillerConfig(next)
    const nextStats = getFoolKillerConfigStats(next)
    if (nextStats.isValid) {
      sessionStore.updateRoomConfig(next.playerCount, next)
    }
  }

  const startButtonTitle = (() => {
    if (!room) return '开始游戏'
    if (!allGuestsReady) return '等待所有玩家准备...'
    if (room.gameId === 'avalon') {
      if (avalonStats.validationMessage) return avalonStats.validationMessage
      if (playerCount < avalonConfig.playerCount) {
        return `还差 ${avalonConfig.playerCount - playerCount} 人（可点上方一键补位 AI）`
      }
      if (playerCount > avalonConfig.playerCount) {
        return `在座人数超出配置的 ${avalonConfig.playerCount} 人局`
      }
      return `开始阿瓦隆（${avalonConfig.playerCount} 人局）`
    }
    if (room.gameId === 'fool_killer') {
      if (foolKillerStats.validationMessage) return foolKillerStats.validationMessage
      if (playerCount < foolKillerConfig.playerCount) {
        return `还差 ${foolKillerConfig.playerCount - playerCount} 人（可点上方一键补位 AI）`
      }
      if (playerCount > foolKillerConfig.playerCount) {
        return `在座人数超出配置的 ${foolKillerConfig.playerCount} 人局`
      }
      return `开始笨蛋杀手（${foolKillerConfig.playerCount} 人局）`
    }
    if (playerCount < room.gameMeta.minPlayers) {
      return `至少需要 ${room.gameMeta.minPlayers} 人开局（可点上方补位 AI）`
    }
    return `开始 ${room.gameMeta.name}（${playerCount} 人局）`
  })()

  const totalSlots = Math.max(playerCount, room?.maxPlayers || 6)

  const renderPlayerCard = (player: RoomPlayer) => {
    const tag = player.isHost
      ? { text: '房主', color: '#D4AF6A' }
      : player.isBot
      ? { text: 'AI 已就绪', color: '#4E7FA8' }
      : player.isReady
      ? { text: '已准备', color: '#3D8B6E' }
      : { text: '等待准备', color: '#9B968B' }

    return (
      <View
        key={player.id}
        className={`seat-card ${player.isReady || player.isHost ? 'seat-card--ready' : ''}`}
      >
        <View className='seat-card__top'>
          <VPAvatarView avatarId={player.avatarId} size={38} showGoldRing={player.isHost} />
          <View className='seat-card__info'>
            <View className='seat-card__name-row'>
              <Text className='seat-card__name'>{player.nickname}</Text>
              {player.isHost && <Text className='seat-card__crown'>♛</Text>}
            </View>
            <Text className='seat-card__sub'>
              {player.seat} 号位
              {player.id === profile.id ? ' · 我' : player.isBot ? ' · AI' : ''}
            </Text>
          </View>
        </View>

        <View className='seat-card__bottom'>
          <View className='seat-status'>
            <View className='seat-status__dot' style={{ backgroundColor: tag.color }} />
            <Text className='seat-status__text' style={{ color: tag.color }}>
              {tag.text}
            </Text>
          </View>

          {isHost && !player.isHost && (
            <Text
              className='seat-kick-btn'
              onClick={() => {
                VPHaptics.warning()
                if (player.isBot) {
                  sessionStore.removeBot(player.id)
                } else {
                  sessionStore.kickPlayer(player.id)
                }
              }}
            >
              ✕
            </Text>
          )}
        </View>
      </View>
    )
  }

  return (
    <View className='room-waiting'>
      {/* Top Bar */}
      <View className='room-topbar'>
        <View
          className='room-back-pill'
          onClick={() => {
            VPHaptics.light()
            onLeave()
          }}
        >
          <Text>‹ 离开</Text>
        </View>
        {renderConnectionPill()}
      </View>

      <View className='room-scroll-body'>
        {/* Room Code Hero Card */}
        <VPLuxuryCard highlightBorder className='room-section'>
          <View className='room-hero__head'>
            <View>
              <Text className='room-hero__eyebrow'>
                {(room?.gameMeta.englishName || 'VELVETPASS').toUpperCase()}
              </Text>
              <Text className='room-hero__title'>{room?.gameMeta.name || '加载中...'}</Text>
            </View>
            {room && (
              <Text className='room-hero__count'>
                {playerCount} / {room.maxPlayers} 人
              </Text>
            )}
          </View>

          <View className='vp-divider' />

          <View className='room-hero__code-row'>
            <View onClick={handleCopyCode}>
              <Text className='room-hero__code-label'>
                房间号（{copied ? '已复制' : '点击复制'}）
              </Text>
              <View className='room-hero__code-val'>
                <Text className='room-hero__code-text'>{room?.roomCode || '------'}</Text>
                <Text className='room-hero__copy-icon'>{copied ? '✓' : '❐'}</Text>
              </View>
            </View>

            <Button className='room-share-btn' openType='share'>
              <Text className='room-share-btn__icon'>↗</Text>
              <Text className='room-share-btn__text'>邀好友</Text>
            </Button>
          </View>
        </VPLuxuryCard>

        {/* Seats Grid */}
        <View className='room-section'>
          <View className='seats-header'>
            <Text className='seats-header__title'>在座玩家</Text>
            {room?.gameMeta && (
              <Text className='seats-header__sub'>
                标准 {room.gameMeta.minPlayers}–{room.gameMeta.maxPlayers} 人 · 推荐{' '}
                {room.gameMeta.recommendedMin}–{room.gameMeta.recommendedMax} 人
              </Text>
            )}
          </View>

          <View className='seats-grid'>
            {Array.from({ length: totalSlots }).map((_, idx) =>
              idx < players.length ? (
                renderPlayerCard(players[idx])
              ) : (
                <View key={`empty-${idx}`} className='seat-card seat-card--empty'>
                  <Text className='seat-empty__icon'>＋</Text>
                  <Text className='seat-empty__text'>等待加入 · {idx + 1} 号位</Text>
                </View>
              )
            )}
          </View>
        </View>

        {/* Host Controls: AI Bots + Avalon Role Board */}
        {isHost ? (
          <>
            <VPLuxuryCard className='room-section'>
              <View className='card-subhead'>
                <Text className='card-subhead__title'>⚙ AI 补位玩家</Text>
                <Text className='card-subhead__hint'>方便单机/双机测试 5–10 人局</Text>
              </View>

              <View className='bot-btn-row'>
                {playerCount < targetPlayerCount && (
                  <View
                    className='bot-pill bot-pill--gold'
                    onClick={() => {
                      VPHaptics.light()
                      sessionStore.addBots(0)
                    }}
                  >
                    <Text>✦ 一键补齐 {targetPlayerCount} 人</Text>
                  </View>
                )}
                {playerCount < targetPlayerCount && (
                  <View
                    className='bot-pill'
                    onClick={() => {
                      VPHaptics.light()
                      sessionStore.addBots(1)
                    }}
                  >
                    <Text>＋1 AI</Text>
                  </View>
                )}
                {botCount > 0 && (
                  <View
                    className='bot-pill'
                    onClick={() => {
                      VPHaptics.light()
                      sessionStore.removeBot()
                    }}
                  >
                    <Text>－移除 1 位</Text>
                  </View>
                )}
              </View>
            </VPLuxuryCard>

            {room?.gameId === 'avalon' && (
              <VPLuxuryCard className='room-section'>
                <AvalonConfigEditor
                  config={avalonConfig}
                  minPlayerCount={Math.max(5, playerCount)}
                  onChange={handleAvalonConfigChange}
                />
              </VPLuxuryCard>
            )}
            {room?.gameId === 'fool_killer' && (
              <VPLuxuryCard className='room-section'>
                <FoolKillerConfigEditor
                  config={foolKillerConfig}
                  minPlayerCount={Math.max(5, playerCount)}
                  players={room?.players || []}
                  onChange={handleFoolKillerConfigChange}
                />
              </VPLuxuryCard>
            )}
          </>
        ) : room?.gameId === 'fool_killer' ? (
          <VPLuxuryCard className='room-section'>
            <View className='card-subhead'>
              <Text className='card-subhead__title'>🎭 本局笨蛋杀手配置</Text>
              <Text className='card-subhead__hint'>
                {foolKillerConfig.playerCount} 人局 · {foolKillerStats.goodCount} 好人{' '}
                {foolKillerStats.evilCount} 邪恶
              </Text>
            </View>
            <Text className='fk-muted'>
              阵营：1 老板 + 1 杀手 + {foolKillerStats.goodCount} 好人
            </Text>
            <Text className='fk-muted'>
              规则：共 {foolKillerConfig.totalBullets} 发子弹 · 杀对 {foolKillerConfig.targetKills}{' '}
              次进入最终投票
            </Text>
          </VPLuxuryCard>
        ) : (
          <VPLuxuryCard className='room-section'>
            <View className='card-subhead'>
              <Text className='card-subhead__title'>⛨ 本局阿瓦隆配置</Text>
              <Text className='card-subhead__hint'>
                {avalonConfig.playerCount} 人局 · {avalonStats.goodCount} 蓝 {avalonStats.evilCount} 红
              </Text>
            </View>
            <View className='avalon-guest-roles'>
              {AVALON_ROLE_OPTIONS.filter((r) => (avalonConfig.roleCounts[r.id] || 0) > 0).map(
                (r) => (
                  <View
                    key={r.id}
                    className={`avalon-guest-chip ${
                      r.faction === 'evil' ? 'avalon-guest-chip--evil' : 'avalon-guest-chip--good'
                    }`}
                  >
                    <View
                      className={`avalon-cfg-role__dot ${
                        r.faction === 'evil'
                          ? 'avalon-cfg-role__dot--evil'
                          : 'avalon-cfg-role__dot--good'
                      }`}
                    />
                    <Text className='avalon-guest-chip__text'>
                      {r.name} ×{avalonConfig.roleCounts[r.id]}
                    </Text>
                  </View>
                )
              )}
            </View>
            {avalonConfig.ladyOfLake && (
              <Text className='avalon-guest-lady'>已开启：湖中仙女扩展</Text>
            )}
          </VPLuxuryCard>
        )}

        {room && (
          <GameRulesEntryCard
            gameId={room.gameId}
            gameName={room.gameMeta.name}
            className='room-section'
            onClick={() => setShowRulesModal(true)}
          />
        )}
      </View>

      <GameRulesModal
        visible={showRulesModal}
        gameId={room?.gameId}
        gameName={room?.gameMeta.name}
        onClose={() => setShowRulesModal(false)}
      />

      {/* Bottom Action Bar */}
      <View className='room-bottom-bar'>
        {isHost ? (
          <VPPrimaryButton
            title={startButtonTitle}
            icon='▶'
            disabled={!canStartGame}
            onClick={() =>
              sessionStore.startGame(
                room?.gameId === 'fool_killer' ? foolKillerConfig : avalonConfig,
                false
              )
            }
          />
        ) : me?.isReady ? (
          <VPSecondaryButton
            title='取消准备'
            icon='◷'
            tint='#9B968B'
            onClick={() => sessionStore.setReady(false)}
          />
        ) : (
          <VPPrimaryButton
            title='我已准备'
            icon='✓'
            onClick={() => sessionStore.setReady(true)}
          />
        )}
      </View>
    </View>
  )
}
