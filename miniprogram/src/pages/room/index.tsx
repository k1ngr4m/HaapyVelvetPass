import { useEffect } from 'react'
import Taro, { useDidShow, useShareAppMessage, useUnload } from '@tarojs/taro'
import { View } from '@tarojs/components'
import { AvalonStageView } from '../../components/AvalonStageView'
import { FoolKillerStageView } from '../../components/FoolKillerStageView'
import { RoomWaitingView } from '../../components/RoomWaitingView'
import { VPToastBanner } from '../../components/VPComponents'
import { AvalonGameState, FoolKillerGameState } from '../../core/models'
import { sessionStore, useSession } from '../../core/sessionStore'
import { applyNativeThemeChrome, themeClassName } from '../../core/theme'
import './index.scss'

export default function RoomPage() {
  const session = useSession()
  const room = session.roomState
  const game = session.gameState
  const isPlaying = room?.status === 'playing'
  const isHost = Boolean(room && room.hostId === session.profile.id)

  // 对局中保持屏幕常亮，避免线下桌游黑屏断连
  useEffect(() => {
    if (Taro.getEnv() === Taro.ENV_TYPE.WEAPP && typeof Taro.setKeepScreenOn === 'function') {
      try {
        Taro.setKeepScreenOn({ keepScreenOn: true })
      } catch {
        // ignore
      }
    }
    return () => {
      if (Taro.getEnv() === Taro.ENV_TYPE.WEAPP && typeof Taro.setKeepScreenOn === 'function') {
        try {
          Taro.setKeepScreenOn({ keepScreenOn: false })
        } catch {
          // ignore
        }
      }
    }
  }, [])

  // 切回前台时自动重连并同步主题导航栏
  useDidShow(() => {
    applyNativeThemeChrome(sessionStore.getSnapshot().themeMode)
    sessionStore.reconnectIfNeeded()
  })

  // 如果房间被解散或被踢，返回大厅
  useEffect(() => {
    if (!session.activeRoomCode && !room && session.connectionStatus.state === 'idle') {
      Taro.navigateBack({
        fail: () => {
          Taro.reLaunch({ url: '/pages/lobby/index' })
        }
      })
    }
  }, [session.activeRoomCode, room, session.connectionStatus.state])

  // 页面卸载时确保释放连接
  useUnload(() => {
    sessionStore.leaveRoom()
  })

  useShareAppMessage(() => {
    const code = room?.roomCode || session.activeRoomCode || ''
    const gameName = room?.gameMeta.name || '阿瓦隆'
    return {
      title: `快来加入我的「${gameName}」牌桌！房间号 ${code}`,
      path: code ? `/pages/lobby/index?room=${code}` : '/pages/lobby/index'
    }
  })

  const handleLeave = () => {
    sessionStore.leaveRoom()
    Taro.navigateBack({
      fail: () => {
        Taro.reLaunch({ url: '/pages/lobby/index' })
      }
    })
  }

  const pageAccentClass = (() => {
    if (!isPlaying || !game) return ''
    if (game.phase === 'assassination') return 'vp-page--evil'
    if (game.phase === 'lady_of_lake') return 'vp-page--good'
    if (game.phase === 'game_over') {
      return game.winner === 'good' ? 'vp-page--good' : 'vp-page--evil'
    }
    return ''
  })()

  return (
    <View className={`vp-page ${themeClassName(session.themeMode)} ${pageAccentClass}`}>
      <VPToastBanner
        message={session.toastError}
        onClose={() => sessionStore.clearToastError()}
      />

      {isPlaying ? (
        room?.gameId === 'fool_killer' ? (
          <FoolKillerStageView
            state={game && game.gameId === 'fool_killer' ? (game as FoolKillerGameState) : null}
            profile={session.profile}
            isHost={isHost}
          />
        ) : (
          <AvalonStageView
            state={game && game.gameId === 'avalon' ? (game as AvalonGameState) : null}
            profile={session.profile}
            isHost={isHost}
          />
        )
      ) : (
        <RoomWaitingView
          room={room}
          profile={session.profile}
          connectionStatus={session.connectionStatus}
          onLeave={handleLeave}
        />
      )}
    </View>
  )
}
