import Taro from '@tarojs/taro'
import { getHttpBaseUrl, ServerConfig } from './config'
import {
  CreateRoomResponse,
  HealthResponse,
  PlayerProfile,
  RoomSummaryResponse
} from './models'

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
  throw new Error(errBody?.error || `请求失败 (${res.statusCode})`)
}

export const RoomAPIClient = {
  fetchHealth(config: ServerConfig): Promise<HealthResponse> {
    return requestJSON<HealthResponse>(`${getHttpBaseUrl(config)}/health`, 'GET')
  },

  createRoom(
    config: ServerConfig,
    gameId: string,
    profile: PlayerProfile
  ): Promise<CreateRoomResponse> {
    return requestJSON<CreateRoomResponse>(
      `${getHttpBaseUrl(config)}/api/v1/rooms`,
      'POST',
      {
        gameId,
        hostId: profile.id,
        nickname: profile.nickname,
        avatarId: profile.avatarId
      }
    )
  },

  fetchRoomSummary(config: ServerConfig, code: string): Promise<RoomSummaryResponse> {
    return requestJSON<RoomSummaryResponse>(
      `${getHttpBaseUrl(config)}/api/v1/rooms/${encodeURIComponent(code)}`,
      'GET'
    )
  }
}
