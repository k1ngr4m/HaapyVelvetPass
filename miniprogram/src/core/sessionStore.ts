import { useEffect, useState } from 'react'
import { RoomAPIClient, RoomAPIError } from './api'
import {
  DEFAULT_SERVER_CONFIG,
  getWebSocketUrl,
  loadServerConfig,
  saveServerConfig,
  ServerConfig
} from './config'
import { VPHaptics } from './haptics'
import {
  AnyGameState,
  ConnectionStatus,
  PlayerProfile,
  RoomMessageType,
  RoomPlayer,
  RoomState,
  ServerErrorPayload
} from './models'
import { loadPlayerProfile, savePlayerProfile } from './profile'
import { applyNativeThemeChrome, loadThemeMode, saveThemeMode, ThemeMode } from './theme'
import { RoomWebSocketClient, WSEvent } from './ws'

export interface SessionSnapshot {
  profile: PlayerProfile
  serverConfig: ServerConfig
  themeMode: ThemeMode
  serverOnline: boolean | null
  serverActiveRooms: number
  serverVersion: string | null
  roomState: RoomState | null
  gameState: AnyGameState | null
  connectionStatus: ConnectionStatus
  toastError: string | null
  activeRoomCode: string | null
}

type Listener = () => void

class RoomSessionStore {
  private ws = new RoomWebSocketClient()
  private listeners = new Set<Listener>()
  private snapshot: SessionSnapshot

  constructor() {
    this.snapshot = {
      profile: loadPlayerProfile(),
      serverConfig: loadServerConfig(),
      themeMode: loadThemeMode(),
      serverOnline: null,
      serverActiveRooms: 0,
      serverVersion: null,
      roomState: null,
      gameState: null,
      connectionStatus: { state: 'idle' },
      toastError: null,
      activeRoomCode: null
    }

    this.ws.onEvent = (event) => this.handleWSEvent(event)
  }

  public getSnapshot(): SessionSnapshot {
    return this.snapshot
  }

  public subscribe(listener: Listener): () => void {
    this.listeners.add(listener)
    return () => {
      this.listeners.delete(listener)
    }
  }

  private update(patch: Partial<SessionSnapshot>): void {
    this.snapshot = { ...this.snapshot, ...patch }
    this.listeners.forEach((fn) => fn())
  }

  // MARK: - Profile & Config

  public updateProfile(nickname: string, avatarId: string): void {
    const updated = savePlayerProfile({
      ...this.snapshot.profile,
      nickname,
      avatarId
    })
    this.update({ profile: updated })
  }

  public updateServerConfig(cfg: ServerConfig): void {
    saveServerConfig(cfg)
    this.update({ serverConfig: { ...cfg }, serverOnline: null })
    this.refreshServerHealth()
  }

  public resetServerConfig(): void {
    this.updateServerConfig({ ...DEFAULT_SERVER_CONFIG })
  }

  public setThemeMode(mode: ThemeMode): void {
    if (this.snapshot.themeMode === mode) return
    saveThemeMode(mode)
    applyNativeThemeChrome(mode)
    this.update({ themeMode: mode })
  }

  public clearToastError(): void {
    if (this.snapshot.toastError) {
      this.update({ toastError: null })
    }
  }

  // MARK: - Server Health

  public async refreshServerHealth(): Promise<void> {
    try {
      const health = await RoomAPIClient.fetchHealth(this.snapshot.serverConfig)
      this.update({
        serverOnline: health.status === 'ok',
        serverActiveRooms: health.activeRooms || 0,
        serverVersion: health.version || null
      })
    } catch {
      this.update({ serverOnline: false, serverVersion: null })
    }
  }

  // MARK: - Room Lifecycle

  public async createAndJoinRoom(
    gameId: string,
    options?: {
      maxPlayers?: number
      gameConfig?: unknown
    }
  ): Promise<boolean> {
    const { serverConfig, profile } = this.snapshot
    this.update({ toastError: null, connectionStatus: { state: 'connecting' } })
    try {
      const created = await RoomAPIClient.createRoom(serverConfig, gameId, profile, options)
      this.connectToRoom(created.roomCode)
      return true
    } catch (err) {
      const message = err instanceof Error ? err.message : '创建房间失败'
      this.update({
        connectionStatus: { state: 'failed', message },
        toastError: message
      })
      VPHaptics.error()
      return false
    }
  }

  public async joinRoom(rawCode: string): Promise<boolean> {
    const code = rawCode.trim().toUpperCase()
    if (code.length !== 6) {
      this.update({ toastError: '请输入完整的 6 位房间号' })
      VPHaptics.warning()
      return false
    }

    const { serverConfig } = this.snapshot
    this.update({ toastError: null, connectionStatus: { state: 'connecting' } })
    try {
      await RoomAPIClient.fetchRoomSummary(serverConfig, code)
      this.connectToRoom(code)
      return true
    } catch (err) {
      const message = err instanceof Error ? err.message : '加入房间失败'
      this.update({
        connectionStatus: { state: 'failed', message },
        toastError: message
      })
      VPHaptics.error()
      return false
    }
  }

  public leaveRoom(): void {
    this.ws.disconnect()
    this.update({
      activeRoomCode: null,
      roomState: null,
      gameState: null,
      connectionStatus: { state: 'idle' }
    })
  }

  public reconnectIfNeeded(): void {
    const { activeRoomCode, connectionStatus, serverConfig } = this.snapshot
    if (!activeRoomCode) return
    if (
      connectionStatus.state === 'connected' ||
      connectionStatus.state === 'connecting' ||
      connectionStatus.state === 'reconnecting'
    ) {
      return
    }
    const targetCode = activeRoomCode
    this.update({ connectionStatus: { state: 'reconnecting' } })
    RoomAPIClient.fetchRoomSummary(serverConfig, targetCode)
      .then(() => {
        if (this.snapshot.activeRoomCode !== targetCode) return
        this.connectToRoom(targetCode)
      })
      .catch((err) => {
        if (this.snapshot.activeRoomCode !== targetCode) return
        if (err instanceof RoomAPIError && err.statusCode === 404) {
          this.leaveRoom()
          this.update({ toastError: '房间已关闭（可能因服务端重启或超时）' })
          VPHaptics.warning()
          return
        }
        const message = err instanceof Error ? err.message : '与房间的连接已断开'
        this.update({
          connectionStatus: { state: 'failed', message }
        })
      })
  }

  // MARK: - Room Commands

  public setReady(ready: boolean): void {
    this.ws.send(RoomMessageType.playerReady, { ready })
  }

  public kickPlayer(targetPlayerId: string): void {
    this.ws.send(RoomMessageType.playerKick, { targetPlayerId })
  }

  public addBots(count = 0): void {
    this.ws.send(RoomMessageType.botAdd, { count })
  }

  public removeBot(botId?: string): void {
    this.ws.send(RoomMessageType.botRemove, botId ? { botId } : {})
  }

  public selectGame(gameId: string): void {
    this.ws.send(RoomMessageType.gameSelect, { gameId })
  }

  public updateRoomConfig(maxPlayers: number | undefined, gameConfig: unknown): void {
    this.ws.send(RoomMessageType.roomConfig, {
      maxPlayers,
      gameConfig
    })
  }

  public startGame<C>(config?: C, allowPreviewMode = false): void {
    this.ws.send(RoomMessageType.gameStart, {
      allowPreviewMode,
      config: config ?? null
    })
  }

  public returnToLobby(): void {
    this.ws.send(RoomMessageType.gameReturnLobby)
  }

  public sendGameAction<D>(action: string, data?: D): void {
    this.ws.send(RoomMessageType.gameAction, {
      action,
      data: data ?? null
    })
  }

  // MARK: - Helpers

  public currentPlayer(): RoomPlayer | undefined {
    const { roomState, profile } = this.snapshot
    return roomState?.players.find((p) => p.id === profile.id)
  }

  public isHost(): boolean {
    const { roomState, profile } = this.snapshot
    return Boolean(roomState && roomState.hostId === profile.id)
  }

  // MARK: - Internal

  private connectToRoom(code: string): void {
    const { serverConfig, profile } = this.snapshot
    const url = getWebSocketUrl(serverConfig, code, profile)
    this.update({ activeRoomCode: code })
    this.ws.connect(url)
  }

  private handleWSEvent(event: WSEvent): void {
    switch (event.type) {
      case 'connected':
        this.update({ connectionStatus: { state: 'connected' } })
        VPHaptics.success()
        break

      case 'message':
        this.decodeIncomingMessage(event.data)
        break

      case 'disconnected':
        if (this.snapshot.activeRoomCode) {
          this.update({
            connectionStatus: {
              state: 'failed',
              message: event.reason || '与房间的连接已断开'
            }
          })
        } else {
          this.update({ connectionStatus: { state: 'idle' } })
        }
        break
    }
  }

  private decodeIncomingMessage(raw: string): void {
    try {
      const env = JSON.parse(raw) as { type: string; payload?: unknown }
      switch (env.type) {
        case RoomMessageType.roomState: {
          const state = env.payload as RoomState
          if (state) {
            this.update({
              roomState: state,
              gameState: state.status === 'playing' ? this.snapshot.gameState : null
            })
          }
          break
        }

        case RoomMessageType.gameState: {
          const gameState = env.payload as AnyGameState
          if (gameState) {
            this.update({ gameState })
          }
          break
        }

        case RoomMessageType.error: {
          const err = env.payload as ServerErrorPayload
          if (err?.message) {
            this.update({ toastError: err.message })
            VPHaptics.error()
            if (err.code === 'kicked' || err.code === 'join_failed') {
              this.leaveRoom()
            }
          }
          break
        }

        case RoomMessageType.roomClosed:
          this.update({ toastError: '房间已解散' })
          this.leaveRoom()
          break

        default:
          break
      }
    } catch {
      // ignore malformed JSON
    }
  }
}

export const sessionStore = new RoomSessionStore()

export function useSession(): SessionSnapshot {
  const [snap, setSnap] = useState<SessionSnapshot>(() => sessionStore.getSnapshot())
  useEffect(() => {
    setSnap(sessionStore.getSnapshot())
    return sessionStore.subscribe(() => {
      setSnap(sessionStore.getSnapshot())
    })
  }, [])
  return snap
}
