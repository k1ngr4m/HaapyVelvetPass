import { Switch, Text, View } from '@tarojs/components'
import { VPHaptics } from '../core/haptics'
import {
  AVALON_EVIL_ROLES,
  AVALON_GOOD_ROLES,
  AvalonGameConfig,
  AvalonRoleOption,
  getAvalonConfigStats,
  recommendedAvalonConfig,
  standardAvalonSplit,
  updateAvalonRoleCount
} from '../core/models'

const PLAYER_COUNT_OPTIONS = [5, 6, 7, 8, 9, 10]

export function AvalonConfigEditor({
  config,
  minPlayerCount = 5,
  onChange
}: {
  config: AvalonGameConfig
  minPlayerCount?: number
  onChange: (next: AvalonGameConfig) => void
}) {
  const stats = getAvalonConfigStats(config)
  const split = standardAvalonSplit(config.playerCount)

  const renderRoleRow = (role: AvalonRoleOption) => {
    const current = config.roleCounts[role.id] || 0
    const maxAllowed = role.isUnique ? 1 : config.playerCount
    const isEvil = role.faction === 'evil'

    return (
      <View key={role.id} className='avalon-cfg-role'>
        <View
          className={`avalon-cfg-role__dot ${
            current > 0
              ? isEvil
                ? 'avalon-cfg-role__dot--evil'
                : 'avalon-cfg-role__dot--good'
              : ''
          }`}
        />
        <View className='avalon-cfg-role__info'>
          <View className='avalon-cfg-role__name-row'>
            <Text
              className={`avalon-cfg-role__name ${
                current === 0 ? 'avalon-cfg-role__name--off' : ''
              }`}
            >
              {role.name}
            </Text>
            {current > 0 && (
              <Text
                className={`avalon-cfg-role__tag ${
                  isEvil ? 'avalon-cfg-role__tag--evil' : 'avalon-cfg-role__tag--good'
                }`}
              >
                已开启
              </Text>
            )}
          </View>
          <Text className='avalon-cfg-role__sub'>{role.subtitle}</Text>
        </View>

        <View className='avalon-cfg-stepper'>
          <View
            className={`avalon-cfg-step-btn ${current <= 0 ? 'avalon-cfg-step-btn--disabled' : ''}`}
            onClick={() => {
              if (current <= 0) return
              VPHaptics.light()
              onChange(updateAvalonRoleCount(config, role.id, current - 1))
            }}
          >
            <Text>－</Text>
          </View>
          <Text
            className={`avalon-cfg-step-val ${current === 0 ? 'avalon-cfg-step-val--zero' : ''}`}
          >
            {current}
          </Text>
          <View
            className={`avalon-cfg-step-btn avalon-cfg-step-btn--plus ${
              current >= maxAllowed ? 'avalon-cfg-step-btn--disabled' : ''
            }`}
            onClick={() => {
              if (current >= maxAllowed) return
              VPHaptics.light()
              onChange(updateAvalonRoleCount(config, role.id, current + 1))
            }}
          >
            <Text>＋</Text>
          </View>
        </View>
      </View>
    )
  }

  return (
    <View className='avalon-cfg'>
      <View className='avalon-cfg__head'>
        <Text className='avalon-cfg__title'>⛨ 阿瓦隆房间配置</Text>
        <Text
          className='avalon-cfg__recommend'
          onClick={() => {
            VPHaptics.light()
            onChange(recommendedAvalonConfig(Math.max(config.playerCount, minPlayerCount)))
          }}
        >
          按人数推荐
        </Text>
      </View>

      {/* Player count pills */}
      <View className='avalon-cfg__block'>
        <View className='avalon-cfg__label-row'>
          <Text className='avalon-cfg__label'>游戏人数</Text>
          <Text className='avalon-cfg__hint'>
            标准推荐 {split.good} 蓝 · {split.evil} 红
          </Text>
        </View>
        <View className='avalon-cfg__count-grid'>
          {PLAYER_COUNT_OPTIONS.map((count) => {
            const selected = config.playerCount === count
            const disabled = count < minPlayerCount
            return (
              <View
                key={count}
                className={`avalon-cfg__count-pill ${
                  selected ? 'avalon-cfg__count-pill--active' : ''
                } ${disabled ? 'avalon-cfg__count-pill--disabled' : ''}`}
                onClick={() => {
                  if (disabled) return
                  VPHaptics.light()
                  onChange(recommendedAvalonConfig(count))
                }}
              >
                <Text>{count}人</Text>
              </View>
            )
          })}
        </View>
      </View>

      {/* Live summary bar */}
      <View className='avalon-cfg__summary'>
        <View className='avalon-cfg__summary-left'>
          <Text
            className={`avalon-cfg__summary-total ${
              stats.isValid ? '' : 'avalon-cfg__summary-total--err'
            }`}
          >
            已配 {stats.totalRoles} / {config.playerCount} 人
          </Text>
          <Text className='avalon-cfg__summary-sep'>·</Text>
          <Text className='avalon-cfg__summary-good'>蓝 {stats.goodCount}</Text>
          <Text className='avalon-cfg__summary-evil'>红 {stats.evilCount}</Text>
        </View>
        <Text
          className={`avalon-cfg__status ${
            stats.isValid ? 'avalon-cfg__status--ok' : 'avalon-cfg__status--err'
          }`}
        >
          {stats.isValid ? '配置就绪' : '人数不匹配'}
        </Text>
      </View>

      {/* Good Faction */}
      <View className='avalon-cfg__group'>
        <Text className='avalon-cfg__group-title avalon-cfg__group-title--good'>
          蓝方阵营 · 亚瑟正义方
        </Text>
        {AVALON_GOOD_ROLES.map(renderRoleRow)}
      </View>

      <View className='vp-divider' />

      {/* Evil Faction */}
      <View className='avalon-cfg__group'>
        <Text className='avalon-cfg__group-title avalon-cfg__group-title--evil'>
          红方阵营 · 莫德雷德邪恶方
        </Text>
        {AVALON_EVIL_ROLES.map(renderRoleRow)}
      </View>

      <View className='vp-divider' />

      {/* Lady of the Lake */}
      <View className='avalon-cfg__lady'>
        <View className='avalon-cfg__lady-info'>
          <Text className='avalon-cfg__lady-title'>湖中仙女扩展</Text>
          <Text className='avalon-cfg__lady-sub'>
            第 2/3/4 轮任务后私密查验阵营（7人+推荐）
          </Text>
        </View>
        <Switch
          checked={config.ladyOfLake}
          color='#D4AF6A'
          onChange={(e) => onChange({ ...config, ladyOfLake: e.detail.value })}
        />
      </View>
    </View>
  )
}
