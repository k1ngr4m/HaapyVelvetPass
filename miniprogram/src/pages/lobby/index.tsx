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
import { GAME_CATALOG, GameDescriptor, getAvatarOption } from '../../core/games'
import { VPHaptics } from '../../core/haptics'
import { isProfileConfigured } from '../../core/models'
import { sessionStore, useSession } from '../../core/sessionStore'
import { applyNativeThemeChrome, themeClassName, ThemeMode } from '../../core/theme'
import { formatClientVersion } from '../../core/version'
import './index.scss'

type MainTab = 'home' | 'mine'

export default function LobbyPage() {
  const session = useSession()
  const [activeTab, setActiveTab] = useState<MainTab>('home')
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
    applyNativeThemeChrome(sessionStore.getSnapshot().themeMode)
    sessionStore.refreshServerHealth()
  })

  useEffect(() => {
    applyNativeThemeChrome(session.themeMode)
  }, [session.themeMode])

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

  const handleSwitchTheme = (mode: ThemeMode) => {
    if (session.themeMode === mode) return
    VPHaptics.light()
    sessionStore.setThemeMode(mode)
  }

  const avatarOpt = getAvatarOption(session.profile.avatarId)
  const themeSubtitle =
    session.themeMode === 'light' ? '暖玉鎏金 · 明亮通透' : '暗夜黑金 · 沉静聚会'

  return (
    <View className={`vp-page ${themeClassName(session.themeMode)}`}>
      <VPToastBanner
        message={session.toastError}
        onClose={() => sessionStore.clearToastError()}
      />

      {activeTab === 'home' ? (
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
                          className={`game-card__badge ${
                            playable ? 'game-card__badge--playable' : 'game-card__badge--soon'
                          }`}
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
      ) : (
        <View className='lobby-container'>
          {/* Profile Header */}
          <View className='lobby-header'>
            <View>
              <Text className='lobby-brand__eyebrow'>PROFILE &amp; SETTINGS</Text>
              <Text className='lobby-brand__title'>我的</Text>
            </View>
          </View>

          {/* Player Identity Card */}
          <VPLuxuryCard highlightBorder className='mine-section'>
            <View className='mine-profile-row'>
              <VPAvatarView avatarId={session.profile.avatarId} size={60} showGoldRing />
              <View className='mine-profile-info'>
                <Text className='mine-profile-info__name'>
                  {session.profile.nickname || '未命名玩家'}
                </Text>
                <View className='mine-profile-info__tags'>
                  <Text className='mine-profile-info__badge'>{avatarOpt.label}</Text>
                  <Text className='mine-profile-info__id'>
                    ID {session.profile.id.slice(0, 6).toUpperCase()}
                  </Text>
                </View>
              </View>
              <View
                className='mine-edit-btn'
                onClick={() => {
                  VPHaptics.light()
                  setShowProfileModal(true)
                }}
              >
                <Text className='mine-edit-btn__text'>编辑</Text>
              </View>
            </View>
          </VPLuxuryCard>

          {/* Appearance Mode Card */}
          <VPLuxuryCard className='mine-section'>
            <View className='mine-card-head'>
              <View>
                <Text className='mine-card-head__title'>外观模式</Text>
                <Text className='mine-card-head__sub'>当前：{themeSubtitle}</Text>
              </View>
              <Text className='mine-card-head__icon'>
                {session.themeMode === 'light' ? '☀' : '☾'}
              </Text>
            </View>

            <View className='theme-picker-grid'>
              {(
                [
                  { mode: 'light' as ThemeMode, title: '浅色模式', icon: '☀' },
                  { mode: 'dark' as ThemeMode, title: '深色模式', icon: '☾' }
                ] as const
              ).map((item) => {
                const selected = session.themeMode === item.mode
                return (
                  <View
                    key={item.mode}
                    className={`theme-option ${selected ? 'theme-option--active' : ''}`}
                    onClick={() => handleSwitchTheme(item.mode)}
                  >
                    <View
                      className={`theme-swatch ${
                        item.mode === 'light' ? 'theme-swatch--light' : 'theme-swatch--dark'
                      }`}
                    >
                      <View className='theme-swatch__card' />
                      <View className='theme-swatch__lines'>
                        <View className='theme-swatch__line theme-swatch__line--long' />
                        <View className='theme-swatch__line theme-swatch__line--short' />
                      </View>
                    </View>

                    <View className='theme-option__footer'>
                      <View className='theme-option__label-wrap'>
                        <Text
                          className={`theme-option__icon ${
                            selected ? 'theme-option__icon--active' : ''
                          }`}
                        >
                          {item.icon}
                        </Text>
                        <Text className='theme-option__title'>{item.title}</Text>
                      </View>
                      <Text
                        className={`theme-option__check ${
                          selected ? 'theme-option__check--active' : ''
                        }`}
                      >
                        {selected ? '●' : '○'}
                      </Text>
                    </View>
                  </View>
                )
              })}
            </View>
          </VPLuxuryCard>

          {/* Server & About Card */}
          <VPLuxuryCard className='mine-section'>
            <View
              className='mine-server-row'
              onClick={() => {
                VPHaptics.light()
                setShowServerModal(true)
              }}
            >
              <View className='mine-server-row__icon'>
                <Text className='mine-server-row__glyph'>⇄</Text>
              </View>
              <View className='mine-server-row__info'>
                <Text className='mine-server-row__title'>服务端连接</Text>
                <Text className='mine-server-row__host'>
                  {session.serverConfig.host}:{session.serverConfig.port}
                </Text>
              </View>
              <VPStatusPill text={serverStatusText} dotColor={serverStatusColor} />
              <Text className='mine-server-row__arrow'>›</Text>
            </View>

            <View className='vp-divider' />

            <View className='mine-meta-row'>
              <Text className='mine-meta-row__label'>客户端版本</Text>
              <Text className='mine-meta-row__value'>
                MiniProgram {formatClientVersion()}
              </Text>
            </View>

            <View className='mine-meta-row'>
              <Text className='mine-meta-row__label'>服务端版本</Text>
              <Text
                className={`mine-meta-row__value ${
                  session.serverVersion ? 'mine-meta-row__value--gold' : 'mine-meta-row__value--muted'
                }`}
              >
                {session.serverVersion ? `v${session.serverVersion}` : '—'}
              </Text>
            </View>
          </VPLuxuryCard>
        </View>
      )}

      {/* Bottom Navigation Bar */}
      <View className='vp-tabbar'>
        {(
          [
            { id: 'home' as MainTab, title: '首页', icon: '⌂' },
            { id: 'mine' as MainTab, title: '我的', icon: '◉' }
          ] as const
        ).map((tab) => {
          const isActive = activeTab === tab.id
          return (
            <View
              key={tab.id}
              className={`vp-tabbar__item ${isActive ? 'vp-tabbar__item--active' : ''}`}
              onClick={() => {
                if (activeTab === tab.id) return
                VPHaptics.light()
                setActiveTab(tab.id)
              }}
            >
              <Text
                className={`vp-tabbar__icon ${isActive ? 'vp-tabbar__icon--active' : ''}`}
              >
                {tab.icon}
              </Text>
              <Text
                className={`vp-tabbar__label ${isActive ? 'vp-tabbar__label--active' : ''}`}
              >
                {tab.title}
              </Text>
            </View>
          )
        })}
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
