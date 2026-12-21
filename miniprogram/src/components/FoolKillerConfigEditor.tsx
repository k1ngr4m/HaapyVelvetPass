import { Text, View } from '@tarojs/components'
import { VPHaptics } from '../core/haptics'
import {
  FoolKillerGameConfig,
  getFoolKillerConfigStats
} from '../core/models'

const PLAYER_COUNTS = [4, 5, 6, 7, 8, 9, 10]
const MINGLE_OPTIONS = [30, 60, 90, 120]
const DISCUSS_OPTIONS = [60, 120, 180]

export function FoolKillerConfigEditor({
  config,
  minPlayerCount = 4,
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
      ...config,
      playerCount: count,
      killerCount: count < 8 && config.killerCount > 1 ? 1 : config.killerCount
    })
  }

  const handleKillerCount = (killerCount: number) => {
    if (killerCount === 2 && !stats.allowsTwoKillers) return
    VPHaptics.light()
    onChange({ ...config, killerCount })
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
        <Text className='fk-cfg__label'>游戏人数（4–10 人）</Text>
        <View className='fk-cfg__grid-7'>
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
        <View className='fk-cfg__row-between'>
          <Text className='fk-cfg__label'>杀手人数（固定 1 老板）</Text>
          {!stats.allowsTwoKillers && (
            <Text className='fk-cfg__hint'>8 人起可开启双杀手</Text>
          )}
        </View>
        <View className='fk-cfg__grid-2'>
          <View
            className={`fk-chip ${config.killerCount === 1 ? 'fk-chip--active' : ''}`}
            onClick={() => handleKillerCount(1)}
          >
            <Text className='fk-chip__text'>1 老板 + 1 杀手</Text>
          </View>
          <View
            className={`fk-chip ${config.killerCount === 2 ? 'fk-chip--active' : ''} ${
              !stats.allowsTwoKillers ? 'fk-chip--disabled' : ''
            }`}
            onClick={() => handleKillerCount(2)}
          >
            <Text className='fk-chip__text'>1 老板 + 2 杀手</Text>
          </View>
        </View>
      </View>

      <View className='fk-cfg__block'>
        <Text className='fk-cfg__label'>自由接头建议时长</Text>
        <View className='fk-cfg__grid-4'>
          {MINGLE_OPTIONS.map((sec) => (
            <View
              key={sec}
              className={`fk-chip ${config.mingleSeconds === sec ? 'fk-chip--active' : ''}`}
              onClick={() => {
                VPHaptics.light()
                onChange({ ...config, mingleSeconds: sec })
              }}
            >
              <Text className='fk-chip__text'>{sec}s</Text>
            </View>
          ))}
        </View>
      </View>

      <View className='fk-cfg__block'>
        <Text className='fk-cfg__label'>自由讨论建议时长</Text>
        <View className='fk-cfg__grid-3'>
          {DISCUSS_OPTIONS.map((sec) => (
            <View
              key={sec}
              className={`fk-chip ${config.discussSeconds === sec ? 'fk-chip--active' : ''}`}
              onClick={() => {
                VPHaptics.light()
                onChange({ ...config, discussSeconds: sec })
              }}
            >
              <Text className='fk-chip__text'>{sec}s</Text>
            </View>
          ))}
        </View>
      </View>
    </View>
  )
}
