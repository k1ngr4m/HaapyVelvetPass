import { ScrollView, Text, View } from '@tarojs/components'
import { VPHaptics } from '../core/haptics'
import {
  FoolKillerGameConfig,
  getFoolKillerConfigStats,
  RoomPlayer
} from '../core/models'

const PLAYER_COUNTS = [5, 6, 7, 8, 9, 10]

export function FoolKillerConfigEditor({
  config,
  minPlayerCount = 5,
  players = [],
  onChange
}: {
  config: FoolKillerGameConfig
  minPlayerCount?: number
  players?: RoomPlayer[]
  onChange: (next: FoolKillerGameConfig) => void
}) {
  const stats = getFoolKillerConfigStats(config)
  const hasBots = players.some((p) => p.isBot)
  const sortedPlayers = [...players].sort((a, b) => a.seat - b.seat)

  const handleCountChange = (count: number) => {
    if (count < minPlayerCount) return
    VPHaptics.light()
    const isFive = count === 5
    onChange({
      ...config,
      playerCount: count,
      killerCount: 1,
      totalBullets: isFive ? 3 : 4,
      targetKills: isFive ? 2 : 3
    })
  }

  const handleDebugRoleChange = (role: 'boss' | 'killer', targetId?: string) => {
    VPHaptics.light()
    const next: FoolKillerGameConfig = { ...config }
    if (role === 'boss') {
      next.debugBossId = targetId
      if (targetId && next.debugKillerId === targetId) {
        next.debugKillerId = undefined
      }
    } else {
      next.debugKillerId = targetId
      if (targetId && next.debugBossId === targetId) {
        next.debugBossId = undefined
      }
    }
    onChange(next)
  }

  const renderDebugRoleRow = (role: 'boss' | 'killer', label: string, selectedId?: string) => {
    const validSelected =
      selectedId && sortedPlayers.some((p) => p.id === selectedId) ? selectedId : undefined
    return (
      <View className='fk-debug-row'>
        <Text className='fk-debug-row__label'>{label}</Text>
        <ScrollView scrollX className='fk-debug-scroll'>
          <View className='fk-debug-scroll__inner'>
            <View
              className={`fk-debug-chip ${!validSelected ? 'fk-debug-chip--active' : ''}`}
              onClick={() => handleDebugRoleChange(role, undefined)}
            >
              <Text className='fk-debug-chip__text'>随机</Text>
            </View>
            {sortedPlayers.map((p) => {
              const active = validSelected === p.id
              return (
                <View
                  key={p.id}
                  className={`fk-debug-chip ${active ? 'fk-debug-chip--active' : ''}`}
                  onClick={() => handleDebugRoleChange(role, p.id)}
                >
                  <Text className='fk-debug-chip__text'>
                    {p.seat}号 {p.nickname}
                  </Text>
                </View>
              )
            })}
          </View>
        </ScrollView>
      </View>
    )
  }

  return (
    <View className='fk-cfg'>
      <View className='fk-cfg__header'>
        <Text className='fk-cfg__title'>🎭 笨蛋杀手房间配置</Text>
        <Text className='fk-cfg__summary'>
          {stats.goodCount} 好人 · {stats.evilCount} 邪恶
        </Text>
      </View>

      <View className='fk-cfg__block'>
        <Text className='fk-cfg__label'>游戏人数（5–10 人）</Text>
        <View className='fk-cfg__grid-6'>
          {PLAYER_COUNTS.map((count) => {
            const disabled = count < minPlayerCount
            const active = config.playerCount === count
            return (
              <View
                key={count}
                className={`fk-chip ${active ? 'fk-chip--active' : ''} ${
                  disabled ? 'fk-chip--disabled' : ''
                }`}
                onClick={() => handleCountChange(count)}
              >
                <Text className='fk-chip__text'>{count}</Text>
              </View>
            )
          })}
        </View>
      </View>

      <View className='fk-cfg__block'>
        <Text className='fk-cfg__label'>固定编排与规则</Text>
        <View className='fk-cfg__grid-3'>
          <View className='fk-chip fk-chip--active'>
            <Text className='fk-chip__text'>1老板 1杀手</Text>
          </View>
          <View className='fk-chip'>
            <Text className='fk-chip__text'>共 {config.totalBullets} 发子弹</Text>
          </View>
          <View className='fk-chip'>
            <Text className='fk-chip__text'>杀对 {config.targetKills} 次投票</Text>
          </View>
        </View>
      </View>

      {hasBots && (
        <View className='fk-cfg__block'>
          <Text className='fk-cfg__label fk-gold-num'>测试指定身份（含 AI 时生效）</Text>
          {renderDebugRoleRow('boss', '老板', config.debugBossId)}
          {renderDebugRoleRow('killer', '杀手', config.debugKillerId)}
        </View>
      )}
    </View>
  )
}
