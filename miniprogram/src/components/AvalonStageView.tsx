import { useEffect, useState } from 'react'
import Taro from '@tarojs/taro'
import { ScrollView, Text, View } from '@tarojs/components'
import { VPHaptics } from '../core/haptics'
import {
  AvalonGameState,
  AvalonQuestOutcome,
  PlayerProfile,
  RoomPlayer
} from '../core/models'
import { sessionStore } from '../core/sessionStore'
import { useVoiceGod } from '../core/voiceGod'
import { GameRulesEntryCard, GameRulesModal } from './GameRulesModal'
import {
  VPAvatarView,
  VPLuxuryCard,
  VPPrimaryButton,
  VPSecondaryButton,
  VPStatusPill
} from './VPComponents'

export function AvalonStageView({
  state,
  profile,
  isHost
}: {
  state: AvalonGameState | null
  profile: PlayerProfile
  isHost: boolean
}) {
  const voiceGod = useVoiceGod(state?.roomCode)
  const [isHoldingReveal, setIsHoldingReveal] = useState(false)
  const [showIdentityModal, setShowIdentityModal] = useState(false)
  const [showHistoryModal, setShowHistoryModal] = useState(false)
  const [showRulesModal, setShowRulesModal] = useState(false)
  const [selectedTeamIds, setSelectedTeamIds] = useState<string[]>([])
  const [selectedTargetId, setSelectedTargetId] = useState<string | null>(null)
  const [copiedRoomCode, setCopiedRoomCode] = useState(false)

  useEffect(() => {
    if (state?.voiceCue) {
      voiceGod.handleCue(state.voiceCue)
    }
  }, [state?.voiceCue?.id, voiceGod])

  useEffect(() => {
    setSelectedTeamIds([])
    setSelectedTargetId(null)
  }, [state?.phase])

  if (!state) {
    return (
      <View className='avalon-loading'>
        <Text className='avalon-loading__icon'>⛨</Text>
        <Text className='avalon-loading__text'>正在唤醒暗夜圆桌...</Text>
      </View>
    )
  }

  const getPlayer = (id?: string): RoomPlayer | undefined =>
    state.players.find((p) => p.id === id)

  const currentQuest = state.quests.find((q) => q.round === state.currentRound)
  const leader = getPlayer(state.leaderId)
  const ladyHolder = state.ladyHolderId ? getPlayer(state.ladyHolderId) : undefined

  const questCircleColor = (q: AvalonQuestOutcome) => {
    if (q.status === 'success') return '#4E7FA8'
    if (q.status === 'fail') return '#A8424B'
    return 'var(--vp-bg-elevated, #1A1D26)'
  }

  // MARK: - Role Reveal Card (Anti-peek Hold or Sheet)

  const renderRoleRevealCard = (revealed: boolean) => {
    const isEvil = state.myRole.faction === 'evil'
    const factionColor = isEvil ? '#A8424B' : '#4E7FA8'

    return (
      <View
        className='role-reveal-card'
        style={{
          backgroundColor: revealed ? `${factionColor}24` : 'var(--vp-bg-elevated, #1A1D26)',
          borderColor: revealed ? `${factionColor}B3` : 'rgba(212, 175, 106, 0.28)'
        }}
      >
        {revealed ? (
          <>
            <View className='role-reveal__head'>
              <Text className='role-reveal__faction' style={{ backgroundColor: factionColor }}>
                {isEvil ? '红方 · 莫德雷德阵营' : '蓝方 · 亚瑟忠臣阵营'}
              </Text>
              <Text className='role-reveal__en'>{state.myRole.englishName.toUpperCase()}</Text>
            </View>

            <Text className='role-reveal__name'>{state.myRole.name}</Text>
            <Text className='role-reveal__desc'>{state.myRole.description}</Text>

            {state.myVision && state.myVision.length > 0 ? (
              <View className='role-vision'>
                <View className='vp-divider' />
                <Text className='role-vision__title'>你的夜晚视野</Text>
                {state.myVision.map((hint) => {
                  const target = getPlayer(hint.playerId)
                  if (!target) return null
                  return (
                    <View key={hint.playerId} className='role-vision__row'>
                      <VPAvatarView avatarId={target.avatarId} size={26} />
                      <Text className='role-vision__player'>
                        {target.seat}号 · {target.nickname}
                      </Text>
                      <Text
                        className='role-vision__tag'
                        style={{ color: hint.tone === 'evil' ? '#A8424B' : '#D4AF6A' }}
                      >
                        {hint.label}
                      </Text>
                    </View>
                  )
                })}
              </View>
            ) : (
              <Text className='role-vision__empty'>你在夜晚没有特殊视野信息。</Text>
            )}
          </>
        ) : (
          <View className='role-hidden'>
            <Text className='role-hidden__icon'>◉</Text>
            <Text className='role-hidden__title'>长按此处查验我的秘密身份与视野</Text>
            <Text className='role-hidden__sub'>松手立即隐藏，防止身旁好友偷看</Text>
          </View>
        )}
      </View>
    )
  }

  // MARK: - Shared Helpers

  const renderSeatTile = (
    player: RoomPlayer,
    selected: boolean,
    showCheckbox: boolean,
    onTap?: () => void
  ) => (
    <View
      key={player.id}
      className={`avalon-seat-tile ${selected ? 'avalon-seat-tile--selected' : ''}`}
      onClick={onTap}
    >
      <VPAvatarView
        avatarId={player.avatarId}
        size={32}
        showGoldRing={player.id === state.leaderId}
      />
      <View className='avalon-seat-tile__info'>
        <Text className='avalon-seat-tile__name'>{player.nickname}</Text>
        <Text className='avalon-seat-tile__sub'>
          {player.seat}号{player.id === state.leaderId ? ' · 队长' : ''}
        </Text>
      </View>
      {showCheckbox && (
        <Text className={`avalon-seat-tile__check ${selected ? 'is-on' : ''}`}>
          {selected ? '●' : '○'}
        </Text>
      )}
    </View>
  )

  const renderNominatedTeam = (teamIds: string[]) => (
    <ScrollView scrollX className='nominated-row'>
      <View className='nominated-row__inner'>
        {teamIds.map((id) => {
          const p = getPlayer(id)
          if (!p) return null
          return (
            <View key={id} className='nominated-pill'>
              <VPAvatarView avatarId={p.avatarId} size={24} />
              <Text className='nominated-pill__text'>
                {p.seat}号 {p.nickname}
              </Text>
            </View>
          )
        })}
      </View>
    </ScrollView>
  )

  // MARK: - 9 Game Phases

  const renderPhaseContent = () => {
    switch (state.phase) {
      case 'night': {
        const alreadyConfirmed = (state.nightReadyIds || []).includes(profile.id)
        return (
          <VPLuxuryCard highlightBorder>
            <Text className='phase-eyebrow'>NIGHT PHASE · 暗夜睁眼</Text>

            <View
              onTouchStart={() => {
                VPHaptics.medium()
                setIsHoldingReveal(true)
              }}
              onTouchEnd={() => setIsHoldingReveal(false)}
              onTouchCancel={() => setIsHoldingReveal(false)}
              onClick={() => {
                // 兼容桌面端/模拟器点击体验：短按切换显示 2.5 秒
                if (!isHoldingReveal) {
                  VPHaptics.medium()
                  setIsHoldingReveal(true)
                  setTimeout(() => setIsHoldingReveal(false), 2500)
                }
              }}
            >
              {renderRoleRevealCard(isHoldingReveal)}
            </View>

            <View className='phase-btn-row'>
              <View className='phase-btn-col'>
                <VPSecondaryButton
                  title='重播夜晚语音'
                  icon='♫'
                  onClick={() => voiceGod.replay(state.nightScript || [], 1)}
                />
              </View>
              <View className='phase-btn-col'>
                {!alreadyConfirmed ? (
                  <VPPrimaryButton
                    title='我已确认身份'
                    icon='✓'
                    onClick={() => sessionStore.sendGameAction('night.confirm')}
                  />
                ) : (
                  <VPSecondaryButton
                    title={`已确认 (${(state.nightReadyIds || []).length}/${state.players.length})`}
                    icon='✓'
                    tint='#3D8B6E'
                  />
                )}
              </View>
            </View>

            {isHost && (
              <View className='phase-mt'>
                <VPPrimaryButton
                  title='房主：结束夜晚 · 进入白天'
                  icon='☀'
                  onClick={() => sessionStore.sendGameAction('night.finish')}
                />
              </View>
            )}
          </VPLuxuryCard>
        )
      }

      case 'team_proposal': {
        const isLeader = state.leaderId === profile.id
        const required = currentQuest?.teamSize || 2

        const toggleMember = (pid: string) => {
          if (!isLeader) return
          VPHaptics.light()
          setSelectedTeamIds((prev) => {
            if (prev.includes(pid)) {
              return prev.filter((id) => id !== pid)
            }
            if (prev.length >= required) return prev
            return [...prev, pid]
          })
        }

        return (
          <VPLuxuryCard highlightBorder={isLeader}>
            <View className='phase-head'>
              <Text className={`phase-head__title ${isLeader ? 'is-gold' : ''}`}>
                {isLeader ? `你是本轮队长 · 请挑选 ${required} 名队员` : '等待队长挑选出征队员'}
              </Text>
              {isLeader && (
                <Text className='phase-head__counter'>
                  {selectedTeamIds.length}/{required}
                </Text>
              )}
            </View>

            <View className='avalon-seats-grid'>
              {state.players.map((p) =>
                renderSeatTile(p, selectedTeamIds.includes(p.id), isLeader, () =>
                  toggleMember(p.id)
                )
              )}
            </View>

            {isLeader && (
              <View className='phase-mt'>
                <VPPrimaryButton
                  title={`确认提名这 ${required} 名队员`}
                  icon='✓'
                  disabled={selectedTeamIds.length !== required}
                  onClick={() =>
                    sessionStore.sendGameAction('team.propose', {
                      teamIds: selectedTeamIds
                    })
                  }
                />
              </View>
            )}
          </VPLuxuryCard>
        )
      }

      case 'team_vote': {
        const alreadyVoted = (state.votedPlayerIds || []).includes(profile.id)
        const teamIds = state.proposedTeamIds || []

        return (
          <VPLuxuryCard highlightBorder={!alreadyVoted}>
            <View className='phase-head'>
              <Text className='phase-head__title'>全员公投 · 是否同意本队出发？</Text>
              <Text className='phase-head__counter'>
                {(state.votedPlayerIds || []).length}/{state.players.length} 已投
              </Text>
            </View>

            {renderNominatedTeam(teamIds)}

            {alreadyVoted ? (
              <View className='phase-center phase-mt'>
                <VPStatusPill text='你已完成投票，等待其他玩家...' dotColor='#3D8B6E' />
              </View>
            ) : (
              <View className='vote-cards-row phase-mt'>
                <View
                  className='vote-card vote-card--good'
                  onClick={() => {
                    VPHaptics.medium()
                    sessionStore.sendGameAction('team.vote', { approve: true })
                  }}
                >
                  <Text className='vote-card__icon'>✓</Text>
                  <Text className='vote-card__title'>赞成出发</Text>
                  <Text className='vote-card__sub'>Approve</Text>
                </View>

                <View
                  className='vote-card vote-card--evil'
                  onClick={() => {
                    VPHaptics.medium()
                    sessionStore.sendGameAction('team.vote', { approve: false })
                  }}
                >
                  <Text className='vote-card__icon'>✕</Text>
                  <Text className='vote-card__title'>反对组队</Text>
                  <Text className='vote-card__sub'>Reject</Text>
                </View>
              </View>
            )}
          </VPLuxuryCard>
        )
      }

      case 'vote_result': {
        const canAdvance = isHost || state.leaderId === profile.id
        return (
          <VPLuxuryCard highlightBorder>
            <View className='phase-head'>
              <Text
                className='phase-head__title'
                style={{ color: state.lastVotePassed ? '#3D8B6E' : '#A8424B' }}
              >
                {state.lastVotePassed ? '✓ 投票通过 · 队伍即将出发' : '✕ 投票未通过 · 队长顺延'}
              </Text>
            </View>

            {state.lastVoteResult && (
              <View className='avalon-seats-grid'>
                {state.lastVoteResult.map((rec) => {
                  const p = getPlayer(rec.playerId)
                  if (!p) return null
                  return (
                    <View key={rec.playerId} className='vote-result-tile'>
                      <VPAvatarView avatarId={p.avatarId} size={26} />
                      <Text className='vote-result-tile__name'>{p.nickname}</Text>
                      <Text
                        className='vote-result-tile__tag'
                        style={{ color: rec.approve ? '#4E7FA8' : '#A8424B' }}
                      >
                        {rec.approve ? '赞成' : '反对'}
                      </Text>
                    </View>
                  )
                })}
              </View>
            )}

            <View className='phase-mt'>
              {canAdvance ? (
                <VPPrimaryButton
                  title={state.lastVotePassed ? '进入任务执行阶段' : '下一位队长组队'}
                  icon='→'
                  onClick={() => sessionStore.sendGameAction('vote.continue')}
                />
              ) : (
                <Text className='phase-wait-text'>等待房主或队长推进下一阶段</Text>
              )}
            </View>
          </VPLuxuryCard>
        )
      }

      case 'quest_execution': {
        const teamIds = state.proposedTeamIds || []
        const onTeam = teamIds.includes(profile.id)
        const submitted = (state.questSubmittedIds || []).includes(profile.id)
        const isEvil = state.myRole.faction === 'evil'

        return (
          <VPLuxuryCard highlightBorder={onTeam && !submitted}>
            <View className='phase-head'>
              <Text className='phase-head__title'>第 {state.currentRound} 轮任务执行中</Text>
              <Text className='phase-head__counter'>
                {(state.questSubmittedIds || []).length}/{teamIds.length} 已出牌
              </Text>
            </View>

            {renderNominatedTeam(teamIds)}

            {onTeam ? (
              submitted ? (
                <View className='phase-center phase-mt'>
                  <VPStatusPill text='你已秘密打出任务牌，等待队友完成...' dotColor='#3D8B6E' />
                </View>
              ) : (
                <View className='vote-cards-row phase-mt'>
                  <View
                    className='vote-card vote-card--good'
                    onClick={() => {
                      VPHaptics.medium()
                      sessionStore.sendGameAction('quest.submit', { success: true })
                    }}
                  >
                    <Text className='vote-card__icon'>⛨</Text>
                    <Text className='vote-card__title'>任务成功</Text>
                    <Text className='vote-card__sub'>Success</Text>
                  </View>

                  {isEvil ? (
                    <View
                      className='vote-card vote-card--evil'
                      onClick={() => {
                        VPHaptics.medium()
                        sessionStore.sendGameAction('quest.submit', { success: false })
                      }}
                    >
                      <Text className='vote-card__icon'>✦</Text>
                      <Text className='vote-card__title'>破坏任务</Text>
                      <Text className='vote-card__sub'>Fail</Text>
                    </View>
                  ) : (
                    <View className='vote-card vote-card--locked'>
                      <Text className='vote-card__icon'>⊘</Text>
                      <Text className='vote-card__sub'>忠臣仅可投成功</Text>
                    </View>
                  )}
                </View>
              )
            ) : (
              <Text className='phase-wait-text phase-mt'>
                你不在本轮出征队伍中，请静候任务结果揭晓...
              </Text>
            )}
          </VPLuxuryCard>
        )
      }

      case 'quest_result': {
        const cards = state.lastQuestCards || []
        const canAdvance = isHost || state.leaderId === profile.id
        const failed = currentQuest?.status === 'fail'

        return (
          <VPLuxuryCard highlightBorder>
            <Text
              className='quest-result-title'
              style={{ color: failed ? '#A8424B' : '#4E7FA8' }}
            >
              第 {state.currentRound} 轮任务{failed ? '失败' : '成功'}
            </Text>

            <View className='quest-cards-row'>
              {cards.map((isSuccess, idx) => (
                <View
                  key={idx}
                  className={`quest-card-item ${isSuccess ? 'is-good' : 'is-evil'}`}
                >
                  <Text className='quest-card-item__icon'>{isSuccess ? '⛨' : '✦'}</Text>
                  <Text className='quest-card-item__label'>{isSuccess ? '成功' : '失败'}</Text>
                </View>
              ))}
            </View>

            <View className='phase-mt'>
              {canAdvance ? (
                <VPPrimaryButton
                  title='继续下一阶段'
                  icon='→'
                  onClick={() => sessionStore.sendGameAction('quest.continue')}
                />
              ) : (
                <Text className='phase-wait-text'>等待房主或队长推进下一阶段</Text>
              )}
            </View>
          </VPLuxuryCard>
        )
      }

      case 'lady_of_lake': {
        const isHolder = state.ladyHolderId === profile.id
        const usedIds = new Set(state.ladyUsedIds || [])
        const myResult = state.myLadyResult
        const resultTarget = myResult ? getPlayer(myResult.targetId) : undefined

        return (
          <VPLuxuryCard highlightBorder={isHolder}>
            <View className='phase-head'>
              <Text className='phase-head__title'>💧 湖中仙女 · 阵营查验</Text>
            </View>

            {myResult && resultTarget ? (
              <>
                <View
                  className='lady-result-box'
                  style={{
                    backgroundColor:
                      myResult.faction === 'evil'
                        ? 'rgba(168, 66, 75, 0.16)'
                        : 'rgba(78, 127, 168, 0.16)'
                  }}
                >
                  <Text className='lady-result-box__hint'>私密查验结果（仅你可见）</Text>
                  <Text className='lady-result-box__target'>{resultTarget.nickname} 属于</Text>
                  <Text
                    className='lady-result-box__faction'
                    style={{
                      color: myResult.faction === 'evil' ? '#A8424B' : '#4E7FA8'
                    }}
                  >
                    {myResult.faction === 'evil' ? '红方 · 邪恶阵营' : '蓝方 · 正义阵营'}
                  </Text>
                </View>

                <View className='phase-mt'>
                  <VPPrimaryButton
                    title='记住结果并移交湖中仙女'
                    icon='→'
                    onClick={() => sessionStore.sendGameAction('lady.continue')}
                  />
                </View>
              </>
            ) : isHolder ? (
              <>
                <Text className='phase-desc'>
                  请选择一名从未持有过湖中仙女的玩家查验其阵营：
                </Text>
                <View className='avalon-seats-grid'>
                  {state.players
                    .filter((p) => !usedIds.has(p.id))
                    .map((candidate) =>
                      renderSeatTile(
                        candidate,
                        selectedTargetId === candidate.id,
                        true,
                        () => {
                          VPHaptics.light()
                          setSelectedTargetId(candidate.id)
                        }
                      )
                    )}
                </View>
                <View className='phase-mt'>
                  <VPPrimaryButton
                    title='私密查验该玩家阵营'
                    icon='◉'
                    disabled={!selectedTargetId}
                    onClick={() => {
                      if (selectedTargetId) {
                        sessionStore.sendGameAction('lady.inspect', {
                          targetId: selectedTargetId
                        })
                      }
                    }}
                  />
                </View>
              </>
            ) : (
              <Text className='phase-wait-text'>
                等待 {ladyHolder?.nickname || '持有者'} 使用湖中仙女进行私密查验...
              </Text>
            )}
          </VPLuxuryCard>
        )
      }

      case 'assassination': {
        const isAssassin = state.assassinId === profile.id
        const assassin = getPlayer(state.assassinId)

        return (
          <VPLuxuryCard highlightBorder>
            <View className='phase-head'>
              <Text className='phase-head__title' style={{ color: '#A8424B' }}>
                ⌖ 终局刺杀 · 寻找梅林
              </Text>
            </View>

            {isAssassin ? (
              <>
                <Text className='phase-desc is-gold'>
                  你是刺客！精准指认真正的梅林即可逆转获胜：
                </Text>
                <View className='avalon-seats-grid'>
                  {state.players
                    .filter((p) => p.id !== profile.id)
                    .map((candidate) =>
                      renderSeatTile(
                        candidate,
                        selectedTargetId === candidate.id,
                        true,
                        () => {
                          VPHaptics.medium()
                          setSelectedTargetId(candidate.id)
                        }
                      )
                    )}
                </View>
                <View className='phase-mt'>
                  <VPPrimaryButton
                    title='发动致命刺杀'
                    icon='⌖'
                    disabled={!selectedTargetId}
                    onClick={() => {
                      if (selectedTargetId) {
                        sessionStore.sendGameAction('assassinate', {
                          targetId: selectedTargetId
                        })
                      }
                    }}
                  />
                </View>
              </>
            ) : (
              <Text className='phase-wait-text'>
                蓝方已完成三次任务！正在等待刺客 {assassin?.nickname || '刺客'} 选择刺杀目标...
              </Text>
            )}
          </VPLuxuryCard>
        )
      }

      case 'game_over': {
        const goodWon = state.winner === 'good'
        const winColor = goodWon ? '#4E7FA8' : '#A8424B'

        return (
          <>
            <VPLuxuryCard highlightBorder className='room-section'>
              <View className='gameover-hero'>
                <Text className='gameover-hero__icon' style={{ color: winColor }}>
                  {goodWon ? '♛' : '✦'}
                </Text>
                <Text className='gameover-hero__title' style={{ color: winColor }}>
                  {goodWon ? '蓝方 · 正义阵营获胜' : '红方 · 邪恶阵营获胜'}
                </Text>
                {state.winReason && (
                  <Text className='gameover-hero__reason'>{state.winReason}</Text>
                )}
              </View>
            </VPLuxuryCard>

            {state.revealedRoles && (
              <VPLuxuryCard className='room-section'>
                <Text className='revealed-title'>全员身份揭晓</Text>
                {state.revealedRoles.map((item) => {
                  const p = getPlayer(item.playerId)
                  if (!p) return null
                  const isEvil = item.role.faction === 'evil'
                  return (
                    <View key={item.playerId} className='revealed-row'>
                      <VPAvatarView avatarId={p.avatarId} size={34} />
                      <View className='revealed-row__info'>
                        <Text className='revealed-row__name'>
                          {p.seat}号 · {p.nickname}
                        </Text>
                        {state.assassinatedId === p.id && (
                          <Text className='revealed-row__killed'>被刺客指认</Text>
                        )}
                      </View>
                      <Text
                        className='revealed-row__role'
                        style={{ backgroundColor: isEvil ? '#A8424B' : '#4E7FA8' }}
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
                title='返回房间大厅'
                icon='↩'
                onClick={() => sessionStore.returnToLobby()}
              />
            )}
          </>
        )
      }

      default:
        return null
    }
  }

  return (
    <View className='avalon-stage'>
      {/* Top Bar */}
      <View className='avalon-topbar'>
        <View className='avalon-topbar__left'>
          <View
            className='avalon-chip-btn'
            onClick={() => {
              VPHaptics.light()
              setShowIdentityModal(true)
            }}
          >
            <Text>◉ 我的身份</Text>
          </View>

          <View
            className='avalon-icon-btn'
            onClick={() => {
              VPHaptics.light()
              setShowHistoryModal(true)
            }}
          >
            <Text>☰</Text>
          </View>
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

        <View className='avalon-topbar__right'>
          <View
            className={`avalon-voice-btn ${voiceGod.isMuted ? 'is-muted' : ''}`}
            onClick={() => {
              VPHaptics.light()
              voiceGod.toggleMute()
            }}
          >
            <Text>
              {voiceGod.isMuted ? '✕ 已静音' : voiceGod.isSpeaking ? '♫ 播报中' : '♫ 语音上帝'}
            </Text>
          </View>

          {isHost && (
            <View
              className='avalon-icon-btn'
              onClick={() => {
                VPHaptics.warning()
                sessionStore.returnToLobby()
              }}
            >
              <Text>↩</Text>
            </View>
          )}
        </View>
      </View>

      <View className='avalon-body'>
        {/* Quest Track Header */}
        <VPLuxuryCard className='room-section'>
          <View className='quest-head'>
            <Text className='quest-head__round'>第 {state.currentRound} 轮任务</Text>
            {leader && <Text className='quest-head__leader'>♛ 队长：{leader.nickname}</Text>}
          </View>

          <View className='quest-track'>
            {state.quests.map((quest) => {
              const isCurrent =
                quest.round === state.currentRound && state.phase !== 'game_over'
              return (
                <View key={quest.round} className='quest-medallion'>
                  <View
                    className={`quest-circle ${isCurrent ? 'quest-circle--current' : ''}`}
                    style={{ backgroundColor: questCircleColor(quest) }}
                  >
                    <Text className='quest-circle__text'>
                      {quest.status === 'success'
                        ? '✓'
                        : quest.status === 'fail'
                        ? '✕'
                        : String(quest.teamSize)}
                    </Text>
                  </View>
                  <Text
                    className={`quest-medallion__label ${quest.failsRequired > 1 ? 'is-two-fail' : ''}`}
                  >
                    {quest.failsRequired > 1 ? '2败' : `第${quest.round}轮`}
                  </Text>
                </View>
              )
            })}
          </View>

          <View className='quest-meta-row'>
            <View className='reject-meter'>
              <Text className='reject-meter__label'>否决计数</Text>
              {[1, 2, 3, 4, 5].map((idx) => (
                <View
                  key={idx}
                  className={`reject-dot ${idx <= state.rejectCount ? 'is-active' : ''}`}
                />
              ))}
              <Text
                className={`reject-meter__num ${state.rejectCount >= 4 ? 'is-danger' : ''}`}
              >
                {state.rejectCount}/5
              </Text>
            </View>

            {ladyHolder && (
              <Text className='lady-tag'>💧 湖中仙女：{ladyHolder.nickname}</Text>
            )}
          </View>
        </VPLuxuryCard>

        {/* Voice God Subtitle Banner */}
        <View className='voice-banner room-section'>
          <Text className='voice-banner__icon'>{voiceGod.isSpeaking ? '♫' : '❝'}</Text>
          <Text className='voice-banner__text'>
            {voiceGod.currentLine || state.voiceCue?.text || '暗夜圆桌已就绪'}
          </Text>
        </View>

        {/* Dynamic Phase Content */}
        {renderPhaseContent()}

        <View className='phase-mt'>
          <GameRulesEntryCard
            gameId='avalon'
            gameName='阿瓦隆'
            onClick={() => setShowRulesModal(true)}
          />
        </View>
      </View>

      <GameRulesModal
        visible={showRulesModal}
        gameId='avalon'
        gameName='阿瓦隆'
        onClose={() => setShowRulesModal(false)}
      />

      {/* Identity Quick Peek Modal */}
      {showIdentityModal && (
        <View className='vp-modal-mask' onClick={() => setShowIdentityModal(false)}>
          <View className='vp-modal-sheet' onClick={(e) => e.stopPropagation()}>
            <View className='vp-modal-header'>
              <Text className='vp-modal-title'>我的私密身份卡</Text>
              <View className='vp-close-btn' onClick={() => setShowIdentityModal(false)}>
                <Text>✕</Text>
              </View>
            </View>
            {renderRoleRevealCard(true)}
          </View>
        </View>
      )}

      {/* History Log Modal */}
      {showHistoryModal && (
        <View className='vp-modal-mask' onClick={() => setShowHistoryModal(false)}>
          <View className='vp-modal-sheet' onClick={(e) => e.stopPropagation()}>
            <View className='vp-modal-header'>
              <Text className='vp-modal-title'>对局记录</Text>
              <View className='vp-close-btn' onClick={() => setShowHistoryModal(false)}>
                <Text>✕</Text>
              </View>
            </View>
            <ScrollView scrollY className='history-scroll'>
              {[...(state.historyLog || [])].reverse().map((line, i) => (
                <View key={i} className='history-item'>
                  <Text>• {line}</Text>
                </View>
              ))}
            </ScrollView>
          </View>
        </View>
      )}
    </View>
  )
}
