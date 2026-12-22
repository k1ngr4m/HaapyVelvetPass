import { ScrollView, Text, View } from '@tarojs/components'
import { getGameRuleGuide } from '../core/gameRules'
import { VPHaptics } from '../core/haptics'
import { VPLuxuryCard } from './VPComponents'

export function GameRulesEntryCard({
  gameId,
  gameName,
  className = '',
  onClick
}: {
  gameId?: string
  gameName?: string
  className?: string
  onClick: () => void
}) {
  const guide = getGameRuleGuide(gameId, gameName)
  const displayName = gameName || guide.title

  return (
    <View
      className={`rules-entry-card ${className}`}
      onClick={() => {
        VPHaptics.light()
        onClick()
      }}
    >
      <View className='rules-entry-card__icon'>
        <Text className='rules-entry-card__icon-glyph'>📖</Text>
      </View>
      <View className='rules-entry-card__info'>
        <Text className='rules-entry-card__title'>查看《{displayName}》游戏规则</Text>
        <Text className='rules-entry-card__sub'>阵营职责 · 流程说明 · 胜负条件</Text>
      </View>
      <Text className='rules-entry-card__arrow'>›</Text>
    </View>
  )
}

export function GameRulesModal({
  visible,
  gameId,
  gameName,
  onClose
}: {
  visible: boolean
  gameId?: string
  gameName?: string
  onClose: () => void
}) {
  if (!visible) return null

  const guide = getGameRuleGuide(gameId, gameName)

  return (
    <View className='vp-modal-mask' onClick={onClose}>
      <View
        className='vp-modal-sheet rules-modal-sheet'
        onClick={(e) => e.stopPropagation()}
      >
        <View className='vp-modal-header'>
          <View>
            <Text className='vp-modal-eyebrow'>GAME RULES · 游戏规则</Text>
            <Text className='vp-modal-title'>{guide.title}</Text>
            <Text className='rules-modal__meta'>{guide.metaSummary}</Text>
          </View>
          <View
            className='vp-close-btn'
            onClick={() => {
              VPHaptics.light()
              onClose()
            }}
          >
            <Text>✕</Text>
          </View>
        </View>

        <ScrollView scrollY className='rules-modal__scroll'>
          <View className='rules-modal__body'>
            {/* 玩法简介 */}
            <VPLuxuryCard highlightBorder className='rules-card'>
              <Text className='rules-card__title'>✦ 玩法简介</Text>
              <Text className='rules-card__text'>{guide.overview}</Text>
            </VPLuxuryCard>

            {/* 阵营与角色 */}
            {guide.roles.length > 0 && (
              <VPLuxuryCard className='rules-card'>
                <Text className='rules-card__title'>♟ 阵营与角色</Text>
                <View className='rules-role-list'>
                  {guide.roles.map((role) => (
                    <View
                      key={role.name}
                      className={`rules-role-item ${
                        role.isEvil ? 'rules-role-item--evil' : 'rules-role-item--good'
                      }`}
                    >
                      <View className='rules-role-item__head'>
                        <Text className='rules-role-item__name'>{role.name}</Text>
                        <Text
                          className={`rules-role-item__tag ${
                            role.isEvil
                              ? 'rules-role-item__tag--evil'
                              : 'rules-role-item__tag--good'
                          }`}
                        >
                          {role.factionLabel}
                        </Text>
                      </View>
                      <Text className='rules-role-item__desc'>{role.description}</Text>
                    </View>
                  ))}
                </View>
              </VPLuxuryCard>
            )}

            {/* 对局流程 */}
            <VPLuxuryCard className='rules-card'>
              <Text className='rules-card__title'>☰ 对局流程</Text>
              <View className='rules-flow-list'>
                {guide.flowSteps.map((step, idx) => (
                  <View key={idx} className='rules-flow-item'>
                    <View className='rules-flow-item__num'>
                      <Text>{idx + 1}</Text>
                    </View>
                    <Text className='rules-flow-item__text'>{step}</Text>
                  </View>
                ))}
              </View>
            </VPLuxuryCard>

            {/* 胜负条件 */}
            <VPLuxuryCard className='rules-card'>
              <Text className='rules-card__title'>♛ 胜负条件</Text>
              <View className='rules-win-box rules-win-box--good'>
                <Text className='rules-win-box__title rules-win-box__title--good'>
                  好人 / 蓝方获胜
                </Text>
                {guide.goodWinConditions.map((item, idx) => (
                  <Text key={idx} className='rules-win-box__line'>
                    • {item}
                  </Text>
                ))}
              </View>
              <View className='rules-win-box rules-win-box--evil'>
                <Text className='rules-win-box__title rules-win-box__title--evil'>
                  邪恶 / 红方获胜
                </Text>
                {guide.evilWinConditions.map((item, idx) => (
                  <Text key={idx} className='rules-win-box__line'>
                    • {item}
                  </Text>
                ))}
              </View>
            </VPLuxuryCard>

            {/* 任务人数表（阿瓦隆） */}
            {guide.questTable.length > 0 && (
              <VPLuxuryCard className='rules-card'>
                <Text className='rules-card__title'>▦ 5–10 人各轮任务人数</Text>
                <View className='rules-table'>
                  <View className='rules-table__row rules-table__row--head'>
                    <Text className='rules-table__col-count'>人数</Text>
                    <Text className='rules-table__col-split'>阵营</Text>
                    {[1, 2, 3, 4, 5].map((r) => (
                      <Text key={r} className='rules-table__col-round'>
                        R{r}
                      </Text>
                    ))}
                  </View>
                  {guide.questTable.map((row) => (
                    <View key={row.playerCount} className='rules-table__row'>
                      <Text className='rules-table__col-count is-strong'>{row.playerCount}</Text>
                      <Text className='rules-table__col-split is-muted'>{row.factionSplit}</Text>
                      {row.roundSizes.map((val, idx) => (
                        <Text
                          key={idx}
                          className={`rules-table__col-round ${
                            idx === 3 && row.fourthNeedsTwoFails ? 'is-two-fail' : ''
                          }`}
                        >
                          {val}
                        </Text>
                      ))}
                    </View>
                  ))}
                </View>
              </VPLuxuryCard>
            )}

            {/* 规则提示 */}
            {guide.tips.length > 0 && (
              <VPLuxuryCard className='rules-card'>
                <Text className='rules-card__title'>💡 规则提示</Text>
                <View className='rules-tips'>
                  {guide.tips.map((tip, idx) => (
                    <Text key={idx} className='rules-tips__line'>
                      • {tip}
                    </Text>
                  ))}
                </View>
              </VPLuxuryCard>
            )}
          </View>
        </ScrollView>
      </View>
    </View>
  )
}
