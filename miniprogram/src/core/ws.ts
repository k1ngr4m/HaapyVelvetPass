import Taro from '@tarojs/taro'
import { RoomMessageType, WireEnvelope } from './models'

export type WSEvent =
  | { type: 'connected' }
  | { type: 'message'; data: string }
  | { type: 'disconnected'; reason?: string }

export class RoomWebSocketClient {
  private socketTask: Taro.SocketTask | null = null
  private heartbeatTimer: ReturnType<typeof setInterval> | null = null
  private isManuallyClosed = false
  public onEvent: ((event: WSEvent) => void) | null = null

  public connect(url: string): void {
    this.disconnect()
    this.isManuallyClosed = false

    Taro.connectSocket({
      url,
      fail: (err) => {
        if (!this.isManuallyClosed) {
          this.onEvent?.({
            type: 'disconnected',
            reason: err?.errMsg || '无法建立实时连接'
          })
        }
      }
    }).then((task) => {
      if (this.isManuallyClosed) {
        try {
          task.close({ code: 1000, reason: 'manual' })
        } catch {
          // ignore
        }
        return
      }

      this.socketTask = task

      task.onOpen(() => {
        if (this.socketTask !== task) return
        this.startHeartbeat()
        this.onEvent?.({ type: 'connected' })
      })

      task.onMessage((res) => {
        if (this.socketTask !== task) return
        const text = typeof res.data === 'string' ? res.data : ''
        if (text) {
          this.onEvent?.({ type: 'message', data: text })
        }
      })

      task.onClose((res) => {
        if (this.socketTask !== task) return
        this.stopHeartbeat()
        this.socketTask = null
        if (!this.isManuallyClosed) {
          this.onEvent?.({
            type: 'disconnected',
            reason: res?.reason || '与房间的连接已断开'
          })
        }
      })

      task.onError((err) => {
        if (this.socketTask !== task) return
        this.stopHeartbeat()
        this.socketTask = null
        if (!this.isManuallyClosed) {
          this.onEvent?.({
            type: 'disconnected',
            reason: err?.errMsg || '网络连接异常'
          })
        }
      })
    }).catch((err) => {
      if (!this.isManuallyClosed) {
        this.onEvent?.({
          type: 'disconnected',
          reason: err?.message || '连接初始化失败'
        })
      }
    })
  }

  public disconnect(): void {
    this.isManuallyClosed = true
    this.stopHeartbeat()
    if (this.socketTask) {
      const task = this.socketTask
      this.socketTask = null
      try {
        task.close({ code: 1000, reason: 'client_leave' })
      } catch {
        // ignore
      }
    }
  }

  public send<T>(type: string, payload?: T): void {
    if (!this.socketTask) return
    const envelope: WireEnvelope<T> = {
      type,
      payload,
      ts: Date.now()
    }
    try {
      this.socketTask.send({
        data: JSON.stringify(envelope)
      })
    } catch {
      // ignore send errors on closing socket
    }
  }

  private startHeartbeat(): void {
    this.stopHeartbeat()
    this.heartbeatTimer = setInterval(() => {
      this.send(RoomMessageType.ping)
    }, 20000)
  }

  private stopHeartbeat(): void {
    if (this.heartbeatTimer) {
      clearInterval(this.heartbeatTimer)
      this.heartbeatTimer = null
    }
  }
}
