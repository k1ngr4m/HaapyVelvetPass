import { useEffect, useState } from 'react'
import Taro from '@tarojs/taro'
import { Button, Switch, Text, View } from '@tarojs/components'
import { VPHaptics } from '../core/haptics'
import {
  AvalonGameConfig,
  ConnectionStatus,
  PlayerProfile,
  recommendedAvalonConfig,
  RoomPlayer,
  RoomState
} from '../core/models'
import { sessionStore } from '../core/sessionStore'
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
  const [avalonConfig, setAvalonConfig] = useState<AvalonGameConfig>(() =>
    recommendedAvalonConfig(6)
  )
  const [didManualEdit, setDidManualEdit] = useState(false)

  const players = room?.players || []
  const playerCount = players.length
  const botCount = players.filter((p) => p.isBot).length
  const isHost = Boolean(room && room.hostId === profile.id)
  const me = players.find((p) => p.id === profile.id)

  const allGuestsReady =
    Boolean(room) && players.every((p) => p.isHost || p.isReady)
  const canStartGame =
    Boolean(room) &&
    isHost &&
    allGuestsReady &&
    playerCount >= (room?.gameMeta.minPlayers || 5) &&
    playerCount <= (room?.gameMeta.maxPlayers || 10)

  useEffect(() => {
    if (!didManualEdit && playerCount >= 5) {
      setAvalonConfig(recommendedAvalonConfig(playerCount))
    }
  }, [playerCount, didManualEdit])

  const renderConnectionPill = () => {
    switch (connectionStatus.state) {
      case 'connected':
        return <VPStatusPill text='实时同步中' dotColor='#3D8B6E' />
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

  const updateConfigField = (key: keyof AvalonGameConfig, value: boolean) => {
    setDidManualEdit(true)
    setAvalonConfig((prev) => ({ ...prev, [key]: value }))
  }

  const startButtonTitle = (() => {
    if (!room) return '开始游戏'
    if (!allGuestsReady) return '等待所有玩家准备...'
    if (playerCount < room.gameMeta.minPlayers) {
      return `至少需要 ${room.gameMeta.minPlayers} 人开局（可点上方补位 AI）`
    }
    return `开始 ${room.gameMeta.name}（${playerCount} 人局）`
  })()

  const totalSlots = Math.max(playerCount, Math.min(room?.maxPlayers || 10, 6))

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
            {room?.gameMeta && (
              <Text className='room-hero__count'>
                {playerCount} / {room.gameMeta.maxPlayers} 人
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
                {playerCount < (room?.gameMeta.minPlayers || 5) && (
                  <View
                    className='bot-pill bot-pill--gold'
                    onClick={() => {
                      VPHaptics.light()
                      sessionStore.addBots(0)
                    }}
                  >
                    <Text>✦ 一键补齐 5 人</Text>
                  </View>
                )}
                <View
                  className='bot-pill'
                  onClick={() => {
                    VPHaptics.light()
                    sessionStore.addBots(1)
                  }}
                >
                  <Text>＋1 AI</Text>
                </View>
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
                <View className='card-subhead'>
                  <Text className='card-subhead__title'>⛨ 阿瓦隆角色板子</Text>
                  <Text
                    className='recommend-chip'
                    onClick={() => {
                      VPHaptics.light()
                      setDidManualEdit(false)
                      setAvalonConfig(recommendedAvalonConfig(Math.max(playerCount, 5)))
                    }}
                  >
                    按人数推荐
                  </Text>
                </View>

                <Text className='board-note'>
                  默认必含：梅林（蓝）、刺客（红），其余席位自动补齐忠臣与爪牙。
                </Text>

                <View className='role-toggles'>
                  <RoleToggleRow
                    title='派西维尔（蓝）'
                    subtitle='看到梅林与莫甘娜候选'
                    checked={avalonConfig.includePercival}
                    onChange={(v) => updateConfigField('includePercival', v)}
                  />
                  <RoleToggleRow
                    title='莫甘娜（红）'
                    subtitle='伪装成梅林干扰派西维尔'
                    checked={avalonConfig.includeMorgana}
                    onChange={(v) => updateConfigField('includeMorgana', v)}
                  />
                  <RoleToggleRow
                    title='莫德雷德（红）'
                    subtitle='梅林无法在夜晚看到你'
                    checked={avalonConfig.includeMordred}
                    onChange={(v) => updateConfigField('includeMordred', v)}
                  />
                  <RoleToggleRow
                    title='奥伯伦（红）'
                    subtitle='独行坏人，不与红方互认'
                    checked={avalonConfig.includeOberon}
                    onChange={(v) => updateConfigField('includeOberon', v)}
                  />
                  <View className='vp-divider' />
                  <RoleToggleRow
                    title='湖中仙女扩展'
                    subtitle='第 2/3/4 轮任务后私密查验阵营（7人+推荐）'
                    checked={avalonConfig.ladyOfLake}
                    onChange={(v) => updateConfigField('ladyOfLake', v)}
                  />
                </View>
              </VPLuxuryCard>
            )}
          </>
        ) : (
          <VPLuxuryCard className='room-section'>
            <View className='card-subhead'>
              <Text className='card-subhead__title'>♛ 阵营配置建议</Text>
              <Text className='card-subhead__hint'>黄金人数 6–8 人 · 支持湖中仙女</Text>
            </View>
            <View className='faction-preview-row'>
              <View className='faction-chip faction-chip--good'>
                <Text className='faction-chip__title'>蓝方 · 亚瑟忠臣</Text>
                <Text className='faction-chip__roles'>梅林 / 派西维尔 / 忠臣</Text>
              </View>
              <View className='faction-chip faction-chip--evil'>
                <Text className='faction-chip__title'>红方 · 莫德雷德</Text>
                <Text className='faction-chip__roles'>刺客 / 莫甘娜 / 莫德雷德 / 奥伯伦</Text>
              </View>
            </View>
          </VPLuxuryCard>
        )}
      </View>

      {/* Bottom Action Bar */}
      <View className='room-bottom-bar'>
        {isHost ? (
          <VPPrimaryButton
            title={startButtonTitle}
            icon='▶'
            disabled={!canStartGame}
            onClick={() => sessionStore.startGame(avalonConfig, false)}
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

function RoleToggleRow({
  title,
  subtitle,
  checked,
  onChange
}: {
  title: string
  subtitle: string
  checked: boolean
  onChange: (val: boolean) => void
}) {
  return (
    <View className='role-toggle-row'>
      <View className='role-toggle-row__info'>
        <Text className='role-toggle-row__title'>{title}</Text>
        <Text className='role-toggle-row__sub'>{subtitle}</Text>
      </View>
      <Switch
        checked={checked}
        color='#D4AF6A'
        onChange={(e) => onChange(e.detail.value)}
      />
    </View>
  )
}
