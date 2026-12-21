package foolkiller

import (
	"fmt"
	"math/rand"
)

type Faction string

const (
	FactionGood Faction = "good"
	FactionEvil Faction = "evil"
)

type RoleID string

const (
	RoleBoss     RoleID = "boss"
	RoleKiller   RoleID = "killer"
	RoleCivilian RoleID = "civilian"
)

type RoleInfo struct {
	ID          RoleID  `json:"id"`
	Name        string  `json:"name"`
	Faction     Faction `json:"faction"`
	Description string  `json:"description"`
}

var roleCatalog = map[RoleID]RoleInfo{
	RoleBoss: {
		ID:          RoleBoss,
		Name:        "老板",
		Faction:     FactionEvil,
		Description: "杀手阵营幕后指挥。开局不知谁是杀手，需用暗号接头并在暗中标记悬赏目标；若被杀手误杀则好人直接获胜。",
	},
	RoleKiller: {
		ID:          RoleKiller,
		Name:        "杀手",
		Faction:     FactionEvil,
		Description: "杀手阵营执行者。开局不知谁是老板，需凭暗号相认并执行暗杀；若不慎误杀老板，好人将直接获胜！",
	},
	RoleCivilian: {
		ID:          RoleCivilian,
		Name:        "好人",
		Faction:     FactionGood,
		Description: "普通聚会宾客。观察众人的异常举动、眼神与暗号破绽，通过投票将老板与杀手全部放逐。",
	},
}

func GetRoleInfo(id RoleID) RoleInfo {
	if info, ok := roleCatalog[id]; ok {
		return info
	}
	return roleCatalog[RoleCivilian]
}

// SecretSignal represents an offline/voice party gesture or phrase shared
// strictly between the Boss and Killer(s) to find each other.
type SecretSignal struct {
	ID       string `json:"id"`
	Category string `json:"category"` // "action" | "phrase"
	Title    string `json:"title"`
	Hint     string `json:"hint"`
}

var signalPool = []SecretSignal{
	{ID: "ear_touch", Category: "action", Title: "轻摸右耳两次", Hint: "聊天或走动时自然地用手指轻碰右耳两次"},
	{ID: "cough_arms", Category: "action", Title: "双手抱胸轻咳一声", Hint: "双手抱在胸前，同时轻轻咳嗽一下"},
	{ID: "look_ceiling", Category: "action", Title: "抬头看天花板叹气", Hint: "假装思考，抬头看一眼天花板并轻叹一声"},
	{ID: "clap_twice", Category: "action", Title: "轻拍手掌两下", Hint: "附和别人说话时，自然地拍两下手"},
	{ID: "rub_nose", Category: "action", Title: "食指轻刮鼻梁", Hint: "说话停顿或倾听时，用食指轻刮一下鼻梁"},
	{ID: "stretch_neck", Category: "action", Title: "左右转动脖子", Hint: "假装脖子酸，向左向右各活动一下脖子"},
	{ID: "tap_knee", Category: "action", Title: "轻敲膝盖或桌面三下", Hint: "有节奏地用手指轻敲膝盖或桌面三下"},
	{ID: "adjust_sleeve", Category: "action", Title: "整理衣袖或手腕", Hint: "低头整理一下自己的袖口或转动手腕"},
	{ID: "thumbs_chin", Category: "action", Title: "托腮点头两次", Hint: "用手托住下巴，朝某人方向点头两次"},
	{ID: "snap_finger", Category: "action", Title: "打一个响指", Hint: "假装突然想起什么事，自然打个响指"},
	{ID: "blink_slow", Category: "action", Title: "缓慢眨眼两次", Hint: "与人眼神对视时，故意缓慢地眨眼两次"},
	{ID: "drink_water", Category: "action", Title: "假装喝水或端起杯子", Hint: "拿起手边杯子喝一口，或比出端杯动作"},
	{ID: "phrase_weather", Category: "phrase", Title: "说出「今天风真大」", Hint: "在闲聊中自然带出“今天风真大”或“外面风好大”"},
	{ID: "phrase_hungry", Category: "phrase", Title: "说出「有点饿了」", Hint: "聊天时顺口提一句“怎么感觉有点饿了”"},
	{ID: "phrase_sleepy", Category: "phrase", Title: "说出「昨晚没睡好」", Hint: "找机会自然说出“昨晚没睡好”"},
	{ID: "phrase_music", Category: "phrase", Title: "说出「这氛围不错」", Hint: "环顾四周，自然感叹一句“这氛围不错”"},
	{ID: "phrase_time", Category: "phrase", Title: "说出「现在几点了」", Hint: "假装关心时间，随口问一句“现在几点了”"},
	{ID: "phrase_hot", Category: "phrase", Title: "说出「屋里有点热」", Hint: "自然抱怨一句“怎么感觉屋里有点热”"},
	{ID: "phrase_smart", Category: "phrase", Title: "说出「我其实很聪明」", Hint: "自夸或开玩笑地说出“我其实很聪明”"},
	{ID: "phrase_coffee", Category: "phrase", Title: "说出「想喝点东西」", Hint: "聊天间隙随口说一句“突然想喝点东西”"},
	{ID: "phrase_luck", Category: "phrase", Title: "说出「今天手气真好」", Hint: "假装看手牌或聊天时说出“今天手气真好”"},
	{ID: "phrase_doubt", Category: "phrase", Title: "说出「这局肯定有笨蛋」", Hint: "带节奏笑着说出“这局肯定有笨蛋”"},
	{ID: "phrase_calm", Category: "phrase", Title: "说出「大家别紧张」", Hint: "一本正经地安抚大家“大家别紧张”"},
	{ID: "phrase_movie", Category: "phrase", Title: "说出「像在演电影」", Hint: "点评局势时带出“感觉像在演电影”"},
}

func PickRandomSignal(rng *rand.Rand) SecretSignal {
	return signalPool[rng.Intn(len(signalPool))]
}

// GameConfig configures a Fool Killer room.
type GameConfig struct {
	PlayerCount    int `json:"playerCount"`
	KillerCount    int `json:"killerCount"`
	MingleSeconds  int `json:"mingleSeconds"`
	DiscussSeconds int `json:"discussSeconds"`
}

func DefaultConfigForCount(playerCount int) GameConfig {
	if playerCount < 4 {
		playerCount = 4
	}
	if playerCount > 10 {
		playerCount = 10
	}
	return GameConfig{
		PlayerCount:    playerCount,
		KillerCount:    1,
		MingleSeconds:  60,
		DiscussSeconds: 120,
	}
}

func NormalizeAndValidateConfig(playerCount int, cfg GameConfig) (GameConfig, error) {
	if playerCount < 4 || playerCount > 10 {
		return GameConfig{}, fmt.Errorf("笨蛋杀手仅支持 4–10 人游玩")
	}

	out := cfg
	out.PlayerCount = playerCount

	if out.KillerCount <= 0 {
		out.KillerCount = 1
	}
	if playerCount < 8 && out.KillerCount > 1 {
		return GameConfig{}, fmt.Errorf("8–10 人局才支持配置 2 名杀手")
	}
	if out.KillerCount > 2 {
		return GameConfig{}, fmt.Errorf("杀手数量最多为 2 名")
	}

	// Ensure evil camp (1 boss + killerCount) never starts outnumbering good camp.
	// Note: 4-player games start at 2v2 (1 boss + 1 killer vs 2 civilians).
	evilCount := 1 + out.KillerCount
	goodCount := playerCount - evilCount
	if evilCount > goodCount {
		return GameConfig{}, fmt.Errorf("杀手阵营人数不能多于好人人数")
	}

	if out.MingleSeconds == 0 {
		out.MingleSeconds = 60
	}
	if out.MingleSeconds < 15 || out.MingleSeconds > 300 {
		return GameConfig{}, fmt.Errorf("互动接头时长需在 15–300 秒之间")
	}

	if out.DiscussSeconds == 0 {
		out.DiscussSeconds = 120
	}
	if out.DiscussSeconds < 30 || out.DiscussSeconds > 600 {
		return GameConfig{}, fmt.Errorf("自由讨论时长需在 30–600 秒之间")
	}

	return out, nil
}

// BuildRoleDeck builds and shuffles the role deck: 1 Boss + KillerCount Killers + Civilians.
func BuildRoleDeck(playerCount int, cfg GameConfig, rng *rand.Rand) ([]RoleID, error) {
	norm, err := NormalizeAndValidateConfig(playerCount, cfg)
	if err != nil {
		return nil, err
	}

	deck := make([]RoleID, 0, playerCount)
	deck = append(deck, RoleBoss)
	for i := 0; i < norm.KillerCount; i++ {
		deck = append(deck, RoleKiller)
	}
	for len(deck) < playerCount {
		deck = append(deck, RoleCivilian)
	}

	rng.Shuffle(len(deck), func(i, j int) {
		deck[i], deck[j] = deck[j], deck[i]
	})
	return deck, nil
}
