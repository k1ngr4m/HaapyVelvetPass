import Taro from '@tarojs/taro'
import { useCallback, useEffect, useRef, useState } from 'react'
import { AvalonVoiceCue } from './models'

/**
 * 语音上帝（对标 iOS AvalonVoiceGod）
 *
 * 微信小程序没有内置离线 TTS，此处采用跨端自适应策略：
 * 1. H5 环境：自动调用浏览器 Web Speech API (speechSynthesis) 朗读；
 * 2. 微信小程序环境：按台词节奏驱动逐句字幕高亮；若后续配置静态 MP3 音频映射表或接入微信同声传译插件 (WechatSI)，
 *    可直接通过 innerAudioContext 播报，且已开启 obeyMuteSwitch: false 确保静音键下也能外放。
 */
export function useVoiceGod() {
  const [isMuted, setIsMutedState] = useState(false)
  const [isSpeaking, setIsSpeaking] = useState(false)
  const [currentLine, setCurrentLine] = useState('')
  const [activeCueId, setActiveCueId] = useState(0)

  const lastCueIdRef = useRef<number>(0)
  const lastCueTextRef = useRef<string>('')
  const generationRef = useRef<number>(0)
  const timersRef = useRef<Array<ReturnType<typeof setTimeout>>>([])
  const mutedRef = useRef(false)

  useEffect(() => {
    // 微信小程序：允许在静音开关开启时外放语音
    if (Taro.getEnv() === Taro.ENV_TYPE.WEAPP && typeof Taro.setInnerAudioOption === 'function') {
      try {
        Taro.setInnerAudioOption({ obeyMuteSwitch: false })
      } catch {
        // ignore
      }
    }
  }, [])

  const stopSpeaking = useCallback(() => {
    generationRef.current += 1
    timersRef.current.forEach((t) => clearTimeout(t))
    timersRef.current = []

    if (typeof window !== 'undefined' && 'speechSynthesis' in window) {
      try {
        window.speechSynthesis.cancel()
      } catch {
        // ignore
      }
    }

    setIsSpeaking(false)
    setCurrentLine('')
  }, [])

  const speakSequence = useCallback(
    (lines: string[], cueId?: number) => {
      stopSpeaking()
      if (typeof cueId === 'number') {
        setActiveCueId(cueId)
      }
      if (!lines.length || mutedRef.current) return

      const gen = generationRef.current
      setIsSpeaking(true)
      setCurrentLine(lines[0] || '')

      // H5 环境下尝试使用原生 Web Speech API
      if (typeof window !== 'undefined' && 'speechSynthesis' in window) {
        try {
          lines.forEach((line, idx) => {
            const utter = new SpeechSynthesisUtterance(line)
            utter.lang = 'zh-CN'
            utter.rate = 0.92
            utter.pitch = 0.96
            utter.onstart = () => {
              if (generationRef.current !== gen) return
              setIsSpeaking(true)
              setCurrentLine(line)
            }
            utter.onend = () => {
              if (generationRef.current !== gen) return
              if (idx === lines.length - 1) {
                setIsSpeaking(false)
                setCurrentLine('')
              }
            }
            window.speechSynthesis.speak(utter)
          })
          return
        } catch {
          // fallback to subtitle pacing
        }
      }

      // 小程序端：按台词长度与停顿节奏逐句播报字幕（可在此接入预录音频 / WechatSI 插件）
      let delayMs = 200
      lines.forEach((line, idx) => {
        const startTimer = setTimeout(() => {
          if (mutedRef.current || generationRef.current !== gen) return
          setIsSpeaking(true)
          setCurrentLine(line)
        }, delayMs)
        timersRef.current.push(startTimer)

        const readDuration = Math.max(2200, Math.min(5200, line.length * 190))
        delayMs += readDuration + (lines.length > 1 ? 1400 : 400)

        if (idx === lines.length - 1) {
          const endTimer = setTimeout(() => {
            if (generationRef.current !== gen) return
            setIsSpeaking(false)
            setCurrentLine('')
          }, delayMs)
          timersRef.current.push(endTimer)
        }
      })
    },
    [stopSpeaking]
  )

  const handleCue = useCallback(
    (cue?: AvalonVoiceCue) => {
      if (!cue) return
      if (cue.id === lastCueIdRef.current && cue.text === lastCueTextRef.current) return
      lastCueIdRef.current = cue.id
      lastCueTextRef.current = cue.text
      setActiveCueId(cue.id)
      if (mutedRef.current) {
        stopSpeaking()
        return
      }

      if (cue.sequence && cue.sequence.length > 0) {
        speakSequence(cue.sequence, cue.id)
      } else if (cue.text) {
        speakSequence([cue.text], cue.id)
      } else {
        stopSpeaking()
      }
    },
    [speakSequence, stopSpeaking]
  )

  const replay = useCallback(
    (lines: string[]) => {
      if (!lines || !lines.length) return
      mutedRef.current = false
      setIsMutedState(false)
      speakSequence(lines)
    },
    [speakSequence]
  )

  const toggleMute = useCallback(() => {
    const next = !mutedRef.current
    mutedRef.current = next
    setIsMutedState(next)
    if (next) {
      stopSpeaking()
    }
  }, [stopSpeaking])

  useEffect(() => {
    return () => {
      stopSpeaking()
    }
  }, [stopSpeaking])

  return {
    isMuted,
    isSpeaking,
    currentLine,
    activeCueId,
    handleCue,
    replay,
    stopSpeaking,
    toggleMute
  }
}
