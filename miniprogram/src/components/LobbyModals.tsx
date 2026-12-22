import { useEffect, useState } from 'react'
import Taro from '@tarojs/taro'
import { Input, Switch, Text, View } from '@tarojs/components'
import { ServerConfig } from '../core/config'
import { AVATAR_OPTIONS, extractRoomCode, GAME_CATALOG } from '../core/games'
import { VPHaptics } from '../core/haptics'
import {
  AvalonGameConfig,
  FoolKillerGameConfig,
  getAvalonConfigStats,
  getFoolKillerConfigStats,
  isProfileConfigured,
  PlayerProfile,
  recommendedAvalonConfig,
  recommendedFoolKillerConfig
} from '../core/models'
import { sessionStore } from '../core/sessionStore'
import { formatClientVersion } from '../core/version'
import { AvalonConfigEditor } from './AvalonConfigEditor'
import { FoolKillerConfigEditor } from './FoolKillerConfigEditor'
import { VPAvatarView, VPPrimaryButton, VPSecondaryButton } from './VPComponents'

// MARK: - 1. 玩家名片设置弹窗（对标 ProfileSetupSheet）

export function ProfileSetupModal({
  visible,
  dismissable = true,
  profile,
  onClose
}: {
  visible: boolean
  dismissable?: boolean
  profile: PlayerProfile
  onClose: () => void
}) {
  const [nickname, setNickname] = useState(profile.nickname)
  const [avatarId, setAvatarId] = useState(profile.avatarId)

  useEffect(() => {
    if (visible) {
      setNickname(profile.nickname)
      setAvatarId(profile.avatarId)
    }
  }, [visible, profile])

  if (!visible) return null

  const trimmed = nickname.trim()

  return (
    <View className='vp-modal-mask' onClick={() => dismissable && onClose()}>
      <View className='vp-modal-sheet' onClick={(e) => e.stopPropagation()}>
        <View className='vp-modal-header'>
          <View>
            <Text className='vp-modal-eyebrow'>PLAYER IDENTITY</Text>
            <Text className='vp-modal-title'>
              {isProfileConfigured(profile) ? '修改玩家名片' : '创建你的牌桌名片'}
            </Text>
          </View>
          {dismissable && (
            <View className='vp-close-btn' onClick={onClose}>
              <Text>✕</Text>
            </View>
          )}
        </View>

        <View className='profile-preview'>
          <VPAvatarView avatarId={avatarId} size={74} showGoldRing />
          <Text className='profile-preview__name'>{trimmed || '未命名玩家'}</Text>
        </View>

        <View className='form-field'>
          <Text className='form-label'>昵称</Text>
          <Input
            className='vp-input'
            value={nickname}
            maxlength={16}
            placeholder='输入你在牌桌上的称呼（最多16字）'
            placeholderStyle='color: #5F5B54'
            onInput={(e) => setNickname(e.detail.value)}
          />
        </View>

        <View className='form-field'>
          <Text className='form-label'>选择专属徽章</Text>
          <View className='avatar-grid'>
            {AVATAR_OPTIONS.map((opt) => {
              const selected = opt.id === avatarId
              return (
                <View
                  key={opt.id}
                  className={`avatar-grid__item ${selected ? 'avatar-grid__item--selected' : ''}`}
                  onClick={() => {
                    VPHaptics.light()
                    setAvatarId(opt.id)
                  }}
                >
                  <VPAvatarView avatarId={opt.id} size={42} showGoldRing={selected} />
                  <Text
                    className={`avatar-grid__label ${selected ? 'avatar-grid__label--selected' : ''}`}
                  >
                    {opt.label}
                  </Text>
                </View>
              )
            })}
          </View>
        </View>

        <VPPrimaryButton
          title='保存名片'
          icon='✓'
          disabled={!trimmed}
          onClick={() => {
            sessionStore.updateProfile(trimmed, avatarId)
            onClose()
          }}
        />
      </View>
    </View>
  )
}

// MARK: - 2. 创建房间弹窗（对标 CreateRoomSheet）

export function CreateRoomModal({
  visible,
  initialGameId,
  onClose,
  onSuccess
}: {
  visible: boolean
  initialGameId: string
  onClose: () => void
  onSuccess: () => void
}) {
  const [selectedGameId, setSelectedGameId] = useState(initialGameId || 'avalon')
  const [avalonConfig, setAvalonConfig] = useState<AvalonGameConfig>(() =>
    recommendedAvalonConfig(6)
  )
  const [foolKillerConfig, setFoolKillerConfig] = useState<FoolKillerGameConfig>(() =>
    recommendedFoolKillerConfig(6)
  )
  const [creating, setCreating] = useState(false)

  useEffect(() => {
    if (visible) {
      setSelectedGameId(initialGameId || 'avalon')
      setAvalonConfig(recommendedAvalonConfig(6))
      setFoolKillerConfig(recommendedFoolKillerConfig(6))
      setCreating(false)
    }
  }, [visible, initialGameId])

  if (!visible) return null

  const playableGames = GAME_CATALOG.filter((g) => g.status === 'playable')
  const avalonStats = getAvalonConfigStats(avalonConfig)
  const foolKillerStats = getFoolKillerConfigStats(foolKillerConfig)
  const canCreate =
    selectedGameId === 'avalon'
      ? avalonStats.isValid
      : selectedGameId === 'fool_killer'
      ? foolKillerStats.isValid
      : true
  const createTitle =
    selectedGameId === 'avalon'
      ? avalonStats.validationMessage || `立即开房（${avalonConfig.playerCount} 人局）`
      : selectedGameId === 'fool_killer'
      ? foolKillerStats.validationMessage || `立即开房（${foolKillerConfig.playerCount} 人局）`
      : '立即开房'

  const handleCreate = async () => {
    if (!canCreate) return
    setCreating(true)
    const ok =
      selectedGameId === 'avalon'
        ? await sessionStore.createAndJoinRoom(selectedGameId, {
            maxPlayers: avalonConfig.playerCount,
            gameConfig: avalonConfig
          })
        : selectedGameId === 'fool_killer'
        ? await sessionStore.createAndJoinRoom(selectedGameId, {
            maxPlayers: foolKillerConfig.playerCount,
            gameConfig: foolKillerConfig
          })
        : await sessionStore.createAndJoinRoom(selectedGameId)
    setCreating(false)
    if (ok) {
      onClose()
      onSuccess()
    }
  }

  return (
    <View className='vp-modal-mask' onClick={onClose}>
      <View className='vp-modal-sheet' onClick={(e) => e.stopPropagation()}>
        <View className='vp-modal-header'>
          <View>
            <Text className='vp-modal-eyebrow'>HOST TABLE</Text>
            <Text className='vp-modal-title'>创建聚会房间</Text>
          </View>
          <View className='vp-close-btn' onClick={onClose}>
            <Text>✕</Text>
          </View>
        </View>

        <View className='form-field'>
          <Text className='form-label'>选择开局游戏</Text>
          {playableGames.map((game) => {
            const active = game.id === selectedGameId
            return (
              <View
                key={game.id}
                className={`game-select-row ${active ? 'game-select-row--active' : ''}`}
                onClick={() => {
                  VPHaptics.light()
                  setSelectedGameId(game.id)
                }}
              >
                <View className='game-select-row__icon'>
                  <Text style={{ color: game.accentColor, fontSize: '20px' }}>{game.glyph}</Text>
                </View>
                <View className='game-select-row__info'>
                  <Text className='game-select-row__name'>{game.name}</Text>
                  <Text className='game-select-row__desc'>
                    {game.minPlayers}–{game.maxPlayers} 人 · {game.durationText}
                  </Text>
                </View>
                <Text className='game-select-row__check'>{active ? '●' : '○'}</Text>
              </View>
            )
          })}
        </View>

        {selectedGameId === 'avalon' && (
          <View className='form-field'>
            <AvalonConfigEditor config={avalonConfig} minPlayerCount={5} onChange={setAvalonConfig} />
          </View>
        )}

        {selectedGameId === 'fool_killer' && (
          <View className='form-field'>
            <FoolKillerConfigEditor
              config={foolKillerConfig}
              minPlayerCount={5}
              onChange={setFoolKillerConfig}
            />
          </View>
        )}

        <VPPrimaryButton
          title={createTitle}
          icon='✦'
          disabled={!canCreate}
          loading={creating}
          onClick={handleCreate}
        />
      </View>
    </View>
  )
}

// MARK: - 3. 加入房间弹窗（输入 6 位码 + 微信扫码）

export function JoinRoomModal({
  visible,
  onClose,
  onSuccess
}: {
  visible: boolean
  onClose: () => void
  onSuccess: () => void
}) {
  const [roomCode, setRoomCode] = useState('')
  const [joining, setJoining] = useState(false)

  useEffect(() => {
    if (visible) {
      setRoomCode('')
      setJoining(false)
    }
  }, [visible])

  if (!visible) return null

  const submitJoin = async (code: string) => {
    setJoining(true)
    const ok = await sessionStore.joinRoom(code)
    setJoining(false)
    if (ok) {
      onClose()
      onSuccess()
    }
  }

  const handleScanQR = async () => {
    try {
      const res = await Taro.scanCode({ onlyFromCamera: false })
      const code = extractRoomCode(res.result)
      if (code.length === 6) {
        setRoomCode(code)
        await submitJoin(code)
      } else {
        Taro.showToast({ title: '未识别到有效房间码', icon: 'none' })
      }
    } catch {
      // 用户取消扫码或当前环境不支持
    }
  }

  return (
    <View className='vp-modal-mask' onClick={onClose}>
      <View className='vp-modal-sheet' onClick={(e) => e.stopPropagation()}>
        <View className='vp-modal-header'>
          <View>
            <Text className='vp-modal-eyebrow'>JOIN TABLE</Text>
            <Text className='vp-modal-title'>加入好友房间</Text>
          </View>
          <View className='vp-close-btn' onClick={onClose}>
            <Text>✕</Text>
          </View>
        </View>

        <View className='form-field'>
          <Text className='form-label'>6 位房间码</Text>
          <Input
            className='vp-input room-code-input'
            value={roomCode}
            maxlength={6}
            placeholder='例如 A3B9K2'
            placeholderStyle='color: #5F5B54'
            onInput={(e) =>
              setRoomCode(
                e.detail.value
                  .toUpperCase()
                  .replace(/[^A-Z0-9]/g, '')
                  .slice(0, 6)
              )
            }
          />
        </View>

        <View className='modal-actions-stack'>
          <VPPrimaryButton
            title='进入房间'
            icon='→'
            loading={joining}
            disabled={roomCode.length !== 6}
            onClick={() => submitJoin(roomCode)}
          />
          <VPSecondaryButton title='扫一扫房间二维码' icon='⊞' onClick={handleScanQR} />
        </View>
      </View>
    </View>
  )
}

// MARK: - 4. 服务器设置弹窗（对标 ServerSettingsSheet，支持 HTTPS/WSS 切换）

export function ServerSettingsModal({
  visible,
  config,
  serverVersion,
  onClose
}: {
  visible: boolean
  config: ServerConfig
  serverVersion?: string | null
  onClose: () => void
}) {
  const [host, setHost] = useState(config.host)
  const [port, setPort] = useState(String(config.port))
  const [useTLS, setUseTLS] = useState(config.useTLS)

  useEffect(() => {
    if (visible) {
      setHost(config.host)
      setPort(String(config.port))
      setUseTLS(config.useTLS)
    }
  }, [visible, config])

  if (!visible) return null

  const handleSave = () => {
    const parsedPort = parseInt(port, 10)
    sessionStore.updateServerConfig({
      host: host.trim() || config.host,
      port: Number.isFinite(parsedPort) && parsedPort > 0 ? parsedPort : config.port,
      useTLS
    })
    onClose()
  }

  return (
    <View className='vp-modal-mask' onClick={onClose}>
      <View className='vp-modal-sheet' onClick={(e) => e.stopPropagation()}>
        <View className='vp-modal-header'>
          <View>
            <Text className='vp-modal-eyebrow'>SERVER ENDPOINT</Text>
            <Text className='vp-modal-title'>服务端连接设置</Text>
          </View>
          <View className='vp-close-btn' onClick={onClose}>
            <Text>✕</Text>
          </View>
        </View>

        <View className='form-field'>
          <Text className='form-label'>服务器域名或 IP</Text>
          <Input
            className='vp-input'
            value={host}
            placeholder='49.235.23.27 或 api.yourdomain.com'
            placeholderStyle='color: #5F5B54'
            onInput={(e) => setHost(e.detail.value)}
          />
        </View>

        <View className='form-field'>
          <Text className='form-label'>端口</Text>
          <Input
            className='vp-input'
            type='number'
            value={port}
            placeholder='18421 或 443'
            placeholderStyle='color: #5F5B54'
            onInput={(e) => setPort(e.detail.value)}
          />
        </View>

        <View className='tls-row'>
          <View>
            <Text className='tls-row__title'>启用 HTTPS / WSS 安全连接</Text>
            <Text className='tls-row__desc'>微信小程序正式发布需备案域名 + TLS</Text>
          </View>
          <Switch
            checked={useTLS}
            color='#D4AF6A'
            onChange={(e) => setUseTLS(e.detail.value)}
          />
        </View>

        <View className='version-meta-box'>
          <View className='version-meta-row'>
            <Text className='version-meta-row__label'>客户端版本</Text>
            <Text className='version-meta-row__value'>
              MiniProgram {formatClientVersion()}
            </Text>
          </View>
          <View className='version-meta-row'>
            <Text className='version-meta-row__label'>服务端版本</Text>
            <Text
              className={`version-meta-row__value ${
                serverVersion ? 'version-meta-row__value--gold' : 'version-meta-row__value--muted'
              }`}
            >
              {serverVersion ? `v${serverVersion}` : '—'}
            </Text>
          </View>
        </View>

        <View className='modal-actions-stack'>
          <VPPrimaryButton title='保存并重测连接' icon='✓' onClick={handleSave} />
          <VPSecondaryButton
            title='恢复默认地址'
            tint='#9B968B'
            onClick={() => {
              sessionStore.resetServerConfig()
              onClose()
            }}
          />
        </View>
      </View>
    </View>
  )
}
