import { PropsWithChildren } from 'react'
import { useDidShow } from '@tarojs/taro'
import { sessionStore } from './core/sessionStore'
import './app.scss'

export default function App({ children }: PropsWithChildren) {
  useDidShow(() => {
    sessionStore.reconnectIfNeeded()
  })

  return children
}
