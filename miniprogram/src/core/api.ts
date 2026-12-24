import Taro from '@tarojs/taro'
import { getHttpBaseUrl, ServerConfig } from './config'
import {
  CreateRoomResponse,
  HealthResponse,
  PlayerProfile,
  RoomSummaryResponse
} from './models'

export class RoomAPIError extends Error {
  public readonly statusCode: number

  constructor(message: string, statusCode: number) {
    super(message)
    this.name = 'RoomAPIError'
    this.statusCode = statusCode
  }
}

async function requestJSON<T>(
  url: string,
  method: 'GET' | 'POST' = 'GET',
  data?: Record<string, unknown>
): Promise<T> {
  const res = await Taro.request({
    url,
    method,
    data,
    timeout: 8000,
    header: {
      'Content-Type': 'application/json'
    }
  })

  if (res.statusCode >= 200 && res.statusCode < 300) {
    return res.data as T
  }

  const errBody = res.data as { error?: string } | undefined
  throw new RoomAPIError(errBody?.error || `请求失败 (${res.statusCode})`, res.statusCode)
}

export const RoomAPIClient = {
  fetchHealth(config: ServerConfig): Promise<HealthResponse> {
    return requestJSON<HealthResponse>(`${getHttpBaseUrl(config)}/health`, 'GET')
  },

  createRoom(
    config: ServerConfig,
    gameId: string,
    profile: PlayerProfile,
    options?: {
      maxPlayers?: number
      gameConfig?: unknown
    }
  ): Promise<CreateRoomResponse> {
    const body: Record<string, unknown> = {
      gameId,
      hostId: profile.id,
      nickname: profile.nickname,
      avatarId: profile.avatarId
    }
    if (options?.maxPlayers) {
      body.maxPlayers = options.maxPlayers
    }
    if (options?.gameConfig !== undefined) {
      body.gameConfig = options.gameConfig
    }
    return requestJSON<CreateRoomResponse>(
      `${getHttpBaseUrl(config)}/api/v1/rooms`,
      'POST',
      body
    )
  },

  fetchRoomSummary(config: ServerConfig, code: string): Promise<RoomSummaryResponse> {
    return requestJSON<RoomSummaryResponse>(
      `${getHttpBaseUrl(config)}/api/v1/rooms/${encodeURIComponent(code)}`,
      'GET'
    )
  }
}
