import { Text, View } from '@tarojs/components'
import { VPHaptics } from '../core/haptics'
import {
  FoolKillerGameConfig,
  getFoolKillerConfigStats
} from '../core/models'

const PLAYER_COUNTS = [5, 6, 7, 8, 9, 10]

export function FoolKillerConfigEditor({
  config,
  minPlayerCount = 5,
  onChange
}: {
  config: FoolKillerGameConfig
  minPlayerCount?: number
  onChange: (next: FoolKillerGameConfig) => void
}) {
  const stats = getFoolKillerConfigStats(config)

  const handleCountChange = (count: number) => {
    if (count < minPlayerCount) return
    VPHaptics.light()
    onChange({
      playerCount: count,
      killerCount: 1,
      totalBullets: 4,
      targetKills: 3
    })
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
            <Text className='fk-chip__text'>共 4 发子弹</Text>
          </View>
          <View className='fk-chip'>
            <Text className='fk-chip__text'>杀对 3 次投票</Text>
          </View>
        </View>
      </View>
    </View>
  )
}
