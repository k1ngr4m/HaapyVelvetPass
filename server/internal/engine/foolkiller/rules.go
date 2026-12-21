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
	{ID: "roll_pant_leg", Category: "action", Title: "撩裤腿", Hint: "聊天或走动时自然地弯腰撩一下裤腿"},
	{ID: "awkward_stand", Category: "action", Title: "不自然起身", Hint: "突然略显僵硬或不自然地站起身活动一下"},
	{ID: "couplet_firecracker", Category: "action", Title: "贴春联、放鞭炮", Hint: "用无实物表演假装贴春联或点鞭炮捂耳朵"},
	{ID: "invisible_shower", Category: "action", Title: "无实物淋浴", Hint: "假装打开花洒，抬头闭眼肆意冲个无实物澡"},
	{ID: "pat_butt", Category: "action", Title: "拍屁股", Hint: "起身或转身时顺手拍一下自己的屁股"},
	{ID: "rub_nose_tip", Category: "action", Title: "食指轻轻蹭鼻尖", Hint: "聊天停顿时用食指轻轻蹭一下鼻尖"},
	{ID: "tug_right_ear", Category: "action", Title: "轻扯一下右耳", Hint: "倾听别人说话时轻扯一下自己的右耳"},
	{ID: "rub_palms_fast", Category: "action", Title: "双手快速搓一下手掌", Hint: "假装有点冷或兴奋，双手快速搓一下手掌"},
	{ID: "scratch_wrist", Category: "action", Title: "拇指挠手腕内侧", Hint: "低头用大拇指轻轻挠一下另一只手的手腕内侧"},
	{ID: "squeeze_handshake", Category: "action", Title: "握手时轻轻捏两下", Hint: "找机会和人握手，握手时暗中轻轻捏两下"},
	{ID: "backhand_chin", Category: "action", Title: "用手背碰一下下巴", Hint: "假装沉思，用手背轻碰一下自己的下巴"},
	{ID: "pull_cuff_once", Category: "action", Title: "整理袖口，只拉一下", Hint: "自然地整理袖口，注意只拉一下"},
	{ID: "hands_firecracker", Category: "action", Title: "双手比鞭炮炸开", Hint: "双手合拢后突然向两边比出鞭炮炸开的手势"},
	{ID: "cat_rub_face", Category: "action", Title: "模仿小猫蹭脸", Hint: "握拳在脸颊旁轻轻蹭一下，模仿小猫洗脸"},
	{ID: "quick_heart", Category: "action", Title: "双手比爱心快速收掉", Hint: "趁人不注意双手快速比个爱心再立刻收掉"},
	{ID: "pat_outer_thigh", Category: "action", Title: "拍一下大腿外侧", Hint: "说话或大笑时顺手拍一下大腿外侧"},
	{ID: "shade_eyes", Category: "action", Title: "抬手假装遮阳", Hint: "抬手挡在额头前，假装光线太强遮一下阳"},
	{ID: "mimic_drink_tilt", Category: "action", Title: "模仿喝水仰头", Hint: "做出仰头一口闷的喝水动作（可无实物）"},
	{ID: "brush_shoulder", Category: "action", Title: "假装拂去肩上灰尘", Hint: "淡定地抬手轻轻拍掉自己肩膀上并不存在的灰尘"},
	{ID: "ok_then_fist", Category: "action", Title: "比「OK」之后快速握拳", Hint: "先比出一个「OK」手势，紧接着快速收成拳头"},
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
