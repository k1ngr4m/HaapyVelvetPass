import { useEffect, useState } from 'react'
import Taro from '@tarojs/taro'
import { Text, View } from '@tarojs/components'
import { VPHaptics } from '../core/haptics'
import {
  FoolKillerGameState,
  FoolKillerPlayerStatus,
  PlayerProfile
} from '../core/models'
import { sessionStore } from '../core/sessionStore'
import { useVoiceGod } from '../core/voiceGod'
import { GameRulesEntryCard, GameRulesModal } from './GameRulesModal'
import {
  VPAvatarView,
  VPLuxuryCard,
  VPPrimaryButton,
  VPSecondaryButton
} from './VPComponents'

function phaseLabel(phase: string): string {
  switch (phase) {
    case 'briefing':
      return '查看身份与接头动作'
    case 'mission':
      return '接头与暗杀任务'
    case 'boss_pick':
      return '天黑 · 老板指定下一目标'
    case 'voting':
      return '最终投票抓老板'
    case 'game_over':
      return '终局复盘'
    default:
      return phase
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
  const voiceGod = useVoiceGod(state?.roomCode)
  const [revealSecret, setRevealSecret] = useState(false)
  const [showIdentityModal, setShowIdentityModal] = useState(false)
  const [showHistoryModal, setShowHistoryModal] = useState(false)
  const [showRulesModal, setShowRulesModal] = useState(false)
  const [selectedMissionId, setSelectedMissionId] = useState<string | null>(null)
  const [selectedBossPickId, setSelectedBossPickId] = useState<string | null>(null)
  const [selectedVoteId, setSelectedVoteId] = useState<string | null>(null)
  const [localSuspectId, setLocalSuspectId] = useState<string | null>(null)
  const [copiedRoomCode, setCopiedRoomCode] = useState(false)
  const [nowMs, setNowMs] = useState(() => Date.now())
  const [clockOffsetMs, setClockOffsetMs] = useState(0)

  useEffect(() => {
    if (typeof state?.serverNow === 'number') {
      const localNow = Date.now()
      setNowMs(localNow)
      setClockOffsetMs(state.serverNow - localNow)
    }
  }, [state?.serverNow])

  useEffect(() => {
    if (state?.voiceCue) {
      voiceGod.handleCue(state.voiceCue)
    }
  }, [state?.voiceCue?.id, state?.voiceCue?.text])

  useEffect(() => {
    setSelectedMissionId(null)
    setSelectedBossPickId(null)
    setSelectedVoteId(null)
    if (state?.phase === 'briefing') {
      setRevealSecret(false)
      setLocalSuspectId(null)
    }
  }, [state?.phase, state?.phaseStartedAt])

  useEffect(() => {
    const t = setInterval(() => setNowMs(Date.now()), 500)
    return () => {
      clearInterval(t)
      voiceGod.stopSpeaking()
    }
  }, [])

  if (!state) {
    return (
      <View className='fk-loading'>
        <Text className='fk-loading__text'>正在发牌与生成接头动作...</Text>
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
  const deadPlayers = state.players.filter((p) => !p.alive)

  const adjustedNowMs = nowMs + clockOffsetMs
  const lockRemainMs = Math.max(0, (state.briefingUnlockAt || 0) - adjustedNowMs)
  const lockRemainSec = Math.ceil(lockRemainMs / 1000)
  const isBriefingLocked = lockRemainMs > 0
  const isWakingUp = Boolean(state.wakeUpAt && state.wakeUpAt > adjustedNowMs)
  const bossSelectableSet = new Set(
    priv.selectableTargetIds ?? aliveOthers.map((p) => p.id)
  )

  const handleConfirmReturnLobby = () => {
    Taro.showModal({
      title: '结束当前对局并返回大厅？',
      content: '所有玩家都将回到房间等待界面，当前对局进度不会保留。',
      confirmText: '返回大厅',
      confirmColor: '#C85A53',
      success: (res) => {
        if (res.confirm) {
          VPHaptics.warning()
          sessionStore.returnToLobby()
        }
      }
    })
  }

  const handleConfirmLeaveRoom = () => {
    Taro.showModal({
      title: '离开当前房间？',
      content: '离开后将断开与本局房间的连接，你仍可通过房间码重新加入。',
      confirmText: '离开房间',
      confirmColor: '#C85A53',
      success: (res) => {
        if (res.confirm) {
          VPHaptics.light()
          sessionStore.leaveRoom()
        }
      }
    })
  }

  const handleConfirmForceFinishVote = () => {
    Taro.showModal({
      title: '强制结束投票？',
      content: '尚未投票的存活玩家将自动计为弃票，并立即揭晓最终结果。',
      confirmText: '强制结算',
      confirmColor: '#C85A53',
      success: (res) => {
        if (res.confirm) {
          VPHaptics.warning()
          sessionStore.sendGameAction('vote.force_finish')
        }
      }
    })
  }

  const handleConfirmShoot = (target: FoolKillerPlayerStatus) => {
    Taro.showModal({
      title: '确认开枪击杀？',
      content: `确认向 ${target.seat}号 ${target.nickname} 开枪吗？杀错将浪费 1 发子弹且好人不出局；误杀老板将直接判好人获胜！`,
      confirmText: '确认开枪',
      confirmColor: '#C85A53',
      success: (res) => {
        if (res.confirm) {
          VPHaptics.warning()
          sessionStore.sendGameAction('mission.shoot', { targetId: target.id })
          setSelectedMissionId(null)
        }
      }
    })
  }

  const handleConfirmVote = () => {
    if (selectedVoteId === null) return
    const content =
      selectedVoteId === ''
        ? '确认本轮「弃票」吗？若最终未能投出老板，坏人阵营将获胜！'
        : `确认投票放逐「${labelOf(selectedVoteId)}」吗？投出老板即好人获胜，投错或平票则坏人获胜！`
    Taro.showModal({
      title: '确认提交最终投票？',
      content,
      confirmText: '确认投票',
      confirmColor: '#D4AF6A',
      success: (res) => {
        if (res.confirm) {
          VPHaptics.medium()
          sessionStore.sendGameAction('vote.submit', { targetId: selectedVoteId })
        }
      }
    })
  }

  const renderPlayerGrid = (
    list: FoolKillerPlayerStatus[],
    selectedId: string | null | undefined,
    onSelect: (p: FoolKillerPlayerStatus) => void,
    highlightTargetId?: string,
    selectableIds?: Set<string>,
    highlightLabel = '本轮目标'
  ) => (
    <View className='fk-player-grid'>
      {list.map((p) => {
        const isSelectable = selectableIds ? selectableIds.has(p.id) : true
        const active = isSelectable && selectedId === p.id
        const isTargetHint = Boolean(isSelectable && highlightTargetId && highlightTargetId === p.id)
        const isExplicitHighlight = Boolean(selectableIds && isSelectable)
        return (
          <View
            key={p.id}
            className={`fk-player-tile ${active ? 'fk-player-tile--active' : ''} ${
              isTargetHint ? 'fk-player-tile--bounty' : ''
            } ${isExplicitHighlight ? 'fk-player-tile--selectable' : ''} ${
              !isSelectable ? 'fk-player-tile--disabled' : ''
            }`}
            onClick={() => {
              if (!isSelectable) return
              VPHaptics.light()
              onSelect(p)
            }}
          >
            <VPAvatarView avatarId={p.avatarId} size={32} showGoldRing={active} />
            <View className='fk-player-tile__info'>
              <Text className='fk-player-tile__name'>
                {p.seat}号 {p.nickname}
              </Text>
              {isTargetHint && <Text className='fk-player-tile__bounty'>{highlightLabel}</Text>}
            </View>
          </View>
        )
      })}
    </View>
  )

  const renderRoleCard = () => (
    <View className='fk-role-card'>
      <View className='fk-role-card__top'>
        <Text className={`fk-role-card__name ${isEvil ? 'fk-text--evil' : 'fk-text--good'}`}>
          {priv.role.name}
        </Text>
        <Text className={`fk-pill ${isEvil ? 'fk-pill--evil' : 'fk-pill--good'}`}>
          {isEvil ? '杀手阵营' : '好人阵营'}
        </Text>
      </View>
      <Text className='fk-role-card__desc'>{priv.role.description}</Text>

      {priv.secretSignal && (
        <View className='fk-signal-box'>
          <Text className='fk-signal-box__tag'>✦ 本局接头动作（仅老板与杀手可见）</Text>
          <Text className='fk-signal-box__title'>「{priv.secretSignal.title}」</Text>
          <Text className='fk-signal-box__hint'>{priv.secretSignal.hint}</Text>
        </View>
      )}

      {isBoss && priv.currentTargetId && (
        <View className='fk-signal-box' style={{ marginTop: '10px', borderColor: 'rgba(200,90,83,0.45)' }}>
          <Text className='fk-signal-box__tag fk-text--evil'>🎯 当前需要击杀的目标（仅老板可见）</Text>
          <Text className='fk-signal-box__title fk-text--evil'>{labelOf(priv.currentTargetId)}</Text>
        </View>
      )}
    </View>
  )

  return (
    <View className='fk-stage'>
      {/* 顶部操作栏 */}
      <View className='fk-topbar'>
        <View
          className='fk-topbar__pill'
          onClick={() => {
            VPHaptics.light()
            setShowIdentityModal(true)
          }}
        >
          <Text className='fk-topbar__pill-text'>👁 {isBoss ? '身份/目标' : '身份/暗号'}</Text>
        </View>
        <View
          className={`stage-room-code ${copiedRoomCode ? 'stage-room-code--copied' : ''}`}
          onClick={() => {
            Taro.setClipboardData({ data: state.roomCode })
            VPHaptics.success()
            setCopiedRoomCode(true)
            setTimeout(() => setCopiedRoomCode(false), 1500)
          }}
        >
          <Text className='stage-room-code__text'>
            {copiedRoomCode ? '✓ 已复制' : state.roomCode}
          </Text>
        </View>
        <View className='fk-topbar__actions'>
          <View
            className='fk-icon-btn'
            onClick={() => {
              VPHaptics.light()
              setShowHistoryModal(true)
            }}
          >
            <Text className='fk-icon-btn__text'>📜</Text>
          </View>
          <View
            className='fk-icon-btn'
            onClick={() => {
              VPHaptics.light()
              voiceGod.toggleMute()
            }}
          >
            <Text className='fk-icon-btn__text'>{voiceGod.isMuted ? '🔇' : '🔊'}</Text>
          </View>
          {isHost && (
            <View
              className='fk-icon-btn'
              onClick={() => {
                VPHaptics.light()
                handleConfirmReturnLobby()
              }}
            >
              <Text className='fk-icon-btn__text'>↩</Text>
            </View>
          )}
          <View
            className='fk-icon-btn'
            onClick={() => {
              VPHaptics.light()
              handleConfirmLeaveRoom()
            }}
          >
            <Text className='fk-icon-btn__text'>🚪</Text>
          </View>
        </View>
      </View>

      {/* 轮次、子弹与击杀进度头部 */}
      <VPLuxuryCard className='fk-card'>
        <View className='fk-header-row'>
          <View>
            <Text className='fk-header-row__sub'>笨蛋杀手 · 第 {state.currentRound} 轮</Text>
            <Text className='fk-header-row__title'>{phaseLabel(state.phase)}</Text>
          </View>
          <View style={{ textAlign: 'right' }}>
            <Text className='fk-header-row__stat'>
              击杀 {state.successfulKills}/{state.targetKills}
            </Text>
            <Text className='fk-muted' style={{ display: 'block', fontSize: '11px' }}>
              存活 {state.aliveCount}/{state.players.length} · 余弹 {state.bulletsLeft}/{state.totalBullets}
            </Text>
          </View>
        </View>

        {deadPlayers.length > 0 && (
          <View style={{ marginTop: '8px' }}>
            <Text className='fk-muted' style={{ fontSize: '12px' }}>
              🔇 已出局禁言：{deadPlayers.map((p) => `${p.seat}号 ${p.nickname}`).join('、')}
            </Text>
          </View>
        )}
      </VPLuxuryCard>

      {/* 语音上帝播报条 */}
      <View className='fk-voice-banner'>
        <Text className='fk-voice-banner__icon'>{voiceGod.isSpeaking ? '🎙' : '💬'}</Text>
        <Text className='fk-voice-banner__text'>
          {voiceGod.activeCueId === state.voiceCue.id && voiceGod.isSpeaking && voiceGod.currentLine
            ? voiceGod.currentLine
            : state.voiceCue.text}
        </Text>
        <View
          className='fk-voice-banner__replay'
          onClick={() => {
            VPHaptics.light()
            const seq = state.voiceCue.sequence?.length
              ? state.voiceCue.sequence
              : [state.voiceCue.text]
            voiceGod.replay(seq, state.voiceCue.id)
          }}
        >
          <Text className='fk-voice-banner__replay-text'>重播</Text>
        </View>
      </View>

      {/* 阶段 1：发身份与 5 秒强制确认 */}
      {state.phase === 'briefing' && (
        <View className='fk-section'>
          <VPLuxuryCard className='fk-card' highlightBorder={revealSecret}>
            <View className='fk-row-between'>
              <Text className='fk-card__title'>你的秘密身份</Text>
              <Text
                className='fk-link'
                onClick={() => {
                  VPHaptics.light()
                  setRevealSecret((v) => !v)
                }}
              >
                {revealSecret ? '隐藏身份' : '点击查看'}
              </Text>
            </View>
            {revealSecret ? (
              renderRoleCard()
            ) : (
              <View
                className='fk-cover-box'
                onClick={() => {
                  VPHaptics.medium()
                  setRevealSecret(true)
                }}
              >
                <Text className='fk-cover-box__icon'>🎭</Text>
                <Text className='fk-cover-box__text'>确认周围无人窥屏后，点击翻转查看身份</Text>
                <Text className='fk-muted' style={{ fontSize: '11px', marginTop: '4px' }}>
                  全员强制查看 5 秒，倒计时结束后方可点击确认
                </Text>
              </View>
            )}
          </VPLuxuryCard>

          <VPLuxuryCard className='fk-card'>
            <View className='fk-row-between'>
              <Text className='fk-muted'>已确认玩家</Text>
              <Text className='fk-gold-num'>
                {state.briefingReadyIds.length} / {state.players.length}
              </Text>
            </View>
          </VPLuxuryCard>

          {!state.briefingReadyIds.includes(profile.id) ? (
            <VPPrimaryButton
              title={isBriefingLocked ? `请仔细查看身份（${lockRemainSec}s）` : '我已确认'}
              icon={isBriefingLocked ? '🔒' : '✓'}
              disabled={isBriefingLocked}
              onClick={() => {
                VPHaptics.medium()
                setRevealSecret(false)
                sessionStore.sendGameAction('briefing.confirm')
              }}
            />
          ) : (
            <Text className='fk-center-hint'>你已确认身份，等待其他玩家确认...</Text>
          )}

          {isHost && !isBriefingLocked && state.briefingReadyIds.length < state.players.length && (
            <VPSecondaryButton
              title='房主：全员就绪，强制开始任务'
              onClick={() => {
                VPHaptics.light()
                sessionStore.sendGameAction('briefing.finish')
              }}
            />
          )}
        </View>
      )}

      {/* 阶段 2：接头与暗杀合一 */}
      {state.phase === 'mission' && (
        <View className='fk-section'>
          {isWakingUp ? (
            <VPLuxuryCard className='fk-card' highlightBorder>
              <View className='fk-cover-box'>
                <Text className='fk-cover-box__icon'>🌅</Text>
                <Text className='fk-card__title'>老板已确认目标，请准备睁眼...</Text>
                <Text className='fk-muted'>天亮即将继续任务</Text>
              </View>
            </VPLuxuryCard>
          ) : (
            <>
              {state.lastShotOutcome && (
                <VPLuxuryCard className='fk-card'>
                  <Text className='fk-muted'>上一枪：{state.lastShotOutcome.summary}</Text>
                </VPLuxuryCard>
              )}

              {!meAlive && (
                <VPLuxuryCard className='fk-card'>
                  <Text className='fk-card__title fk-text--evil'>🔇 你已被暗杀出局</Text>
                  <Text className='fk-muted'>本局请保持闭嘴不要发言，且无法参与最终投票。</Text>
                </VPLuxuryCard>
              )}

              {isBoss && priv.currentTargetId && (
                <VPLuxuryCard className='fk-card' highlightBorder>
                  <View className='fk-row-between'>
                    <View>
                      <Text className='fk-muted' style={{ fontSize: '11px' }}>
                        本轮指定击杀目标（仅老板可见）
                      </Text>
                      <Text className='fk-card__title fk-text--evil'>
                        🎯 {labelOf(priv.currentTargetId)}
                      </Text>
                    </View>
                    <Text
                      className='fk-link'
                      onClick={() => {
                        VPHaptics.light()
                        setShowIdentityModal(true)
                      }}
                    >
                      看暗号
                    </Text>
                  </View>
                </VPLuxuryCard>
              )}

              {meAlive && (
                <VPLuxuryCard className='fk-card'>
                  {isKiller ? (
                    <>
                      <Text className='fk-card__title fk-text--evil'>
                        🎯 寻找老板并执行暗杀（余 {state.bulletsLeft} 发子弹）
                      </Text>
                      <Text className='fk-muted'>
                        在自由交流中默默认出老板，点选目标玩家开枪。杀错浪费 1 发子弹；误杀老板直接判负！
                      </Text>
                    </>
                  ) : (
                    <>
                      <Text className='fk-card__title'>🕵️ 自由交流与本地怀疑笔记（防偷窥）</Text>
                      <Text className='fk-muted'>
                        {isBoss
                          ? '请用接头动作暗中引导杀手击杀目标。下方列表可做本地标记掩护手势。'
                          : '观察谁在做奇怪的接头动作！下方列表可点击做本地怀疑标记（仅自己可见）。'}
                      </Text>
                    </>
                  )}

                  {renderPlayerGrid(
                    aliveOthers,
                    isKiller ? selectedMissionId : localSuspectId,
                    (p) => {
                      if (isKiller) {
                        setSelectedMissionId((prev) => (prev === p.id ? null : p.id))
                      } else {
                        setLocalSuspectId((prev) => (prev === p.id ? null : p.id))
                      }
                    },
                    isBoss ? priv.currentTargetId : undefined
                  )}

                  {isKiller ? (
                    <VPPrimaryButton
                      title={
                        selectedMissionId
                          ? `开枪击杀 ${labelOf(selectedMissionId)}`
                          : '请先选择击杀目标'
                      }
                      icon='🎯'
                      disabled={!selectedMissionId || state.bulletsLeft <= 0}
                      onClick={() => {
                        const target = aliveOthers.find((p) => p.id === selectedMissionId)
                        if (target) handleConfirmShoot(target)
                      }}
                    />
                  ) : (
                    <VPSecondaryButton
                      title={
                        localSuspectId
                          ? `已本地标记怀疑：${labelOf(localSuspectId)}`
                          : '点击上方玩家可做本地怀疑标记'
                      }
                      onClick={() => {
                        VPHaptics.light()
                        if (localSuspectId) setLocalSuspectId(null)
                      }}
                    />
                  )}
                </VPLuxuryCard>
              )}
            </>
          )}
        </View>
      )}

      {/* 阶段 3：天黑请闭眼 · 老板指定下一个目标 */}
      {state.phase === 'boss_pick' && (
        <View className='fk-section'>
          {state.lastShotOutcome && (
            <VPLuxuryCard className='fk-card'>
              <Text className='fk-muted'>{state.lastShotOutcome.summary}</Text>
            </VPLuxuryCard>
          )}

          {isBoss ? (
            <VPLuxuryCard className='fk-card' highlightBorder>
              <Text className='fk-card__title fk-text--evil'>🌙 天黑 · 请老板指定下一个目标</Text>
              {renderPlayerGrid(
                state.players,
                selectedBossPickId,
                (p) => setSelectedBossPickId(p.id),
                priv.currentTargetId,
                bossSelectableSet,
                '上轮目标'
              )}
              <VPPrimaryButton
                title={
                  selectedBossPickId && bossSelectableSet.has(selectedBossPickId)
                    ? `确认下一目标：${labelOf(selectedBossPickId)}`
                    : '请选择下一个目标'
                }
                icon='✓'
                disabled={!selectedBossPickId || !bossSelectableSet.has(selectedBossPickId)}
                onClick={() => {
                  if (!selectedBossPickId || !bossSelectableSet.has(selectedBossPickId)) return
                  VPHaptics.warning()
                  sessionStore.sendGameAction('boss.select_target', {
                    targetId: selectedBossPickId
                  })
                }}
              />
            </VPLuxuryCard>
          ) : (
            <VPLuxuryCard className='fk-card'>
              <View className='fk-cover-box'>
                <Text className='fk-cover-box__icon'>🌙</Text>
                <Text className='fk-card__title'>天黑请闭眼</Text>
                <Text className='fk-muted'>
                  请老板睁眼在手机上指定下一个击杀目标，其他玩家请保持闭眼等待播报...
                </Text>
              </View>
            </VPLuxuryCard>
          )}
        </View>
      )}

      {/* 阶段 4：最终投票（仅存活玩家可投 + 二次确认） */}
      {state.phase === 'voting' && (
        <View className='fk-section'>
          <VPLuxuryCard className='fk-card'>
            <View className='fk-row-between'>
              <View>
                <Text className='fk-card__title'>🗳️ 最终投票 · 找出幕后老板</Text>
                <Text className='fk-muted'>
                  仅存活玩家可投票；投出老板好人胜，投错或平票坏人胜！
                </Text>
              </View>
              <Text className='fk-gold-num'>
                {state.votedPlayerIds.length}/{alivePlayers.length}
              </Text>
            </View>
          </VPLuxuryCard>

          {!priv.canVote ? (
            <VPLuxuryCard className='fk-card'>
              <View className='fk-cover-box'>
                <Text className='fk-cover-box__icon'>🔇</Text>
                <Text className='fk-card__title'>你已出局禁言，无法参与最终投票</Text>
                <Text className='fk-muted'>
                  请保持安静，等待存活玩家完成投票（{state.votedPlayerIds.length}/{alivePlayers.length}）
                </Text>
              </View>
            </VPLuxuryCard>
          ) : priv.hasVoted ? (
            <VPLuxuryCard className='fk-card'>
              <Text className='fk-card__title'>✅ 你已完成投票</Text>
              <Text className='fk-muted'>
                你的选择：{priv.myVoteTarget ? labelOf(priv.myVoteTarget) : '弃票'} · 等待其他存活玩家（
                {state.votedPlayerIds.length}/{alivePlayers.length}）
              </Text>
            </VPLuxuryCard>
          ) : (
            <VPLuxuryCard className='fk-card' highlightBorder>
              <Text className='fk-card__title'>请选择你认为的「老板」</Text>
              {renderPlayerGrid(aliveOthers, selectedVoteId, (p) => setSelectedVoteId(p.id))}
              <View
                className={`fk-abstain-btn ${selectedVoteId === '' ? 'fk-abstain-btn--active' : ''}`}
                onClick={() => {
                  VPHaptics.light()
                  setSelectedVoteId('')
                }}
              >
                <Text className='fk-abstain-btn__text'>
                  {selectedVoteId === '' ? '◉ ' : '○ '}弃票（不投任何人）
                </Text>
              </View>
              <VPPrimaryButton
                title={
                  selectedVoteId === null
                    ? '请先选择投票目标'
                    : selectedVoteId === ''
                    ? '提交弃票'
                    : `投票给 ${labelOf(selectedVoteId)}`
                }
                icon='🗳'
                disabled={selectedVoteId === null}
                onClick={handleConfirmVote}
              />
            </VPLuxuryCard>
          )}

          {isHost && state.votedPlayerIds.length < alivePlayers.length && (
            <VPSecondaryButton
              title='房主：强制结束投票'
              onClick={() => {
                VPHaptics.light()
                handleConfirmForceFinishVote()
              }}
            />
          )}
        </View>
      )}

      {/* 阶段 5：终局复盘 */}
      {state.phase === 'game_over' && (
        <View className='fk-section'>
          <VPLuxuryCard className='fk-card' highlightBorder>
            <View className='fk-gameover-hero'>
              <Text className='fk-gameover-hero__icon'>
                {state.winner === 'good' ? '👑' : '🔥'}
              </Text>
              <Text
                className={`fk-gameover-hero__title ${
                  state.winner === 'good' ? 'fk-text--good' : 'fk-text--evil'
                }`}
              >
                {state.winner === 'good' ? '好人阵营获胜！' : '老板与杀手获胜！'}
              </Text>
              {state.winReason && <Text className='fk-muted'>{state.winReason}</Text>}
              {state.revealedSignal && (
                <Text className='fk-gold-num' style={{ marginTop: '6px' }}>
                  本局接头动作：「{state.revealedSignal.title}」
                </Text>
              )}
            </View>
          </VPLuxuryCard>

          {state.voteOutcome && (
            <VPLuxuryCard className='fk-card'>
              <Text className='fk-card__title'>最终投票明细</Text>
              {state.voteOutcome.records.map((rec) => (
                <View key={rec.voterId} className='fk-row-between' style={{ marginTop: '6px' }}>
                  <Text className='fk-muted'>{labelOf(rec.voterId)}</Text>
                  <Text className='fk-gold-num'>
                    → {rec.targetId ? labelOf(rec.targetId) : '弃票'}
                  </Text>
                </View>
              ))}
            </VPLuxuryCard>
          )}

          {state.revealedRoles && (
            <VPLuxuryCard className='fk-card'>
              <Text className='fk-card__title'>全员身份复盘</Text>
              {state.revealedRoles.map((item) => {
                const evil = item.role.faction === 'evil'
                return (
                  <View key={item.playerId} className='fk-row-between' style={{ marginTop: '8px' }}>
                    <Text className='fk-player-tile__name'>{labelOf(item.playerId)}</Text>
                    <Text className={`fk-pill ${evil ? 'fk-pill--evil' : 'fk-pill--good'}`}>
                      {item.role.name}
                    </Text>
                  </View>
                )
              })}
            </VPLuxuryCard>
          )}

          {isHost ? (
            <>
              <VPPrimaryButton
                title='再来一局'
                icon='↻'
                onClick={() => {
                  VPHaptics.medium()
                  sessionStore.startGame(state.config, false)
                }}
              />
              <VPSecondaryButton
                title='返回房间大厅'
                onClick={() => {
                  VPHaptics.light()
                  sessionStore.returnToLobby()
                }}
              />
            </>
          ) : (
            <VPSecondaryButton
              title='离开房间'
              onClick={() => {
                VPHaptics.light()
                handleConfirmLeaveRoom()
              }}
            />
          )}
        </View>
      )}

      <GameRulesEntryCard
        gameId='fool_killer'
        gameName='笨蛋杀手'
        onClick={() => setShowRulesModal(true)}
      />

      <GameRulesModal
        visible={showRulesModal}
        gameId='fool_killer'
        gameName='笨蛋杀手'
        onClose={() => setShowRulesModal(false)}
      />

      {/* 身份/暗号弹窗 */}
      {showIdentityModal && (
        <View className='vp-modal-mask' onClick={() => setShowIdentityModal(false)}>
          <View className='vp-modal' onClick={(e) => e.stopPropagation()}>
            <View className='fk-row-between' style={{ marginBottom: '12px' }}>
              <Text className='fk-card__title'>我的身份与信息</Text>
              <Text className='fk-link' onClick={() => setShowIdentityModal(false)}>
                关闭
              </Text>
            </View>
            {renderRoleCard()}
          </View>
        </View>
      )}

      {/* 战局记录弹窗 */}
      {showHistoryModal && (
        <View className='vp-modal-mask' onClick={() => setShowHistoryModal(false)}>
          <View className='vp-modal' onClick={(e) => e.stopPropagation()}>
            <View className='fk-row-between' style={{ marginBottom: '12px' }}>
              <Text className='fk-card__title'>对局记录</Text>
              <Text className='fk-link' onClick={() => setShowHistoryModal(false)}>
                关闭
              </Text>
            </View>
            {state.shotHistory.length > 0 && (
              <View style={{ marginBottom: '10px' }}>
                <Text className='fk-gold-num'>开枪记录</Text>
                {state.shotHistory.map((shot, i) => (
                  <Text key={i} className='fk-muted' style={{ display: 'block', marginTop: '4px' }}>
                    第 {i + 1} 枪：{shot.summary}
                  </Text>
                ))}
              </View>
            )}
            <View>
              <Text className='fk-gold-num'>战局日志</Text>
              {state.historyLog.map((line, i) => (
                <Text key={i} className='fk-muted' style={{ display: 'block', marginTop: '4px' }}>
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
