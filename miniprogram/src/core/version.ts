import Taro from '@tarojs/taro'

export type MiniProgramEnvVersion = 'develop' | 'trial' | 'release' | 'web'

export interface ClientVersionInfo {
  version: string
  buildTime: string
  envVersion: MiniProgramEnvVersion
  releaseVersion?: string
}

const COMPILED_VERSION =
  typeof __APP_VERSION__ !== 'undefined' && __APP_VERSION__ ? __APP_VERSION__ : '0.1.0'

const COMPILED_BUILD_TIME =
  typeof __BUILD_TIME__ !== 'undefined' && __BUILD_TIME__ ? __BUILD_TIME__ : 'unknown'

export const APP_VERSION = COMPILED_VERSION
export const BUILD_TIME = COMPILED_BUILD_TIME

export function getClientVersionInfo(): ClientVersionInfo {
  let envVersion: MiniProgramEnvVersion = 'web'
  let releaseVersion: string | undefined

  if (process.env.TARO_ENV === 'weapp') {
    envVersion = 'develop'
    try {
      const accountInfo = Taro.getAccountInfoSync?.()
      const mp = accountInfo?.miniProgram
      if (mp?.envVersion === 'develop' || mp?.envVersion === 'trial' || mp?.envVersion === 'release') {
        envVersion = mp.envVersion
      }
      if (mp?.version) {
        releaseVersion = mp.version
      }
    } catch {
      // Ignore environments where getAccountInfoSync is unavailable
    }
  }

  return {
    version: releaseVersion || COMPILED_VERSION,
    buildTime: COMPILED_BUILD_TIME,
    envVersion,
    releaseVersion
  }
}

export function formatClientVersion(): string {
  const info = getClientVersionInfo()
  if (info.envVersion === 'develop') {
    return `v${info.version} (dev)`
  }
  if (info.envVersion === 'trial') {
    return `v${info.version} (trial)`
  }
  return `v${info.version}`
}
