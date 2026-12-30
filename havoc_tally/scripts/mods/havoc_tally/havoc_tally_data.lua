local mod = get_mod("havoc_tally")

-- Color values are keys of the game's global Color table (Color.list).
-- "default" means: no color markup, inherit the widget style.
local data = {
	name = mod:localize("mod_name"),
	description = mod:localize("mod_description"),
	is_togglable = true,
	options = {
		widgets = {
			{
				setting_id = "settings",
				type = "group",
				title = "settings_group",
				tooltip = "settings_group_description",
				sub_widgets = {
					{
						setting_id = "show_tally",
						type = "checkbox",
						default_value = true,
						title = "show_tally",
						tooltip = "show_tally_description",
					},
					{
						setting_id = "share_tally",
						type = "checkbox",
						default_value = true,
						title = "share_tally",
						tooltip = "share_tally_description",
					},
					{
						setting_id = "hide_zero",
						type = "checkbox",
						default_value = true,
						title = "hide_zero",
						tooltip = "hide_zero_description",
					},
					{
						setting_id = "defer_peers",
						type = "checkbox",
						default_value = true,
						title = "defer_peers",
						tooltip = "defer_peers_description",
					},
					{
						setting_id = "tally_symbol",
						type = "dropdown",
						default_value = "\xC3\x97",
						title = "tally_symbol",
						tooltip = "tally_symbol_description",
						options = {
							{
								text = "tally_symbol_times",
								value = "\xC3\x97",
							},
							{
								text = "tally_symbol_none",
								value = "",
							},
						},
					},
					{
						setting_id = "tally_color",
						type = "dropdown",
						default_value = "default",
						title = "tally_color",
						tooltip = "tally_color_description",
						options = {
							{
								text = "tally_color_default",
								value = "default",
							},
							{
								text = "tally_color_pale_golden_rod",
								value = "pale_golden_rod",
							},
							{
								text = "tally_color_white",
								value = "white",
							},
						},
					},
				},
			},
			{
				setting_id = "display_numbers",
				type = "group",
				title = "display_numbers",
				tooltip = "display_numbers_description",
				sub_widgets = {
					{
						setting_id = "show_havoc_wins",
						type = "checkbox",
						default_value = true,
						title = "show_havoc_wins",
						tooltip = "show_havoc_wins_description",
					},
					{
						setting_id = "show_total_wins",
						type = "checkbox",
						default_value = false,
						title = "show_total_wins",
						tooltip = "show_total_wins_description",
					},
				},
			},
			{
				setting_id = "surfaces",
				type = "group",
				title = "show_surfaces",
				tooltip = "show_surfaces_description",
				sub_widgets = {
					{
						setting_id = "show_in_mission",
						type = "checkbox",
						default_value = true,
						title = "show_in_mission",
						tooltip = "show_in_mission_description",
					},
					{
						setting_id = "show_social",
						type = "checkbox",
						default_value = true,
						title = "show_social",
						tooltip = "show_social_description",
					},
					{
						setting_id = "show_party_lists",
						type = "checkbox",
						default_value = true,
						title = "show_party_lists",
						tooltip = "show_party_lists_description",
					},
					{
						setting_id = "show_character",
						type = "checkbox",
						default_value = true,
						title = "show_character",
						tooltip = "show_character_description",
					},
				},
			},
			{
				setting_id = "experimental_tools",
				type = "checkbox",
				default_value = false,
				title = "experimental_tools",
				tooltip = "experimental_tools_description",
			},
		},
	},
}

return data
