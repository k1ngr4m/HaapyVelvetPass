import { PropsWithChildren } from 'react'
import { useDidShow } from '@tarojs/taro'
import { sessionStore } from './core/sessionStore'
import { applyNativeThemeChrome } from './core/theme'
import './app.scss'

export default function App({ children }: PropsWithChildren) {
  useDidShow(() => {
    applyNativeThemeChrome(sessionStore.getSnapshot().themeMode)
    sessionStore.reconnectIfNeeded()
  })

  return children
}
