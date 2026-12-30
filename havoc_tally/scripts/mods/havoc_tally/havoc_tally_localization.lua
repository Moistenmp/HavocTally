-- All user-facing texts are DRAFTS for the author to polish before release.
-- House localization format (shadow_bot baseline): key -> { en = "...", ["zh-cn"] = "..." }.

return {
	mod_name = {
		en = "Havoc Tally",
		["zh-cn"] = "浩劫场次",
	},
	mod_description = {
		-- EN: DRAFT for Nexus release, awaiting author's final wording.
		en = "Displays each player's completed Havoc mission count as an extra number extending True Level's level display. Counts of other Havoc Tally users are shared through the game's own presence channel. Requires True Level.",
		-- zh-cn: finalized by the author on 2026-11-11.
		["zh-cn"] = "在等级后面显示每名玩家已完成的浩劫任务场数，在TrueLevel后扩展显示数字。与其他装了本mod的玩家浩劫场数通过游戏在线状态通道互通。需要 True Level。",
	},
	settings_group = {
		en = "Havoc Tally",
		["zh-cn"] = "浩劫场次",
	},
	settings_group_description = {
		en = "Display and sharing of completed Havoc mission counts.",
		["zh-cn"] = "浩劫完成场次的显示与分享。",
	},
	show_tally = {
		en = "Show tally",
		["zh-cn"] = "显示场次",
	},
	show_tally_description = {
		en = "Append the completed Havoc mission count after the level text, as part of True Level's suffix.",
		["zh-cn"] = "在等级文本后面追加已完成的浩劫任务场数。",
	},
	share_tally = {
		en = "Share my count",
		["zh-cn"] = "分享我的场数",
	},
	share_tally_description = {
		en = "Share your wins via Havoc Tally. Other mods, including compatible True Level versions, may share independently.",
		["zh-cn"] = "仅控制 HT 发布自己的胜场。兼容版 True Level 等其他模组仍可独立共享。",
	},
	hide_zero = {
		en = "Hide zero counts",
		["zh-cn"] = "隐藏零场",
	},
	hide_zero_description = {
		en = "Do not show a tally for players with 0 completed Havoc missions.",
		["zh-cn"] = "对完成 0 场浩劫的玩家不显示场次。",
	},
	defer_peers = {
		en = "Defer to player trackers",
		["zh-cn"] = "同类mod避让",
	},
	display_numbers = {
		en = "Numbers",
		["zh-cn"] = "显示数字",
	},
	display_numbers_description = {
		en = "Which numbers to append. The extra number (total wins) shows only for yourself and current squad members.",
		["zh-cn"] = "在名字后追加哪些数字。额外数字（总胜场）只对自己和当前小队成员显示。",
	},
	show_havoc_wins = {
		en = "Havoc wins",
		["zh-cn"] = "浩劫胜场",
	},
	show_havoc_wins_description = {
		en = "Completed Havoc missions (the penance-tracked counter).",
		["zh-cn"] = "已完成的浩劫任务数（苦修统计计数）。",
	},
	show_total_wins = {
		en = "Total wins (squad only)",
		["zh-cn"] = "总胜场（仅小队）",
	},
	show_total_wins_description = {
		en = "Total completed missions across all difficulties. Shown only for yourself and current squad members.",
		["zh-cn"] = "所有难度合计的完成任务数。仅对自己和当前小队成员显示。",
	},
	defer_peers_description = {
		en = "When a player-tracker mod (e.g. State Your Name) is enabled, hide the tally on the screens it covers and on narrow name rows. It stays on roomy screens: mission lobby, nameplates, character screens.",
		["zh-cn"] = "当玩家信息追踪类 mod（如 State Your Name）启用时，在其覆盖的界面与窄名字行上隐藏场次，仅保留在宽松界面（任务大厅、头顶名牌、角色界面）显示。",
	},
	tally_symbol = {
		en = "Symbol",
		["zh-cn"] = "符号",
	},
	tally_symbol_description = {
		en = "Symbol shown after the number.",
		["zh-cn"] = "显示在数字后面的符号。",
	},
	tally_symbol_times = {
		en = "x (87x)",
		["zh-cn"] = "x（87x）",
	},
	tally_symbol_none = {
		en = "None (87)",
		["zh-cn"] = "无（87）",
	},
	tally_color = {
		en = "Color",
		["zh-cn"] = "颜色",
	},
	tally_color_description = {
		en = "Color of the tally number. Default follows the surrounding text.",
		["zh-cn"] = "场次片段的颜色。默认跟随周围文字。",
	},
	tally_color_default = {
		en = "Default",
		["zh-cn"] = "默认",
	},
	tally_color_pale_golden_rod = {
		en = "Pale gold",
		["zh-cn"] = "淡金色",
	},
	tally_color_white = {
		en = "White",
		["zh-cn"] = "白色",
	},
	show_surfaces = {
		en = "Screens",
		["zh-cn"] = "显示界面",
	},
	show_surfaces_description = {
		en = "Choose which kinds of screens show the tally.",
		["zh-cn"] = "选择在哪些类型的界面显示场次。",
	},
	show_in_mission = {
		en = "In-mission",
		["zh-cn"] = "局内显示",
	},
	show_in_mission_description = {
		en = "Nameplates and the team panel.",
		["zh-cn"] = "头顶名牌与队伍面板。",
	},
	show_social = {
		en = "Social",
		["zh-cn"] = "社交显示",
	},
	show_social_description = {
		en = "Social menu and player inspection.",
		["zh-cn"] = "社交菜单与查看玩家界面。",
	},
	show_party_lists = {
		en = "Party lists",
		["zh-cn"] = "队伍界面显示",
	},
	show_party_lists_description = {
		en = "Mission lobby, group finder and mission results.",
		["zh-cn"] = "任务大厅、组队查找与结算界面。",
	},
	show_character = {
		en = "Character screens",
		["zh-cn"] = "角色界面显示",
	},
	show_character_description = {
		en = "Inventory and main menu character name.",
		["zh-cn"] = "库存与主菜单的角色名。",
	},
	experimental_tools = {
		en = "Experimental diagnostics",
		["zh-cn"] = "实验性功能（只读诊断）",
	},
	experimental_tools_description = {
		en = "Use /htrprofiles to check social and session profiles. Observe Havoc summary fields and mission results. /htr and /htrsummary show diagnostics. /htrsummary self, /htrmission and /htrhistory request your own data in the hub. Does not change sharing.",
		["zh-cn"] = "用 /htrprofiles 查看社交与同场档案采样。观察浩劫摘要字段和结算。/htr 和 /htrsummary 查看诊断，/htrsummary self 在大厅对照本人苦修与摘要，/htrmission 和 /htrhistory 在大厅查询本人数据。不改变共享设置。",
	},
}
