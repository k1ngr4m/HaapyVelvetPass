package avalon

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
	RoleMerlin       RoleID = "merlin"
	RolePercival     RoleID = "percival"
	RoleLoyalServant RoleID = "loyal_servant"
	RoleAssassin     RoleID = "assassin"
	RoleMorgana      RoleID = "morgana"
	RoleMordred      RoleID = "mordred"
	RoleOberon       RoleID = "oberon"
	RoleMinion       RoleID = "minion"
)

type RoleInfo struct {
	ID          RoleID  `json:"id"`
	Name        string  `json:"name"`
	EnglishName string  `json:"englishName"`
	Faction     Faction `json:"faction"`
	Description string  `json:"description"`
}

func GetRoleInfo(id RoleID) RoleInfo {
	switch id {
	case RoleMerlin:
		return RoleInfo{
			ID: RoleMerlin, Name: "梅林", EnglishName: "Merlin", Faction: FactionGood,
			Description: "知晓所有坏人（除莫德雷德外），但必须隐藏身份以防终局被刺客刺杀。",
		}
	case RolePercival:
		return RoleInfo{
			ID: RolePercival, Name: "派西维尔", EnglishName: "Percival", Faction: FactionGood,
			Description: "能看到梅林与莫甘娜，但无法分辨真伪，需要保护真正的梅林。",
		}
	case RoleLoyalServant:
		return RoleInfo{
			ID: RoleLoyalServant, Name: "亚瑟忠臣", EnglishName: "Loyal Servant", Faction: FactionGood,
			Description: "亚瑟王的忠实骑士，通过发言与投票推理找出隐藏的叛徒。",
		}
	case RoleAssassin:
		return RoleInfo{
			ID: RoleAssassin, Name: "刺客", EnglishName: "Assassin", Faction: FactionEvil,
			Description: "即使蓝方完成三次任务，刺客仍有一次刺杀梅林、逆转胜局的机会。",
		}
	case RoleMorgana:
		return RoleInfo{
			ID: RoleMorgana, Name: "莫甘娜", EnglishName: "Morgana", Faction: FactionEvil,
			Description: "伪装成梅林干扰派西维尔的视线，诱导好人阵营做出错误判断。",
		}
	case RoleMordred:
		return RoleInfo{
			ID: RoleMordred, Name: "莫德雷德", EnglishName: "Mordred", Faction: FactionEvil,
			Description: "邪恶领袖，梅林无法在夜晚看到你的身份。",
		}
	case RoleOberon:
		return RoleInfo{
			ID: RoleOberon, Name: "奥伯伦", EnglishName: "Oberon", Faction: FactionEvil,
			Description: "独行坏人，不与红方互认也不知队友是谁，但梅林能看到你。",
		}
	default:
		return RoleInfo{
			ID: RoleMinion, Name: "莫德雷德爪牙", EnglishName: "Minion of Mordred", Faction: FactionEvil,
			Description: "潜伏在圆桌骑士中的邪恶随从，协助红方破坏三次任务。",
		}
	}
}

type QuestSpec struct {
	Round         int `json:"round"`
	TeamSize      int `json:"teamSize"`
	FailsRequired int `json:"failsRequired"`
}

type BoardRule struct {
	GoodCount int
	EvilCount int
	Quests    []QuestSpec
}

// Official Avalon 5-10 player board rules.
func BoardForPlayerCount(n int) (BoardRule, error) {
	switch n {
	case 5:
		return BoardRule{GoodCount: 3, EvilCount: 2, Quests: makeQuests(2, 3, 2, 3, 3, false)}, nil
	case 6:
		return BoardRule{GoodCount: 4, EvilCount: 2, Quests: makeQuests(2, 3, 4, 3, 4, false)}, nil
	case 7:
		return BoardRule{GoodCount: 4, EvilCount: 3, Quests: makeQuests(2, 3, 3, 4, 4, true)}, nil
	case 8:
		return BoardRule{GoodCount: 5, EvilCount: 3, Quests: makeQuests(3, 4, 4, 5, 5, true)}, nil
	case 9:
		return BoardRule{GoodCount: 6, EvilCount: 3, Quests: makeQuests(3, 4, 4, 5, 5, true)}, nil
	case 10:
		return BoardRule{GoodCount: 6, EvilCount: 4, Quests: makeQuests(3, 4, 4, 5, 5, true)}, nil
	default:
		return BoardRule{}, fmt.Errorf("阿瓦隆支持 5–10 名玩家（当前 %d 人）", n)
	}
}

func makeQuests(q1, q2, q3, q4, q5 int, fourthRequiresTwoFails bool) []QuestSpec {
	q4Fails := 1
	if fourthRequiresTwoFails {
		q4Fails = 2
	}
	return []QuestSpec{
		{Round: 1, TeamSize: q1, FailsRequired: 1},
		{Round: 2, TeamSize: q2, FailsRequired: 1},
		{Round: 3, TeamSize: q3, FailsRequired: 1},
		{Round: 4, TeamSize: q4, FailsRequired: q4Fails},
		{Round: 5, TeamSize: q5, FailsRequired: 1},
	}
}

// GameConfig lets the host customize optional special roles and Lady of the Lake.
type GameConfig struct {
	IncludePercival bool `json:"includePercival"`
	IncludeMorgana  bool `json:"includeMorgana"`
	IncludeMordred  bool `json:"includeMordred"`
	IncludeOberon   bool `json:"includeOberon"`
	LadyOfLake      bool `json:"ladyOfLake"`
	UseDefault      bool `json:"useDefault"`
}

func DefaultConfigForCount(n int) GameConfig {
	switch {
	case n <= 5:
		return GameConfig{
			IncludePercival: true,
			IncludeMorgana:  true,
			IncludeMordred:  false,
			IncludeOberon:   false,
			LadyOfLake:      false,
		}
	case n == 6:
		return GameConfig{
			IncludePercival: true,
			IncludeMorgana:  true,
			IncludeMordred:  false,
			IncludeOberon:   false,
			LadyOfLake:      false,
		}
	case n == 7:
		return GameConfig{
			IncludePercival: true,
			IncludeMorgana:  true,
			IncludeMordred:  false,
			IncludeOberon:   true,
			LadyOfLake:      true,
		}
	case n == 8 || n == 9:
		return GameConfig{
			IncludePercival: true,
			IncludeMorgana:  true,
			IncludeMordred:  true,
			IncludeOberon:   false,
			LadyOfLake:      true,
		}
	default: // 10
		return GameConfig{
			IncludePercival: true,
			IncludeMorgana:  true,
			IncludeMordred:  true,
			IncludeOberon:   true,
			LadyOfLake:      true,
		}
	}
}

// BuildRoleDeck builds a balanced role deck for n players based on host config.
func BuildRoleDeck(n int, cfg GameConfig) ([]RoleID, BoardRule, error) {
	board, err := BoardForPlayerCount(n)
	if err != nil {
		return nil, BoardRule{}, err
	}

	goodRoles := []RoleID{RoleMerlin}
	if cfg.IncludePercival && len(goodRoles) < board.GoodCount {
		goodRoles = append(goodRoles, RolePercival)
	}
	for len(goodRoles) < board.GoodCount {
		goodRoles = append(goodRoles, RoleLoyalServant)
	}

	evilRoles := []RoleID{RoleAssassin}
	if cfg.IncludeMorgana && len(evilRoles) < board.EvilCount {
		evilRoles = append(evilRoles, RoleMorgana)
	}
	if cfg.IncludeMordred && len(evilRoles) < board.EvilCount {
		evilRoles = append(evilRoles, RoleMordred)
	}
	if cfg.IncludeOberon && len(evilRoles) < board.EvilCount {
		evilRoles = append(evilRoles, RoleOberon)
	}
	for len(evilRoles) < board.EvilCount {
		evilRoles = append(evilRoles, RoleMinion)
	}

	deck := append(goodRoles, evilRoles...)
	rng := rand.New(rand.NewSource(rand.Int63()))
	rng.Shuffle(len(deck), func(i, j int) {
		deck[i], deck[j] = deck[j], deck[i]
	})
	return deck, board, nil
}

type VisionHint struct {
	PlayerID string `json:"playerId"`
	Label    string `json:"label"`
	Tone     string `json:"tone"` // "evil" | "mystic"
}

// ComputeVision computes the strict server-enforced night vision for viewerID.
func ComputeVision(viewerID string, roles map[string]RoleID) []VisionHint {
	viewerRole := roles[viewerID]
	var hints []VisionHint

	switch viewerRole {
	case RoleMerlin:
		// Sees all Evil EXCEPT Mordred.
		for pid, r := range roles {
			if pid == viewerID {
				continue
			}
			info := GetRoleInfo(r)
			if info.Faction == FactionEvil && r != RoleMordred {
				hints = append(hints, VisionHint{
					PlayerID: pid,
					Label:    "疑似坏人",
					Tone:     "evil",
				})
			}
		}

	case RolePercival:
		// Sees Merlin and Morgana as indistinguishable candidates.
		for pid, r := range roles {
			if pid == viewerID {
				continue
			}
			if r == RoleMerlin || r == RoleMorgana {
				hints = append(hints, VisionHint{
					PlayerID: pid,
					Label:    "梅林候选",
					Tone:     "mystic",
				})
			}
		}

	case RoleAssassin, RoleMorgana, RoleMordred, RoleMinion:
		// Evil teammates see each other, EXCEPT Oberon.
		for pid, r := range roles {
			if pid == viewerID {
				continue
			}
			info := GetRoleInfo(r)
			if info.Faction == FactionEvil && r != RoleOberon {
				hints = append(hints, VisionHint{
					PlayerID: pid,
					Label:    "红方队友",
					Tone:     "evil",
				})
			}
		}

	case RoleOberon, RoleLoyalServant:
		// Sees nobody.
	}

	return hints
}

// BuildNightVoiceScript generates the classic Avalon Voice God narration steps
// dynamically adapted to the exact special roles present in the current game.
func BuildNightVoiceScript(deck []RoleID) []string {
	hasPercival := false
	hasMorgana := false
	hasMordred := false
	hasOberon := false
	for _, r := range deck {
		switch r {
		case RolePercival:
			hasPercival = true
		case RoleMorgana:
			hasMorgana = true
		case RoleMordred:
			hasMordred = true
		case RoleOberon:
			hasOberon = true
		}
	}

	lines := []string{
		"天黑请闭眼，请所有玩家伸出拳头放在桌面，并在手机上长按确认自己的身份。",
	}

	if hasOberon {
		lines = append(lines, "红方阵营请睁眼互相确认队友，奥伯伦请保持闭眼。")
	} else {
		lines = append(lines, "红方阵营请睁眼，互相确认你们的邪恶队友。")
	}
	lines = append(lines, "红方请闭眼。")

	if hasMordred {
		lines = append(lines, "所有坏人（除莫德雷德外）请竖起大拇指；梅林请睁眼，记住这些隐藏在暗处的叛徒。")
	} else {
		lines = append(lines, "所有坏人请竖起大拇指；梅林请睁眼，记住这些隐藏在暗处的叛徒。")
	}
	lines = append(lines, "梅林请闭眼，坏人请收回大拇指。")

	if hasPercival {
		if hasMorgana {
			lines = append(lines, "梅林与莫甘娜请竖起大拇指；派西维尔请睁眼，分辨谁才是真正的梅林。")
		} else {
			lines = append(lines, "梅林请竖起大拇指；派西维尔请睁眼，确认梅林的位置。")
		}
		lines = append(lines, "派西维尔请闭眼，请收回大拇指。")
	}

	lines = append(lines, "天亮了，请所有玩家睁眼。圆桌会议正式开始！")
	return lines
}
