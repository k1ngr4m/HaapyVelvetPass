import { ReactNode } from 'react'
import { Button, Text, View } from '@tarojs/components'
import { getAvatarOption } from '../core/games'
import { VPHaptics } from '../core/haptics'

export function VPLuxuryCard({
  children,
  highlightBorder = false,
  className = ''
}: {
  children: ReactNode
  highlightBorder?: boolean
  className?: string
}) {
  return (
    <View className={`vp-card ${highlightBorder ? 'vp-card--highlight' : ''} ${className}`}>
      {children}
    </View>
  )
}

export function VPPrimaryButton({
  title,
  icon,
  disabled = false,
  loading = false,
  onClick,
  openType
}: {
  title: string
  icon?: string
  disabled?: boolean
  loading?: boolean
  onClick?: () => void
  openType?: 'share'
}) {
  const isDisabled = disabled || loading

  const handleTap = () => {
    if (isDisabled) return
    VPHaptics.medium()
    onClick?.()
  }

  return (
    <Button
      className={`vp-btn-primary ${isDisabled ? 'vp-btn-primary--disabled' : ''}`}
      disabled={isDisabled}
      openType={openType}
      onClick={handleTap}
    >
      {icon && !loading ? <Text>{icon}</Text> : null}
      <Text>{loading ? '处理中...' : title}</Text>
    </Button>
  )
}

export function VPSecondaryButton({
  title,
  icon,
  tint,
  onClick,
  openType
}: {
  title: string
  icon?: string
  tint?: string
  onClick?: () => void
  openType?: 'share'
}) {
  const handleTap = () => {
    VPHaptics.light()
    onClick?.()
  }

  return (
    <Button
      className='vp-btn-secondary'
      style={tint ? { color: tint, borderColor: `${tint}55` } : undefined}
      openType={openType}
      onClick={handleTap}
    >
      {icon ? <Text>{icon}</Text> : null}
      <Text>{title}</Text>
    </Button>
  )
}

export function VPStatusPill({
  text,
  dotColor = '#3D8B6E',
  textColor
}: {
  text: string
  dotColor?: string
  textColor?: string
}) {
  return (
    <View className='vp-pill'>
      <View className='vp-pill__dot' style={{ backgroundColor: dotColor }} />
      <Text className='vp-pill__text' style={textColor ? { color: textColor } : undefined}>
        {text}
      </Text>
    </View>
  )
}

export function VPAvatarView({
  avatarId,
  size = 42,
  showGoldRing = false
}: {
  avatarId: string
  size?: number
  showGoldRing?: boolean
}) {
  const opt = getAvatarOption(avatarId)
  return (
    <View
      className='vp-avatar'
      style={{
        width: `${size}px`,
        height: `${size}px`,
        background: `linear-gradient(135deg, ${opt.tint}40 0%, var(--vp-bg-elevated, #1A1D26) 100%)`,
        border: showGoldRing
          ? '2px solid var(--vp-gold-primary, #D4AF6A)'
          : `1px solid ${opt.tint}66`
      }}
    >
      <Text
        style={{
          fontSize: `${Math.round(size * 0.44)}px`,
          color: opt.tint,
          fontWeight: 600,
          lineHeight: 1
        }}
      >
        {opt.glyph}
      </Text>
    </View>
  )
}

export function VPToastBanner({
  message,
  onClose
}: {
  message: string | null
  onClose: () => void
}) {
  if (!message) return null
  return (
    <View className='vp-toast' onClick={onClose}>
      <Text>{message}</Text>
      <Text style={{ marginLeft: '12px', opacity: 0.85 }}>✕</Text>
    </View>
  )
}
