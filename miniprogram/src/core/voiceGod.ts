import Taro from '@tarojs/taro'
import { useCallback, useEffect, useRef, useState } from 'react'
import { getHttpBaseUrl, loadServerConfig } from './config'
import { AvalonVoiceCue } from './models'

const MAX_CACHED_CLIPS = 16
const REMOTE_TIMEOUT_MS = 12000

/**
 * 语音上帝（对标 iOS AvalonVoiceGod）
 *
 * 优先播放服务端代理的 MiniMax TTS MP3 音频（按 cueId + lineIndex 拉取并预加载下一句）；
 * 若服务端未配置 Key、超时或播放失败，则自动无感降级：
 * 1. H5 环境：回退至浏览器 Web Speech API (speechSynthesis)；
 * 2. 微信小程序环境：回退至按台词节奏驱动的逐句字幕高亮。
 */
export function useVoiceGod(roomCode?: string) {
  const [isMuted, setIsMutedState] = useState(false)
  const [isSpeaking, setIsSpeaking] = useState(false)
  const [currentLine, setCurrentLine] = useState('')
  const [activeCueId, setActiveCueId] = useState(0)

  const roomCodeRef = useRef<string>(roomCode || '')
  const lastCueIdRef = useRef<number>(0)
  const lastCueTextRef = useRef<string>('')
  const generationRef = useRef<number>(0)
  const mutedRef = useRef(false)

  const timersRef = useRef<Array<ReturnType<typeof setTimeout>>>([])
  const activeInnerAudioRef = useRef<Taro.InnerAudioContext | null>(null)
  const activeHtmlAudioRef = useRef<HTMLAudioElement | null>(null)
  const activeObjectUrlRef = useRef<string | null>(null)
  const activeTempFileRef = useRef<string | null>(null)
  const activeResolveRef = useRef<(() => void) | null>(null)

  const audioCacheRef = useRef<Map<string, ArrayBuffer>>(new Map())
  const inFlightRef = useRef<Map<string, Promise<ArrayBuffer | null>>>(new Map())

  const normalizedRoomCode = (roomCode || '').trim()
  if (normalizedRoomCode && normalizedRoomCode !== roomCodeRef.current) {
    roomCodeRef.current = normalizedRoomCode
    audioCacheRef.current.clear()
    inFlightRef.current.clear()
  }

  useEffect(() => {
    if (Taro.getEnv() === Taro.ENV_TYPE.WEAPP && typeof Taro.setInnerAudioOption === 'function') {
      try {
        Taro.setInnerAudioOption({ obeyMuteSwitch: false })
      } catch {
        // ignore
      }
    }
  }, [])

  const unlinkTempFile = useCallback((filePath: string | null) => {
    if (!filePath || Taro.getEnv() !== Taro.ENV_TYPE.WEAPP) return
    try {
      const fs = Taro.getFileSystemManager()
      fs.unlink({
        filePath,
        fail: () => {
          // ignore cleanup failure
        }
      })
    } catch {
      // ignore
    }
  }, [])

  const cleanupActivePlayback = useCallback(() => {
    timersRef.current.forEach((t) => clearTimeout(t))
    timersRef.current = []

    if (activeInnerAudioRef.current) {
      try {
        activeInnerAudioRef.current.stop()
        activeInnerAudioRef.current.destroy()
      } catch {
        // ignore
      }
      activeInnerAudioRef.current = null
    }

    if (activeTempFileRef.current) {
      unlinkTempFile(activeTempFileRef.current)
      activeTempFileRef.current = null
    }

    if (activeHtmlAudioRef.current) {
      try {
        activeHtmlAudioRef.current.pause()
        activeHtmlAudioRef.current.src = ''
      } catch {
        // ignore
      }
      activeHtmlAudioRef.current = null
    }

    if (activeObjectUrlRef.current && typeof URL !== 'undefined') {
      try {
        URL.revokeObjectURL(activeObjectUrlRef.current)
      } catch {
        // ignore
      }
      activeObjectUrlRef.current = null
    }

    if (typeof window !== 'undefined' && 'speechSynthesis' in window) {
      try {
        window.speechSynthesis.cancel()
      } catch {
        // ignore
      }
    }

    if (activeResolveRef.current) {
      const resolve = activeResolveRef.current
      activeResolveRef.current = null
      resolve()
    }
  }, [unlinkTempFile])

  const stopSpeaking = useCallback(() => {
    generationRef.current += 1
    cleanupActivePlayback()
    setIsSpeaking(false)
    setCurrentLine('')
  }, [cleanupActivePlayback])

  const sleepCancellable = useCallback((ms: number, gen: number): Promise<void> => {
    return new Promise((resolve) => {
      if (generationRef.current !== gen || mutedRef.current) {
        resolve()
        return
      }
      const finish = () => {
        if (activeResolveRef.current === finish) {
          activeResolveRef.current = null
        }
        resolve()
      }
      activeResolveRef.current = finish
      const t = setTimeout(finish, ms)
      timersRef.current.push(t)
    })
  }, [])

  const buildTtsUrl = useCallback((cueId: number, lineIndex: number): string | null => {
    const code = roomCodeRef.current
    if (!code || cueId <= 0 || lineIndex < 0) return null
    const base = getHttpBaseUrl(loadServerConfig())
    return `${base}/api/v1/rooms/${encodeURIComponent(code)}/tts?cue=${cueId}&line=${lineIndex}`
  }, [])

  const storeAudioCache = useCallback((key: string, data: ArrayBuffer) => {
    const cache = audioCacheRef.current
    if (cache.has(key)) {
      cache.delete(key)
    }
    cache.set(key, data)
    while (cache.size > MAX_CACHED_CLIPS) {
      const oldestKey = cache.keys().next().value
      if (oldestKey !== undefined) {
        cache.delete(oldestKey)
      } else {
        break
      }
    }
  }, [])

  const fetchRemoteAudio = useCallback(
    (cueId: number, lineIndex: number): Promise<ArrayBuffer | null> => {
      const code = roomCodeRef.current
      const url = buildTtsUrl(cueId, lineIndex)
      if (!code || !url) return Promise.resolve(null)

      const key = `${code}:${cueId}:${lineIndex}`
      const cached = audioCacheRef.current.get(key)
      if (cached) {
        return Promise.resolve(cached)
      }

      const existing = inFlightRef.current.get(key)
      if (existing) {
        return existing
      }

      const reqPromise: Promise<ArrayBuffer | null> = (async () => {
        try {
          if (Taro.getEnv() === Taro.ENV_TYPE.WEAPP) {
            const res = await Taro.request<ArrayBuffer>({
              url,
              method: 'GET',
              responseType: 'arraybuffer',
              timeout: REMOTE_TIMEOUT_MS
            })
            if (res.statusCode === 200 && res.data && (res.data as ArrayBuffer).byteLength > 0) {
              storeAudioCache(key, res.data)
              return res.data
            }
            return null
          }

          if (typeof fetch !== 'undefined') {
            const controller = typeof AbortController !== 'undefined' ? new AbortController() : null
            const timer = controller ? setTimeout(() => controller.abort(), REMOTE_TIMEOUT_MS) : null
            try {
              const resp = await fetch(url, {
                method: 'GET',
                signal: controller?.signal
              })
              if (!resp.ok) return null
              const buf = await resp.arrayBuffer()
              if (buf.byteLength > 0) {
                storeAudioCache(key, buf)
                return buf
              }
              return null
            } finally {
              if (timer) clearTimeout(timer)
            }
          }
          return null
        } catch {
          return null
        } finally {
          inFlightRef.current.delete(key)
        }
      })()

      inFlightRef.current.set(key, reqPromise)
      return reqPromise
    },
    [buildTtsUrl, storeAudioCache]
  )

  const playWeappAudioBuffer = useCallback(
    (buffer: ArrayBuffer, gen: number, lineIndex: number): Promise<boolean> => {
      return new Promise((resolve) => {
        if (generationRef.current !== gen || mutedRef.current) {
          resolve(false)
          return
        }
        const userDataPath = Taro.env?.USER_DATA_PATH
        if (!userDataPath) {
          resolve(false)
          return
        }

        const filePath = `${userDataPath}/vp_tts_${gen}_${lineIndex}_${Date.now()}.mp3`
        const fs = Taro.getFileSystemManager()
        fs.writeFile({
          filePath,
          data: buffer,
          success: () => {
            if (generationRef.current !== gen || mutedRef.current) {
              unlinkTempFile(filePath)
              resolve(false)
              return
            }
            activeTempFileRef.current = filePath
            const ctx = Taro.createInnerAudioContext()
            activeInnerAudioRef.current = ctx
            ctx.autoplay = false
            ctx.src = filePath

            let settled = false
            const done = (ok: boolean) => {
              if (settled) return
              settled = true
              if (activeResolveRef.current === cancelHandler) {
                activeResolveRef.current = null
              }
              if (activeInnerAudioRef.current === ctx) {
                activeInnerAudioRef.current = null
              }
              try {
                ctx.destroy()
              } catch {
                // ignore
              }
              if (activeTempFileRef.current === filePath) {
                activeTempFileRef.current = null
              }
              unlinkTempFile(filePath)
              resolve(ok)
            }
            const cancelHandler = () => done(false)
            activeResolveRef.current = cancelHandler

            ctx.onEnded(() => done(true))
            ctx.onError(() => done(false))
            ctx.onStop(() => done(false))

            try {
              ctx.play()
            } catch {
              done(false)
            }
          },
          fail: () => {
            resolve(false)
          }
        })
      })
    },
    [unlinkTempFile]
  )

  const playH5AudioBuffer = useCallback((buffer: ArrayBuffer, gen: number): Promise<boolean> => {
    return new Promise((resolve) => {
      if (
        generationRef.current !== gen ||
        mutedRef.current ||
        typeof Audio === 'undefined' ||
        typeof URL === 'undefined'
      ) {
        resolve(false)
        return
      }
      const blob = new Blob([buffer], { type: 'audio/mpeg' })
      const objectUrl = URL.createObjectURL(blob)
      const audio = new Audio(objectUrl)
      activeHtmlAudioRef.current = audio
      activeObjectUrlRef.current = objectUrl

      let settled = false
      const done = (ok: boolean) => {
        if (settled) return
        settled = true
        if (activeResolveRef.current === cancelHandler) {
          activeResolveRef.current = null
        }
        if (activeHtmlAudioRef.current === audio) {
          activeHtmlAudioRef.current = null
        }
        if (activeObjectUrlRef.current === objectUrl) {
          activeObjectUrlRef.current = null
        }
        try {
          URL.revokeObjectURL(objectUrl)
        } catch {
          // ignore
        }
        resolve(ok)
      }
      const cancelHandler = () => done(false)
      activeResolveRef.current = cancelHandler

      audio.onended = () => done(true)
      audio.onerror = () => done(false)

      const playPromise = audio.play()
      if (playPromise && typeof playPromise.catch === 'function') {
        playPromise.catch(() => done(false))
      }
    })
  }, [])

  const playFallbackLine = useCallback(
    (line: string, gen: number): Promise<void> => {
      if (generationRef.current !== gen || mutedRef.current) {
        return Promise.resolve()
      }

      // H5 fallback: Web Speech API
      if (
        Taro.getEnv() !== Taro.ENV_TYPE.WEAPP &&
        typeof window !== 'undefined' &&
        'speechSynthesis' in window
      ) {
        return new Promise((resolve) => {
          let settled = false
          const done = () => {
            if (settled) return
            settled = true
            if (activeResolveRef.current === done) {
              activeResolveRef.current = null
            }
            resolve()
          }
          activeResolveRef.current = done
          try {
            const utter = new SpeechSynthesisUtterance(line)
            utter.lang = 'zh-CN'
            utter.rate = 0.92
            utter.pitch = 0.96
            utter.onend = done
            utter.onerror = done
            window.speechSynthesis.speak(utter)
          } catch {
            done()
          }
        })
      }

      // WeApp fallback: subtitle pacing
      const readDuration = Math.max(2200, Math.min(5200, line.length * 190))
      return sleepCancellable(readDuration, gen)
    },
    [sleepCancellable]
  )

  const speakSequence = useCallback(
    (lines: string[], cueId?: number) => {
      stopSpeaking()
      const resolvedCueId = typeof cueId === 'number' ? cueId : activeCueId
      if (typeof cueId === 'number') {
        setActiveCueId(cueId)
      }
      if (!lines.length || mutedRef.current) return

      const gen = generationRef.current
      setIsSpeaking(true)
      setCurrentLine(lines[0] || '')

      const run = async () => {
        for (let idx = 0; idx < lines.length; idx += 1) {
          if (generationRef.current !== gen || mutedRef.current) return
          const line = lines[idx]
          setIsSpeaking(true)
          setCurrentLine(line)

          // Preload next line while current line is fetched/played
          if (idx + 1 < lines.length && resolvedCueId > 0) {
            void fetchRemoteAudio(resolvedCueId, idx + 1)
          }

          let playedRemotely = false
          if (resolvedCueId > 0 && roomCodeRef.current) {
            const audioBuf = await fetchRemoteAudio(resolvedCueId, idx)
            if (generationRef.current !== gen || mutedRef.current) return
            if (audioBuf) {
              if (Taro.getEnv() === Taro.ENV_TYPE.WEAPP) {
                playedRemotely = await playWeappAudioBuffer(audioBuf, gen, idx)
              } else {
                playedRemotely = await playH5AudioBuffer(audioBuf, gen)
              }
            }
          }

          if (!playedRemotely) {
            if (generationRef.current !== gen || mutedRef.current) return
            await playFallbackLine(line, gen)
          }

          if (generationRef.current !== gen || mutedRef.current) return
          if (idx + 1 < lines.length) {
            await sleepCancellable(playedRemotely ? 550 : 1200, gen)
          }
        }

        if (generationRef.current === gen) {
          setIsSpeaking(false)
          setCurrentLine('')
        }
      }

      void run()
    },
    [
      activeCueId,
      fetchRemoteAudio,
      playFallbackLine,
      playH5AudioBuffer,
      playWeappAudioBuffer,
      sleepCancellable,
      stopSpeaking
    ]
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
    (lines: string[], cueId?: number) => {
      if (!lines || !lines.length) return
      mutedRef.current = false
      setIsMutedState(false)
      speakSequence(lines, cueId)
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
