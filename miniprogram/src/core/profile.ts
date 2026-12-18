import Taro from '@tarojs/taro'
import { PlayerProfile } from './models'

const KEY_PLAYER_ID = 'vp.player.id'
const KEY_NICKNAME = 'vp.player.nickname'
const KEY_AVATAR_ID = 'vp.player.avatarId'

function generateUuid(): string {
  return 'xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx'.replace(/[xy]/g, (c) => {
    const r = (Math.random() * 16) | 0
    const v = c === 'x' ? r : (r & 0x3) | 0x8
    return v.toString(16)
  })
}

export function loadPlayerProfile(): PlayerProfile {
  try {
    let id = Taro.getStorageSync(KEY_PLAYER_ID) as string
    if (!id) {
      id = generateUuid()
      Taro.setStorageSync(KEY_PLAYER_ID, id)
    }
    const nickname = (Taro.getStorageSync(KEY_NICKNAME) as string) || ''
    const avatarId = (Taro.getStorageSync(KEY_AVATAR_ID) as string) || 'crown'
    return { id, nickname, avatarId }
  } catch {
    return { id: generateUuid(), nickname: '', avatarId: 'crown' }
  }
}

export function savePlayerProfile(profile: PlayerProfile): PlayerProfile {
  const normalized: PlayerProfile = {
    id: profile.id,
    nickname: profile.nickname.trim().slice(0, 16),
    avatarId: profile.avatarId || 'crown'
  }
  try {
    Taro.setStorageSync(KEY_PLAYER_ID, normalized.id)
    Taro.setStorageSync(KEY_NICKNAME, normalized.nickname)
    Taro.setStorageSync(KEY_AVATAR_ID, normalized.avatarId)
  } catch {
    // ignore
  }
  return normalized
}
