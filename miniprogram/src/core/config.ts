import Taro from '@tarojs/taro'
import { PlayerProfile } from './models'

const HOST_KEY = 'vp.server.host'
const PORT_KEY = 'vp.server.port'
const TLS_KEY = 'vp.server.tls'

export interface ServerConfig {
  host: string
  port: number
  useTLS: boolean
}

export const DEFAULT_SERVER_CONFIG: ServerConfig = {
  host: '49.235.23.27',
  port: 18421,
  useTLS: false
}

export function loadServerConfig(): ServerConfig {
  try {
    const host = Taro.getStorageSync(HOST_KEY) as string
    const port = Taro.getStorageSync(PORT_KEY) as number
    const useTLS = Taro.getStorageSync(TLS_KEY) as boolean | ''
    return {
      host: host && host.trim() ? host.trim() : DEFAULT_SERVER_CONFIG.host,
      port: typeof port === 'number' && port > 0 ? port : DEFAULT_SERVER_CONFIG.port,
      useTLS: typeof useTLS === 'boolean' ? useTLS : DEFAULT_SERVER_CONFIG.useTLS
    }
  } catch {
    return { ...DEFAULT_SERVER_CONFIG }
  }
}

export function saveServerConfig(cfg: ServerConfig): void {
  try {
    Taro.setStorageSync(HOST_KEY, cfg.host.trim())
    Taro.setStorageSync(PORT_KEY, cfg.port)
    Taro.setStorageSync(TLS_KEY, cfg.useTLS)
  } catch {
    // ignore storage errors
  }
}

export function getHttpBaseUrl(cfg: ServerConfig): string {
  const scheme = cfg.useTLS ? 'https' : 'http'
  const omitPort = (cfg.useTLS && cfg.port === 443) || (!cfg.useTLS && cfg.port === 80)
  return omitPort ? `${scheme}://${cfg.host}` : `${scheme}://${cfg.host}:${cfg.port}`
}

export function getWebSocketUrl(cfg: ServerConfig, roomCode: String, profile: PlayerProfile): string {
  const scheme = cfg.useTLS ? 'wss' : 'ws'
  const omitPort = (cfg.useTLS && cfg.port === 443) || (!cfg.useTLS && cfg.port === 80)
  const origin = omitPort ? `${scheme}://${cfg.host}` : `${scheme}://${cfg.host}:${cfg.port}`
  const query = [
    `room=${encodeURIComponent(String(roomCode))}`,
    `playerId=${encodeURIComponent(profile.id)}`,
    `name=${encodeURIComponent(profile.nickname)}`,
    `avatar=${encodeURIComponent(profile.avatarId)}`
  ].join('&')
  return `${origin}/ws?${query}`
}
