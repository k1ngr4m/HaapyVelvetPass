// 头像徽章与游戏目录定义（对标 iOS VPAvatarOption 与 GameRegistry）

export interface AvatarOption {
  id: string
  glyph: string
  label: string
  tint: string
}

export const AVATAR_OPTIONS: AvatarOption[] = [
  { id: 'crown', glyph: '♛', label: '王冠', tint: '#D4AF6A' },
  { id: 'shield', glyph: '⛨', label: '圣盾', tint: '#5B8FB9' },
  { id: 'moon', glyph: '☾', label: '星月', tint: '#9E84C9' },
  { id: 'flame', glyph: '✦', label: '赤焰', tint: '#C85A53' },
  { id: 'spade', glyph: '♠', label: '黑桃', tint: '#C4B69C' },
  { id: 'diamond', glyph: '♦', label: '方片', tint: '#D48A6A' },
  { id: 'eye', glyph: '◉', label: '先知', tint: '#4E9A8E' },
  { id: 'bolt', glyph: '⚡', label: '雷霆', tint: '#E0B85C' },
  { id: 'leaf', glyph: '❖', label: '翡翠', tint: '#5A9E78' },
  { id: 'wand', glyph: '✧', label: '秘法', tint: '#8F7FD1' },
  { id: 'hourglass', glyph: '⌛', label: '沙漏', tint: '#B89365' },
  { id: 'dice', glyph: '⚅', label: '骰王', tint: '#A86B7C' }
]

export function getAvatarOption(id: string): AvatarOption {
  return AVATAR_OPTIONS.find((item) => item.id === id) || AVATAR_OPTIONS[0]
}

export interface GameDescriptor {
  id: string
  name: string
  englishName: string
  tagline: string
  minPlayers: number
  maxPlayers: number
  recommendedMin: number
  recommendedMax: number
  durationText: string
  glyph: string
  accentColor: string
  status: 'playable' | 'comingSoon'
  highlights: string[]
}

export const GAME_CATALOG: GameDescriptor[] = [
  {
    id: 'avalon',
    name: '阿瓦隆',
    englishName: 'The Resistance: Avalon',
    tagline: '暗夜推理 · 语音上帝主持 · 5–10 人经典阵营对抗',
    minPlayers: 5,
    maxPlayers: 10,
    recommendedMin: 6,
    recommendedMax: 8,
    durationText: '20–40 分钟',
    glyph: '⛨',
    accentColor: '#D4AF6A',
    status: 'playable',
    highlights: ['语音上帝自动主持', '服务端私有发牌', '支持 5–10 人与湖中仙女']
  },
  {
    id: 'fool_killer',
    name: '笨蛋杀手',
    englishName: 'Fool Killer',
    tagline: '双盲接头 · 暗号暗杀 · 4–10 人爆笑聚会推理',
    minPlayers: 4,
    maxPlayers: 10,
    recommendedMin: 5,
    recommendedMax: 8,
    durationText: '10–20 分钟',
    glyph: '🎭',
    accentColor: '#D46A5A',
    status: 'playable',
    highlights: ['老板与杀手双盲暗号接头', '误杀老板好人立胜', '防偷窥掩护 + 语音上帝']
  },
  {
    id: 'werewolf_preview',
    name: '暗夜狼人杀',
    englishName: 'Nocturne Werewolf',
    tagline: 'AI 法官自动主持夜晚睁眼与警长竞选',
    minPlayers: 6,
    maxPlayers: 12,
    recommendedMin: 8,
    recommendedMax: 12,
    durationText: '30–50 分钟',
    glyph: '☾',
    accentColor: '#8F7FD1',
    status: 'comingSoon',
    highlights: ['全自动语音法官', '自定义板子']
  },
  {
    id: 'undercover_preview',
    name: '谁是卧底',
    englishName: 'Hidden Word',
    tagline: '海量词库自动发词，聚会破冰神器',
    minPlayers: 4,
    maxPlayers: 12,
    recommendedMin: 5,
    recommendedMax: 8,
    durationText: '10–15 分钟',
    glyph: '◉',
    accentColor: '#4E9A8E',
    status: 'comingSoon',
    highlights: ['3 秒极速开局', '支持白板角色']
  }
]

/**
 * 从扫码内容或文本中提取 6 位房间码（对标 iOS QRScannerView.extractRoomCode）
 */
export function extractRoomCode(raw: string): string {
  const trimmed = (raw || '').trim()
  const match = trimmed.match(/[?&]room=([A-Za-z0-9]{4,8})/i)
  if (match && match[1]) {
    return match[1].toUpperCase()
  }
  return trimmed
    .toUpperCase()
    .replace(/[^A-Z0-9]/g, '')
    .slice(0, 6)
}
