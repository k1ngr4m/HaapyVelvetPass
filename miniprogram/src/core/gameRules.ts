// 游戏规则指南数据（与 iOS GameRulesSheet 保持一致）

export interface GameRuleRoleItem {
  name: string
  factionLabel: string
  isEvil: boolean
  description: string
}

export interface GameRuleQuestRow {
  playerCount: string
  factionSplit: string
  roundSizes: string[]
  fourthNeedsTwoFails: boolean
}

export interface GameRuleGuide {
  gameId: string
  title: string
  englishTitle: string
  metaSummary: string
  overview: string
  roles: GameRuleRoleItem[]
  flowSteps: string[]
  goodWinConditions: string[]
  evilWinConditions: string[]
  questTable: GameRuleQuestRow[]
  tips: string[]
}

const AVALON_GUIDE: GameRuleGuide = {
  gameId: 'avalon',
  title: '阿瓦隆',
  englishTitle: 'THE RESISTANCE: AVALON',
  metaSummary: '5–10 人 · 推荐 6–8 人 · 20–40 分钟',
  overview:
    '阿瓦隆是一款经典阵营推理桌游。玩家秘密分为「蓝方·亚瑟忠臣」与「红方·莫德雷德」两大阵营，围绕 5 轮任务展开提名、投票与出征博弈。',
  roles: [
    {
      name: '梅林',
      factionLabel: '蓝方',
      isEvil: false,
      description: '夜晚能看到除莫德雷德外的所有红方玩家；必须隐藏好自己，避免终局被刺客刺杀。'
    },
    {
      name: '派西维尔',
      factionLabel: '蓝方',
      isEvil: false,
      description: '夜晚能看到梅林与莫甘娜，但无法直接区分真假，需要通过发言辨认并掩护真梅林。'
    },
    {
      name: '亚瑟忠臣',
      factionLabel: '蓝方',
      isEvil: false,
      description: '没有夜晚视野的普通好人，通过逻辑推理、发言与投票找出潜伏的叛徒。'
    },
    {
      name: '刺客',
      factionLabel: '红方',
      isEvil: true,
      description: '即使蓝方先完成 3 次任务，刺客仍有最后一次机会指认并刺杀梅林，刺中即可逆转获胜。'
    },
    {
      name: '莫甘娜',
      factionLabel: '红方',
      isEvil: true,
      description: '在派西维尔视野中伪装成梅林，制造真假梅林迷雾干扰好人判断。'
    },
    {
      name: '莫德雷德',
      factionLabel: '红方',
      isEvil: true,
      description: '邪恶阵营首领，梅林在夜晚无法看到你的红方身份。'
    },
    {
      name: '奥伯伦',
      factionLabel: '红方',
      isEvil: true,
      description: '独行坏人，不与红方队友互认，红方队友也不知道你是谁，但梅林能看到你。'
    },
    {
      name: '莫德雷德爪牙',
      factionLabel: '红方',
      isEvil: true,
      description: '普通红方成员，夜晚与队友互认（不含奥伯伦），协助破坏任务。'
    }
  ],
  flowSteps: [
    '暗夜睁眼：语音上帝主持夜晚流程，玩家长按查看自己的秘密身份与夜晚视野。',
    '队长提名：当前队长根据本轮任务人数，挑选对应数量的队员组成出征小队。',
    '圆桌投票：全体玩家同时表决「赞成」或「反对」。赞成票过半则出征；否则否决计数 +1，队长顺延下一位。',
    '执行任务：出征队员秘密出牌。蓝方只能出「任务成功」，红方可选择「任务成功」或「任务失败」。',
    '任务结算与湖中仙女：只要出现规定数量的失败票（通常 1 票，7 人及以上第 4 轮需 2 票），该轮任务即失败。若开启湖中仙女，第 2/3/4 轮结束后持有者可私密查验 1 名玩家的阵营。',
    '终局刺杀：蓝方率先成功 3 轮时，若场上有刺客与梅林，进入刺杀阶段，刺客指认梅林定胜负。'
  ],
  goodWinConditions: ['率先成功完成 3 轮任务，且梅林在终局未被刺客成功刺杀。'],
  evilWinConditions: [
    '累计破坏 3 轮任务（3 轮任务失败）。',
    '同一轮任务中连续 5 次组队投票未通过，圆桌陷入混乱红方直接获胜。',
    '蓝方完成 3 轮任务后，刺客在刺杀阶段成功指认出梅林。'
  ],
  questTable: [
    { playerCount: '5人', factionSplit: '3蓝 2红', roundSizes: ['2', '3', '2', '3', '3'], fourthNeedsTwoFails: false },
    { playerCount: '6人', factionSplit: '4蓝 2红', roundSizes: ['2', '3', '4', '3', '4'], fourthNeedsTwoFails: false },
    { playerCount: '7人', factionSplit: '4蓝 3红', roundSizes: ['2', '3', '3', '4*', '4'], fourthNeedsTwoFails: true },
    { playerCount: '8人', factionSplit: '5蓝 3红', roundSizes: ['3', '4', '4', '5*', '5'], fourthNeedsTwoFails: true },
    { playerCount: '9人', factionSplit: '6蓝 3红', roundSizes: ['3', '4', '4', '5*', '5'], fourthNeedsTwoFails: true },
    { playerCount: '10人', factionSplit: '6蓝 4红', roundSizes: ['3', '4', '4', '5*', '5'], fourthNeedsTwoFails: true }
  ],
  tips: [
    '标有「*」的第 4 轮任务（7–10 人局）需要至少 2 张失败票才会判定任务失败。',
    '湖中仙女查验后会移交给被查验者，且无法重复查验曾持有过湖中仙女的玩家。',
    '任意时刻可点击顶部「我的身份」或「对局记录」回看信息。'
  ]
}

const FOOL_KILLER_GUIDE: GameRuleGuide = {
  gameId: 'fool_killer',
  title: '笨蛋杀手',
  englishTitle: 'FOOL KILLER',
  metaSummary: '5–10 人 · 推荐 6–8 人 · 10–20 分钟',
  overview:
    '笨蛋杀手是一款线下氛围感拉满的双盲接头暗杀桌游。固定 1 名老板 + 1 名杀手对抗其余好人：老板和杀手开局互不知晓身份，只能靠相同的秘密接头动作暗中相认，并配合完成指定次数的精准击杀（5 人局 3 发子弹 2 杀，6–10 人局 4 发子弹 3 杀）。',
  roles: [
    {
      name: '老板',
      factionLabel: '邪恶阵营',
      isEvil: true,
      description:
        '开局知晓接头动作与首个目标；每次开枪后天黑由你从存活好人中指定下一目标。既要暗中把目标暗示给杀手，又要躲避杀手误杀，且在终局投票中不能被好人投出。'
    },
    {
      name: '杀手',
      factionLabel: '邪恶阵营',
      isEvil: true,
      description:
        '开局只知晓接头动作，不知道谁是老板也不知道目标是谁。需在交流中通过接头动作认出老板、读懂暗示并开枪击杀目标。5 人局 3 发子弹杀对 2 次、6–10 人局 4 发子弹杀对 3 次进入终局投票。'
    },
    {
      name: '好人',
      factionLabel: '好人阵营',
      isEvil: false,
      description:
        '普通聚会宾客，观察场上异常动作、眼神交流与谁在悄悄指人。若被杀对则出局并禁言禁投；存活到最终投票并投出老板即可获胜。'
    }
  ],
  flowSteps: [
    '秘密发牌：全员查看身份卡（带 5 秒防偷窥锁定）。老板与杀手获得相同的秘密接头动作，老板额外获知第 1 轮击杀目标。',
    '自由接头与暗杀：天亮自由聊天互动。老板通过接头动作与隐晦暗示向杀手传递目标；杀手确认后在手机上选择目标开枪（其余玩家屏幕带有掩护操作防止暴露）。',
    '开枪结算：命中老板指定目标则该好人出局且本局禁言禁投；杀错好人则浪费 1 发子弹但无人出局；若误杀老板则直接结束，好人获胜！',
    '天黑换目标：未达目标击杀数且剩余子弹仍足够时，全员闭眼，老板睁眼在手机上指定下一轮击杀目标，随后天亮继续。',
    '最终投票抓老板：杀手完成目标击杀次数后进入终局投票，所有存活玩家讨论并投票指认老板（不可投给自己，已出局玩家不可发言、不可投票）。'
  ],
  goodWinConditions: [
    '杀手在任意轮次误杀了老板（惊天乌龙，好人直接获胜）。',
    '杀手剩余子弹已不足以完成目标击杀次数（含子弹打光），好人提前获胜。',
    '进入最终投票后，存活玩家成功将最高票投给老板（不能平票）。'
  ],
  evilWinConditions: [
    '杀手在限定子弹内成功完成目标次数击杀，且在最终投票中老板未被投出（投错人或平票均判坏人获胜）。'
  ],
  questTable: [],
  tips: [
    '固定编排：1 老板 + 1 杀手 + 其余好人；5 人局 3 发子弹杀对 2 次进投票，6–10 人局 4 发子弹杀对 3 次进投票。',
    '好人被暗杀出局后请严格遵守「禁言且不可提示」规则，保持终局悬念。',
    '任务阶段好人与老板也可在页面使用「记录怀疑对象」作为掩护，避免只有杀手低头操作手机暴露身份。'
  ]
}

export function getGameRuleGuide(gameId?: string, fallbackName?: string): GameRuleGuide {
  if (gameId === 'avalon') return AVALON_GUIDE
  if (gameId === 'fool_killer') return FOOL_KILLER_GUIDE
  return {
    gameId: gameId || 'unknown',
    title: fallbackName || '游戏规则',
    englishTitle: 'GAME RULES',
    metaSummary: '聚会桌游',
    overview: '请根据房间配置与页面提示完成每轮操作，注意保护自己的秘密身份。',
    roles: [],
    flowSteps: [
      '房主确认人数与配置后点击开始游戏。',
      '按照屏幕与语音提示查看身份并推进各阶段流程。',
      '达成各自阵营的胜利条件即可赢得本局。'
    ],
    goodWinConditions: ['达成好人阵营的本局胜利目标。'],
    evilWinConditions: ['达成邪恶阵营的本局胜利目标。'],
    questTable: [],
    tips: ['线下游玩时请注意防偷窥，长按查看身份后及时松手隐藏。']
  }
}
