import Taro from '@tarojs/taro'

/**
 * 触觉反馈封装（对标 iOS VPHaptics）
 */
export const VPHaptics = {
  light() {
    try {
      Taro.vibrateShort({ type: 'light' })
    } catch {
      // H5 / 模拟器不支持时静默忽略
    }
  },
  medium() {
    try {
      Taro.vibrateShort({ type: 'medium' })
    } catch {
      // ignore
    }
  },
  success() {
    try {
      Taro.vibrateShort({ type: 'medium' })
    } catch {
      // ignore
    }
  },
  warning() {
    try {
      Taro.vibrateShort({ type: 'heavy' })
    } catch {
      // ignore
    }
  },
  error() {
    try {
      Taro.vibrateLong()
    } catch {
      // ignore
    }
  }
}
