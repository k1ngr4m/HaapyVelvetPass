import { useEffect, useState } from 'react'
import { Text, View } from '@tarojs/components'
import { VPHaptics } from '../core/haptics'
import {
  FoolKillerGameState,
  FoolKillerPlayerStatus,
  PlayerProfile
} from '../core/models'
import { sessionStore } from '../core/sessionStore'
import { useVoiceGod } from '../core/voiceGod'
import {
  VPAvatarView,
  VPLuxuryCard,
  VPPrimaryButton,
  VPSecondaryButton
} from './VPComponents'

function phaseLabel(phase: string): string {
  switch (phase) {
    case 'briefing':
      return '秘密看牌与暗号下发'
    case 'mingle':
      return '自由互动与暗号接头'
    case 'assassination':
      return '秘密暗杀行动'
    case 'night_result':
      return '案情公布'
    case 'discussion':
      return '自由讨论盘逻辑'
    case 'voting':
      return '放逐投票'
    case 'vote_result':
      return '投票结果揭晓'
    case 'game_over':
      return '终局复盘'
    default:
      return phase
  }
}

function elimBadge(reason?: string): string {
  switch (reason) {
    case 'assassinated':
      return '遭暗杀'
    case 'friendly_fire':
      return '被误杀'
    case 'voted_out':
      return '被放逐'
    default:
      return '已出局'
  }
}

export function FoolKillerStageView({
  state,
  profile,
  isHost
}: {
  state: FoolKillerGameState | null
  profile: PlayerProfile
  isHost: boolean
}) {
  const voiceGod = useVoiceGod()
  const [revealSecret, setRevealSecret] = useState(false)
  const [showIdentityModal, setShowIdentityModal] = useState(false)
  const [showHistoryModal, setShowHistoryModal] = useState(false)
  const [selectedKillId, setSelectedKillId] = useState<string | null>(null)
  const [selectedVoteId, setSelectedVoteId] = useState<string | null>(null)
  const [localSuspectId, setLocalSuspectId] = useState<string | null>(null)
  const [nowMs, setNowMs] = useState(() => Date.now())

  useEffect(() => {
    if (state?.voiceCue) {
      voiceGod.handleCue(state.voiceCue)
    }
  }, [state?.voiceCue?.id])

  useEffect(() => {
    setSelectedKillId(null)
    setSelectedVoteId(null)
  }, [state?.phase])

  useEffect(() => {
    const t = setInterval(() => setNowMs(Date.now()), 1000)
    return () => {
      clearInterval(t)
      voiceGod.stopSpeaking()
    }
  }, [])

  if (!state) {
    return (
      <View className='fk-loading'>
        <Text className='fk-loading__text'>正在发牌与生成秘密暗号...</Text>
      </View>
    )
  }

  const playerMap = new Map<string, FoolKillerPlayerStatus>()
  state.players.forEach((p) => playerMap.set(p.id, p))
  const labelOf = (id: string) => {
    const p = playerMap.get(id)
    return p ? `${p.seat}号 ${p.nickname}` : id
  }

  const me = playerMap.get(profile.id)
  const meAlive = Boolean(me?.alive)
  const priv = state.myPrivate
  const isEvil = priv.role.faction === 'evil'
  const isBoss = priv.role.id === 'boss'
  const isKiller = priv.role.id === 'killer'
  const alivePlayers = state.players.filter((p) => p.alive)
  const aliveOthers = alivePlayers.filter((p) => p.id !== profile.id)

  const remainingSec = (() => {
    const total =
      state.phase === 'mingle'
        ? state.config.mingleSeconds
        : state.phase === 'discussion'
        ? state.config.discussSeconds
        : null
    if (total === null) return null
    const elapsed = Math.max(0, Math.floor((nowMs - state.phaseStartedAt) / 1000))
    return Math.max(0, total - elapsed)
  })()

  const renderPlayerGrid = (
    list: FoolKillerPlayerStatus[],
    selectedId: string | null | undefined,
    onSelect: (p: FoolKillerPlayerStatus) => void,
    bountyId?: string
  ) => (
    <View className='fk-player-grid'>
      {list.map((p) => {
        const active = selectedId === p.id
        const isBounty = Boolean(bountyId && bountyId === p.id)
        return (
          <View
            key={p.id}
            className={`fk-player-tile ${active ? 'fk-player-tile--active' : ''} ${
              isBounty ? 'fk-player-tile--bounty' : ''
            }`}
            onClick={() => {
              VPHaptics.light()
              onSelect(p)
            }}
          >
            <VPAvatarView avatarId={p.avatarId} size={32} showGoldRing={active} />
            <View className='fk-player-tile__info'>
              <Text className='fk-player-tile__name'>
                {p.seat}号 {p.nickname}
              </Text>
              {isBounty && <Text className='fk-player-tile__bounty'>老板悬赏</Text>}
            </View>
            {active && <Text className='fk-player-tile__check'>✓</Text>}
          </View>
        )
      })}
    </View>
  )

  const renderSecretCard = (visible: boolean, toggleable: boolean) => (
    <VPLuxuryCard highlightBorder={visible} className='fk-card'>
      <View className='fk-row-between'>
        <Text className='fk-muted'>我的私密身份卡</Text>
        {toggleable && (
          <Text
            className='fk-gold-link'
            onClick={() => {
              VPHaptics.light()
              setRevealSecret((v) => !v)
            }}
          >
            {visible ? '隐藏身份' : '点击查看'}
          </Text>
        )}
      </View>

      {visible ? (
        <View className='fk-secret-body'>
          <Text className={`fk-role-title ${isEvil ? 'fk-text-evil' : 'fk-text-good'}`}>
            {priv.role.name}
          </Text>
          <Text className='fk-role-desc'>{priv.role.description}</Text>

          {priv.secretSignal && (
            <View className='fk-signal-box'>
              <Text className='fk-signal-box__cat'>
                本局秘密接头暗号 ·{' '}
                {priv.secretSignal.category === 'action' ? '肢体暗号' : '口头暗语'}
              </Text>
              <Text className='fk-signal-box__title'>「{priv.secretSignal.title}」</Text>
              <Text className='fk-signal-box__hint'>{priv.secretSignal.hint}</Text>
            </View>
          )}
        </View>
      ) : (
        <View className='fk-secret-locked'>
          <Text className='fk-secret-locked__icon'>🔒</Text>
          <Text className='fk-muted'>已防偷窥隐藏 · 点击右上角查看身份与暗号</Text>
        </View>
      )}
    </VPLuxuryCard>
  )

  const renderRosterCard = () => (
    <VPLuxuryCard className='fk-card'>
      <Text className='fk-section-title'>场上座位状态</Text>
      <View className='fk-player-grid'>
        {state.players.map((p) => (
          <View
            key={p.id}
            className={`fk-roster-tile ${p.alive ? '' : 'fk-roster-tile--dead'}`}
          >
            <VPAvatarView avatarId={p.avatarId} size={30} showGoldRing={p.isHost} />
            <View className='fk-player-tile__info'>
              <Text className='fk-player-tile__name'>
                {p.seat}号 {p.nickname}
              </Text>
              <Text className={p.alive ? 'fk-status-alive' : 'fk-status-dead'}>
                {p.alive ? '存活' : elimBadge(p.elimReason)}
              </Text>
            </View>
          </View>
        ))}
      </View>
    </VPLuxuryCard>
  )

  return (
    <View className='fk-stage'>
      {/* Top Bar */}
      <View className='fk-topbar'>
        <View
          className='fk-pill-btn'
          onClick={() => {
            VPHaptics.light()
            setShowIdentityModal(true)
          }}
        >
          <Text className='fk-pill-btn__text'>◉ 身份/暗号</Text>
        </View>

        <View className='fk-topbar__right'>
          <View
            className='fk-icon-btn'
            onClick={() => {
              VPHaptics.light()
              setShowHistoryModal(true)
            }}
          >
            <Text>◷</Text>
          </View>
          <View
            className='fk-icon-btn'
            onClick={() => {
              VPHaptics.light()
              voiceGod.toggleMute()
            }}
          >
            <Text>{voiceGod.isMuted ? '🔇' : '🔊'}</Text>
          </View>
          <View
            className='fk-icon-btn'
            onClick={() => {
              VPHaptics.light()
              sessionStore.leaveRoom()
            }}
          >
            <Text>✕</Text>
          </View>
        </View>
      </View>

      {/* Round Header */}
      <VPLuxuryCard highlightBorder className='fk-card'>
        <View className='fk-row-between'>
          <View>
            <Text className='fk-eyebrow'>FOOL KILLER · 第 {state.currentRound} 轮</Text>
            <Text className='fk-phase-title'>{phaseLabel(state.phase)}</Text>
          </View>
          <View className='fk-header-right'>
            <Text className='fk-alive-badge'>
              存活 {state.aliveCount} / {state.players.length}
            </Text>
            {remainingSec !== null && (
              <Text className={remainingSec > 0 ? 'fk-muted' : 'fk-text-evil'}>
                {remainingSec > 0 ? `建议剩余 ${remainingSec}s` : '建议时长已到'}
              </Text>
            )}
            {!meAlive && <Text className='fk-text-evil'>你已出局 · 观战中</Text>}
          </View>
        </View>
      </VPLuxuryCard>

      {/* Voice God Banner */}
      <View className='fk-voice-banner'>
        <Text className='fk-voice-banner__text'>
          ✦ {voiceGod.currentLine || state.voiceCue.text}
        </Text>
        <Text
          className='fk-gold-link'
          onClick={() => {
            VPHaptics.light()
            voiceGod.replay(state.voiceCue.sequence || [state.voiceCue.text])
          }}
        >
          重播
        </Text>
      </View>

      {/* 1. Briefing */}
      {state.phase === 'briefing' && (
        <View className='fk-stack'>
          {renderSecretCard(revealSecret, true)}
          <VPLuxuryCard className='fk-card'>
            <View className='fk-row-between'>
              <Text className='fk-muted'>已确认身份人数</Text>
              <Text className='fk-gold-code'>
                {state.briefingReadyIds.length} / {state.players.length}
              </Text>
            </View>
          </VPLuxuryCard>

          {!state.briefingReadyIds.includes(profile.id) ? (
            <VPPrimaryButton
              title='我已记牢身份'
              icon='✓'
              onClick={() => {
                VPHaptics.success()
                sessionStore.sendGameAction('briefing.confirm')
              }}
            />
          ) : (
            <VPSecondaryButton title='已确认 · 等待其他玩家' tint='#3D8B6E' onClick={() => {}} />
          )}

          {isHost && (
            <VPSecondaryButton
              title='房主立即开启第 1 轮互动'
              icon='▶'
              onClick={() => {
                VPHaptics.medium()
                sessionStore.sendGameAction('briefing.finish')
              }}
            />
          )}
        </View>
      )}

      {/* 2. Mingle */}
      {state.phase === 'mingle' && (
        <View className='fk-stack'>
          <VPLuxuryCard className='fk-card'>
            <View className='fk-row-between'>
              <Text className={`fk-section-title ${isEvil ? 'fk-text-evil' : 'fk-text-good'}`}>
                {isEvil ? '秘密接头状态' : '观察提示'}
              </Text>
              <Text
                className='fk-gold-link'
                onClick={() => {
                  VPHaptics.light()
                  setShowIdentityModal(true)
                }}
              >
                偷看暗号/身份
              </Text>
            </View>

            {isEvil ? (
              <View className='fk-stack-sm'>
                {priv.linked && priv.linkedPartnerIds?.length ? (
                  <View className='fk-banner-gold'>
                    <Text className='fk-banner-gold__text'>
                      ✦ 接头成功！已确认队友：
                      {priv.linkedPartnerIds.map(labelOf).join('、')}
                    </Text>
                  </View>
                ) : (
                  <Text className='fk-muted'>
                    尚未认亲：请在线下/语音中自然使出暗号，并在下方选择队友进行双盲接头。
                  </Text>
                )}

                {isKiller && priv.linked && priv.bossMarkedTargetId && (
                  <View className='fk-banner-evil'>
                    <Text className='fk-banner-evil__text'>
                      ◎ 老板悬赏目标：{labelOf(priv.bossMarkedTargetId)}
                    </Text>
                  </View>
                )}
              </View>
            ) : (
              <Text className='fk-muted'>
                留意大家的异常手势与多余台词！下方可本地记录怀疑对象，兼作手机操作掩护。
              </Text>
            )}
          </VPLuxuryCard>

          {meAlive && (isBoss || isKiller) && (
            <VPLuxuryCard className='fk-card'>
              <Text className='fk-section-title'>
                {isBoss ? '秘密接头：选择你认为的杀手' : '秘密接头：选择你认为的老板'}
              </Text>
              <Text className='fk-muted'>双向选对即立刻认亲，可随时更改</Text>
              {renderPlayerGrid(aliveOthers, priv.myLinkGuess, (p) => {
                sessionStore.sendGameAction('mingle.link', { targetId: p.id })
              })}
            </VPLuxuryCard>
          )}

          {meAlive && isBoss && (
            <VPLuxuryCard className='fk-card'>
              <Text className='fk-section-title fk-text-evil'>
                老板悬赏：秘密指定本轮暗杀目标
              </Text>
              <Text className='fk-muted'>仅已接头成功的杀手能看到你的悬赏标记</Text>
              {renderPlayerGrid(aliveOthers, priv.bossMarkedTargetId, (p) => {
                const nextId = priv.bossMarkedTargetId === p.id ? '' : p.id
                sessionStore.sendGameAction('mingle.mark_target', { targetId: nextId })
              })}
            </VPLuxuryCard>
          )}

          {meAlive && !isEvil && (
            <VPLuxuryCard className='fk-card'>
              <Text className='fk-section-title'>侦探笔记：标记最可疑的玩家</Text>
              <Text className='fk-muted'>仅本地记录，防止通过低头操作手机暴露身份</Text>
              {renderPlayerGrid(aliveOthers, localSuspectId, (p) => {
                setLocalSuspectId((prev) => (prev === p.id ? null : p.id))
              })}
            </VPLuxuryCard>
          )}

          {isHost ? (
            <VPPrimaryButton
              title='结束互动 · 进入秘密暗杀'
              icon='☾'
              onClick={() => {
                VPHaptics.medium()
                sessionStore.sendGameAction('mingle.finish')
              }}
            />
          ) : (
            <Text className='fk-wait-tip'>等待房主结束自由互动阶段...</Text>
          )}
        </View>
      )}

      {/* 3. Assassination */}
      {state.phase === 'assassination' && (
        <View className='fk-stack'>
          <VPLuxuryCard className='fk-card'>
            <View className='fk-row-between'>
              <Text className='fk-muted'>已完成秘密操作人数</Text>
              <Text className='fk-text-evil fk-gold-code'>
                {state.nightSubmittedIds.length} / {state.aliveCount}
              </Text>
            </View>
          </VPLuxuryCard>

          {!meAlive ? (
            <VPLuxuryCard className='fk-card'>
              <Text className='fk-muted'>你已出局，请保持安静观看本轮暗杀结果。</Text>
            </VPLuxuryCard>
          ) : priv.hasSubmitted ? (
            <VPLuxuryCard highlightBorder className='fk-card'>
              <View className='fk-center-box'>
                <Text className='fk-center-box__icon'>✓</Text>
                <Text className='fk-section-title'>操作已锁定，请保持自然等待他人完成...</Text>
              </View>
            </VPLuxuryCard>
          ) : isKiller ? (
            <VPLuxuryCard highlightBorder className='fk-card'>
              <Text className='fk-section-title fk-text-evil'>选择你的暗杀目标</Text>
              {priv.linked && priv.bossMarkedTargetId ? (
                <Text className='fk-gold-hint'>
                  老板悬赏目标：{labelOf(priv.bossMarkedTargetId)}（已高亮提示）
                </Text>
              ) : (
                <Text className='fk-text-evil'>
                  警告：你尚未与老板认亲！盲杀若误中老板，好人将直接获胜！
                </Text>
              )}

              {renderPlayerGrid(
                aliveOthers,
                selectedKillId,
                (p) => setSelectedKillId(p.id),
                priv.linked ? priv.bossMarkedTargetId : undefined
              )}

              <View className='fk-stack-sm'>
                <VPPrimaryButton
                  title={
                    selectedKillId
                      ? `确认暗杀 ${labelOf(selectedKillId)}`
                      : '请先选择暗杀目标'
                  }
                  disabled={!selectedKillId}
                  onClick={() => {
                    if (!selectedKillId) return
                    VPHaptics.medium()
                    sessionStore.sendGameAction('assassination.act', {
                      targetId: selectedKillId
                    })
                  }}
                />
                <VPSecondaryButton
                  title='太危险了，本轮选择空刀（放弃）'
                  tint='#9B968B'
                  onClick={() => {
                    VPHaptics.light()
                    sessionStore.sendGameAction('assassination.act', { targetId: '' })
                  }}
                />
              </View>
            </VPLuxuryCard>
          ) : (
            <VPLuxuryCard className='fk-card'>
              <View className='fk-center-box'>
                <Text className='fk-section-title'>暗杀进行中 · 掩护确认</Text>
                <Text className='fk-muted'>
                  为了防止线下通过点击手机暴露杀手身份，请点击下方按钮完成掩护操作。
                </Text>
                <VPPrimaryButton
                  title='完成掩护确认'
                  icon='✓'
                  onClick={() => {
                    VPHaptics.medium()
                    sessionStore.sendGameAction('assassination.cover')
                  }}
                />
              </View>
            </VPLuxuryCard>
          )}

          {isHost && (
            <VPSecondaryButton
              title='房主强制结算本轮暗杀'
              tint='#9B968B'
              onClick={() => {
                VPHaptics.warning()
                sessionStore.sendGameAction('assassination.force_resolve')
              }}
            />
          )}
        </View>
      )}

      {/* 4. Night Result */}
      {state.phase === 'night_result' && (
        <View className='fk-stack'>
          <VPLuxuryCard highlightBorder className='fk-card'>
            <View className='fk-center-box'>
              <Text className='fk-phase-title'>
                {state.lastNightOutcome?.summary || '天亮了'}
              </Text>
              <Text className='fk-muted'>出局玩家真实身份将在终局时统一揭晓。</Text>
            </View>
          </VPLuxuryCard>
          {renderRosterCard()}
          {isHost ? (
            <VPPrimaryButton
              title='进入自由讨论'
              onClick={() => {
                VPHaptics.medium()
                sessionStore.sendGameAction('result.continue')
              }}
            />
          ) : (
            <Text className='fk-wait-tip'>等待房主开启自由讨论...</Text>
          )}
        </View>
      )}

      {/* 5. Discussion */}
      {state.phase === 'discussion' && (
        <View className='fk-stack'>
          <VPLuxuryCard className='fk-card'>
            <Text className='fk-section-title'>线下 / 语音自由盘逻辑</Text>
            <Text className='fk-muted'>
              回忆刚才谁在做奇怪动作、谁频繁低头偷看、谁和谁眼神对上了！讨论结束后由房主发起投票放逐。
            </Text>
          </VPLuxuryCard>
          {renderRosterCard()}
          {isHost ? (
            <VPPrimaryButton
              title='结束讨论 · 发起放逐投票'
              onClick={() => {
                VPHaptics.medium()
                sessionStore.sendGameAction('discussion.start_vote')
              }}
            />
          ) : (
            <Text className='fk-wait-tip'>等待房主发起放逐投票...</Text>
          )}
        </View>
      )}

      {/* 6. Voting */}
      {state.phase === 'voting' && (
        <View className='fk-stack'>
          <VPLuxuryCard className='fk-card'>
            <View className='fk-row-between'>
              <Text className='fk-muted'>已投票人数</Text>
              <Text className='fk-gold-code'>
                {state.votedPlayerIds.length} / {state.aliveCount}
              </Text>
            </View>
          </VPLuxuryCard>

          {!meAlive ? (
            <VPLuxuryCard className='fk-card'>
              <Text className='fk-muted'>你已出局，无法参与本轮投票。</Text>
            </VPLuxuryCard>
          ) : priv.hasVoted ? (
            <VPLuxuryCard highlightBorder className='fk-card'>
              <View className='fk-center-box'>
                <Text className='fk-section-title'>
                  {priv.myVoteTarget
                    ? `你投票放逐：${labelOf(priv.myVoteTarget)}`
                    : '你选择了弃票'}
                </Text>
                <Text className='fk-muted'>等待其他存活玩家完成投票...</Text>
              </View>
            </VPLuxuryCard>
          ) : (
            <VPLuxuryCard highlightBorder className='fk-card'>
              <Text className='fk-section-title'>选择你要放逐的玩家（平票无人出局）</Text>
              {renderPlayerGrid(alivePlayers, selectedVoteId, (p) => setSelectedVoteId(p.id))}
              <View className='fk-stack-sm'>
                <VPPrimaryButton
                  title={
                    selectedVoteId
                      ? `确认投票给 ${labelOf(selectedVoteId)}`
                      : '请先选择投票对象'
                  }
                  disabled={!selectedVoteId}
                  onClick={() => {
                    if (!selectedVoteId) return
                    VPHaptics.medium()
                    sessionStore.sendGameAction('vote.submit', { targetId: selectedVoteId })
                  }}
                />
                <VPSecondaryButton
                  title='本轮弃票'
                  tint='#9B968B'
                  onClick={() => {
                    VPHaptics.light()
                    sessionStore.sendGameAction('vote.submit', { targetId: '' })
                  }}
                />
              </View>
            </VPLuxuryCard>
          )}
        </View>
      )}

      {/* 7. Vote Result */}
      {state.phase === 'vote_result' && (
        <View className='fk-stack'>
          <VPLuxuryCard highlightBorder className='fk-card'>
            <View className='fk-center-box'>
              <Text className='fk-phase-title'>
                {state.lastVoteOutcome?.summary || '投票已结束'}
              </Text>
            </View>
          </VPLuxuryCard>

          {state.lastVoteOutcome && (
            <VPLuxuryCard className='fk-card'>
              <Text className='fk-section-title'>本轮票型明细</Text>
              {state.lastVoteOutcome.records.map((rec) => (
                <View key={rec.voterId} className='fk-vote-row'>
                  <Text className='fk-vote-row__voter'>{labelOf(rec.voterId)}</Text>
                  <Text className='fk-muted'>→</Text>
                  <Text className='fk-vote-row__target'>
                    {rec.targetId ? labelOf(rec.targetId) : '弃票'}
                  </Text>
                </View>
              ))}
            </VPLuxuryCard>
          )}

          {isHost ? (
            <VPPrimaryButton
              title={`进入第 ${state.currentRound + 1} 轮互动`}
              onClick={() => {
                VPHaptics.medium()
                sessionStore.sendGameAction('vote.continue')
              }}
            />
          ) : (
            <Text className='fk-wait-tip'>等待房主开启下一轮...</Text>
          )}
        </View>
      )}

      {/* 8. Game Over */}
      {state.phase === 'game_over' && (
        <View className='fk-stack'>
          <VPLuxuryCard highlightBorder className='fk-card'>
            <View className='fk-center-box'>
              <Text
                className={`fk-gameover-title ${
                  state.winner === 'good' ? 'fk-text-good' : 'fk-text-evil'
                }`}
              >
                {state.friendlyFireEnd
                  ? '惊天乌龙 · 好人躺赢！'
                  : state.winner === 'good'
                  ? '好人阵营获胜！'
                  : '杀手阵营获胜！'}
              </Text>
              <Text className='fk-muted'>{state.winReason}</Text>

              {state.revealedSignal && (
                <View className='fk-signal-box'>
                  <Text className='fk-signal-box__cat'>本局秘密接头暗号</Text>
                  <Text className='fk-signal-box__title'>
                    「{state.revealedSignal.title}」
                  </Text>
                </View>
              )}
            </View>
          </VPLuxuryCard>

          {state.revealedRoles && (
            <VPLuxuryCard className='fk-card'>
              <Text className='fk-section-title'>全员身份揭晓</Text>
              {state.revealedRoles.map((item) => {
                const p = playerMap.get(item.playerId)
                const evil = item.role.faction === 'evil'
                return (
                  <View key={item.playerId} className='fk-reveal-row'>
                    <VPAvatarView
                      avatarId={p?.avatarId || 'crown'}
                      size={32}
                      showGoldRing={item.role.id === 'boss'}
                    />
                    <View className='fk-player-tile__info'>
                      <Text className='fk-player-tile__name'>{labelOf(item.playerId)}</Text>
                      {p && !p.alive && (
                        <Text className='fk-muted'>{elimBadge(p.elimReason)}</Text>
                      )}
                    </View>
                    {item.linked && <Text className='fk-linked-tag'>已接头</Text>}
                    <Text
                      className={`fk-role-badge ${
                        evil ? 'fk-role-badge--evil' : 'fk-role-badge--good'
                      }`}
                    >
                      {item.role.name}
                    </Text>
                  </View>
                )
              })}
            </VPLuxuryCard>
          )}

          {isHost && (
            <VPPrimaryButton
              title='返回房间 · 再来一局'
              icon='↺'
              onClick={() => {
                VPHaptics.medium()
                sessionStore.returnToLobby()
              }}
            />
          )}
        </View>
      )}

      {/* Identity Sheet Modal */}
      {showIdentityModal && (
        <View className='vp-modal-mask' onClick={() => setShowIdentityModal(false)}>
          <View className='vp-modal-sheet' onClick={(e) => e.stopPropagation()}>
            <View className='vp-modal-header'>
              <View>
                <Text className='vp-modal-eyebrow'>SECRET DOSSIER</Text>
                <Text className='vp-modal-title'>我的秘密身份与暗号</Text>
              </View>
              <View className='vp-close-btn' onClick={() => setShowIdentityModal(false)}>
                <Text>✕</Text>
              </View>
            </View>
            {renderSecretCard(true, false)}
          </View>
        </View>
      )}

      {/* History Modal */}
      {showHistoryModal && (
        <View className='vp-modal-mask' onClick={() => setShowHistoryModal(false)}>
          <View className='vp-modal-sheet' onClick={(e) => e.stopPropagation()}>
            <View className='vp-modal-header'>
              <View>
                <Text className='vp-modal-eyebrow'>TIMELINE</Text>
                <Text className='vp-modal-title'>对局时间轴</Text>
              </View>
              <View className='vp-close-btn' onClick={() => setShowHistoryModal(false)}>
                <Text>✕</Text>
              </View>
            </View>
            <View className='fk-history-list'>
              {[...state.historyLog].reverse().map((line, idx) => (
                <Text key={idx} className='fk-history-line'>
                  • {line}
                </Text>
              ))}
            </View>
          </View>
        </View>
      )}
    </View>
  )
}
