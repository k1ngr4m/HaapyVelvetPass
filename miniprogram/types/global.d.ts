declare module '*.scss' {
  const content: Record<string, string>
  export default content
}
declare module '*.css' {
  const content: Record<string, string>
  export default content
}
declare module '*.png'
declare module '*.svg'

declare const __APP_VERSION__: string
declare const __BUILD_TIME__: string
