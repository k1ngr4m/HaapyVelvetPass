import Taro from '@tarojs/taro'

export type ThemeMode = 'dark' | 'light'

const THEME_STORAGE_KEY = 'vp.appearance.mode'

export function loadThemeMode(): ThemeMode {
  try {
    const saved = Taro.getStorageSync(THEME_STORAGE_KEY)
    if (saved === 'light' || saved === 'dark') {
      return saved
    }
  } catch {
    // ignore storage errors
  }
  return 'dark'
}

export function saveThemeMode(mode: ThemeMode): void {
  try {
    Taro.setStorageSync(THEME_STORAGE_KEY, mode)
  } catch {
    // ignore storage errors
  }
}

export function themeClassName(mode: ThemeMode): string {
  return mode === 'light' ? 'vp-theme-light' : 'vp-theme-dark'
}

export function applyNativeThemeChrome(mode: ThemeMode): void {
  const isLight = mode === 'light'
  const bg = isLight ? '#F6F3EC' : '#0A0B0E'
  const frontColor = isLight ? '#000000' : '#ffffff'

  if (typeof Taro.setNavigationBarColor === 'function') {
    try {
      Taro.setNavigationBarColor({
        frontColor,
        backgroundColor: bg,
        animation: {
          duration: 220,
          timingFunc: 'easeInOut'
        }
      })
    } catch {
      // ignore in unsupported environments
    }
  }

  if (Taro.getEnv() === Taro.ENV_TYPE.WEAPP && typeof Taro.setBackgroundColor === 'function') {
    try {
      Taro.setBackgroundColor({
        backgroundColor: bg,
        backgroundColorTop: bg,
        backgroundColorBottom: bg
      })
    } catch {
      // ignore
    }
  }

  if (typeof document !== 'undefined') {
    try {
      document.documentElement.setAttribute('data-theme', mode)
      if (document.body) {
        document.body.style.backgroundColor = bg
      }
    } catch {
      // ignore
    }
  }
}
