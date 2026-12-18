import { useEffect, useState } from 'react'
import Taro, { useDidShow, useLoad, useShareAppMessage } from '@tarojs/taro'
import { Text, View } from '@tarojs/components'
import {
  CreateRoomModal,
  JoinRoomModal,
  ProfileSetupModal,
  ServerSettingsModal
} from '../../components/LobbyModals'
import {
  VPAvatarView,
  VPLuxuryCard,
  VPPrimaryButton,
  VPSecondaryButton,
  VPStatusPill,
  VPToastBanner
} from '../../components/VPComponents'
import { GAME_CATALOG, GameDescriptor } from '../../core/games'
import { VPHaptics } from '../../core/haptics'
import { isProfileConfigured } from '../../core/models'
import { sessionStore, useSession } from '../../core/sessionStore'
import { formatClientVersion } from '../../core/version'
import './index.scss'

export default function LobbyPage() {
  const session = useSession()
  const [showProfileModal, setShowProfileModal] = useState(false)
  const [showCreateModal, setShowCreateModal] = useState(false)
  const [showJoinModal, setShowJoinModal] = useState(false)
  const [showServerModal, setShowServerModal] = useState(false)
  const [preselectedGameId, setPreselectedGameId] = useState('avalon')
  const [pendingInviteRoom, setPendingInviteRoom] = useState<string | null>(null)

  const profileReady = isProfileConfigured(session.profile)

  useLoad((options) => {
    if (options?.room) {
      setPendingInviteRoom(String(options.room).toUpperCase())
    }
  })

  useDidShow(() => {
    sessionStore.refreshServerHealth()
  })

  // 首次未设置昵称时自动弹出名片设置
  useEffect(() => {
    if (!profileReady) {
      setShowProfileModal(true)
    }
  }, [profileReady])

  // 若通过微信分享卡片带 ?room=XXXXXX 进入，待名片就绪后自动进房
  useEffect(() => {
    if (pendingInviteRoom && profileReady) {
      const code = pendingInviteRoom
      setPendingInviteRoom(null)
      sessionStore.joinRoom(code).then((ok) => {
        if (ok) {
          Taro.navigateTo({ url: '/pages/room/index' })
        }
      })
    }
  }, [pendingInviteRoom, profileReady])

  useShareAppMessage(() => ({
    title: '过牌 VelvetPass · 暗夜黑金好友聚会桌游',
    path: '/pages/lobby/index'
  }))

  const navigateToRoom = () => {
    Taro.navigateTo({ url: '/pages/room/index' })
  }

  const serverStatusText =
    session.serverOnline === null ? '连接中' : session.serverOnline ? '在线' : '离线'
  const serverStatusColor =
    session.serverOnline === null
      ? '#D4AF6A'
      : session.serverOnline
      ? '#3D8B6E'
      : '#A8424B'

  const handleSelectGame = (game: GameDescriptor) => {
    if (game.status === 'comingSoon') {
      VPHaptics.light()
      Taro.showToast({ title: '敬请期待，即将上线', icon: 'none' })
      return
    }
    VPHaptics.medium()
    setPreselectedGameId(game.id)
    setShowCreateModal(true)
  }

  return (
    <View className='vp-page'>
      <VPToastBanner
        message={session.toastError}
        onClose={() => sessionStore.clearToastError()}
      />

      <View className='lobby-container'>
        {/* Top Brand Header */}
        <View className='lobby-header'>
          <View>
            <Text className='lobby-brand__eyebrow'>VELVETPASS</Text>
            <Text className='lobby-brand__title'>过牌</Text>
          </View>

          <View className='lobby-header__right'>
            <View
              onClick={() => {
                VPHaptics.light()
                setShowServerModal(true)
              }}
            >
              <VPStatusPill
                text={serverStatusText}
                dotColor={serverStatusColor}
                textColor='#9B968B'
              />
            </View>

            <View
              onClick={() => {
                VPHaptics.light()
                setShowProfileModal(true)
              }}
            >
              <VPAvatarView avatarId={session.profile.avatarId} size={42} showGoldRing />
            </View>
          </View>
        </View>

        {/* Hero Create / Join Card */}
        <VPLuxuryCard highlightBorder className='hero-card'>
          <View className='hero-card__top'>
            <View>
              <Text className='hero-card__eyebrow'>好友聚会 · 无需真人上帝</Text>
              <Text className='hero-card__title'>开一局暗夜桌游</Text>
              <Text className='hero-card__subtitle'>
                每人持自己手机进房，线上线下同桌畅玩
              </Text>
            </View>
            <Text className='hero-card__spark'>✦</Text>
          </View>

          <View className='hero-actions'>
            <View className='hero-actions__item'>
              <VPPrimaryButton
                title='创建房间'
                icon='＋'
                onClick={() => {
                  setPreselectedGameId('avalon')
                  setShowCreateModal(true)
                }}
              />
            </View>
            <View className='hero-actions__item'>
              <VPSecondaryButton
                title='加入房间'
                icon='⊞'
                onClick={() => setShowJoinModal(true)}
              />
            </View>
          </View>
        </VPLuxuryCard>

        {/* Pluggable Game Catalog */}
        <View className='section-header'>
          <Text className='section-header__title'>聚会游戏馆</Text>
          <Text className='section-header__sub'>模块化持续扩展</Text>
        </View>

        {GAME_CATALOG.map((game) => {
          const playable = game.status === 'playable'
          return (
            <View
              key={game.id}
              className={`game-card-wrap ${playable ? '' : 'game-card-wrap--disabled'}`}
              onClick={() => handleSelectGame(game)}
            >
              <VPLuxuryCard highlightBorder={game.id === 'avalon'}>
                <View className='game-card__top'>
                  <View
                    className='game-card__icon'
                    style={{
                      backgroundColor: `${game.accentColor}24`,
                      border: `1px solid ${game.accentColor}52`
                    }}
                  >
                    <Text style={{ fontSize: '23px', color: game.accentColor }}>
                      {game.glyph}
                    </Text>
                  </View>

                  <View className='game-card__meta'>
                    <View className='game-card__name-row'>
                      <Text className='game-card__name'>{game.name}</Text>
                      <Text
                        className='game-card__badge'
                        style={{
                          backgroundColor: playable ? '#D4AF6A' : '#1A1D26',
                          color: playable ? '#0A0B0E' : '#9B968B'
                        }}
                      >
                        {playable ? '可开局' : '即将上线'}
                      </Text>
                    </View>
                    <Text className='game-card__en'>{game.englishName}</Text>
                  </View>

                  {playable && <Text className='game-card__arrow'>›</Text>}
                </View>

                <Text className='game-card__tagline'>{game.tagline}</Text>

                <View className='game-card__chips'>
                  <View className='meta-chip'>
                    <Text className='meta-chip__icon'>♟</Text>
                    <Text>
                      {game.minPlayers}–{game.maxPlayers} 人 · 推荐 {game.recommendedMin}–
                      {game.recommendedMax} 人
                    </Text>
                  </View>
                  <View className='meta-chip'>
                    <Text className='meta-chip__icon'>◷</Text>
                    <Text>{game.durationText}</Text>
                  </View>
                </View>
              </VPLuxuryCard>
            </View>
          )
        })}

        <View className='lobby-version-footer'>
          <Text className='lobby-version-footer__text'>
            VelvetPass MiniProgram {formatClientVersion()}
            {session.serverVersion ? ` · Server v${session.serverVersion}` : ''}
          </Text>
        </View>
      </View>

      {/* Modals */}
      <ProfileSetupModal
        visible={showProfileModal}
        dismissable={profileReady}
        profile={session.profile}
        onClose={() => setShowProfileModal(false)}
      />

      <CreateRoomModal
        visible={showCreateModal}
        initialGameId={preselectedGameId}
        onClose={() => setShowCreateModal(false)}
        onSuccess={navigateToRoom}
      />

      <JoinRoomModal
        visible={showJoinModal}
        onClose={() => setShowJoinModal(false)}
        onSuccess={navigateToRoom}
      />

      <ServerSettingsModal
        visible={showServerModal}
        config={session.serverConfig}
        serverVersion={session.serverVersion}
        onClose={() => setShowServerModal(false)}
      />
    </View>
  )
}
