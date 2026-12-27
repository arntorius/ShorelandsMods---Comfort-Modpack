mod_settings = {
    { id = "show_hud", ui_name = "Show garden HUD", value_default = true,
        ui_description = "Shows live crop counts on your island and estimated growth and watering needs elsewhere. Visit your island first to load your garden." },
    { id = "show_kinds", ui_name = "Show crop types", value_default = true },
    { id = "corner", ui_name = "Position", value_default = "top_left",
        values = { { "top_left", "Top left" }, { "top", "Top" }, { "top_right", "Top right" },
            { "left", "Left" }, { "right", "Right" }, { "bottom_left", "Bottom left" },
            { "bottom", "Bottom" }, { "bottom_right", "Bottom right" } } },
    { id = "notices", ui_name = "Harvest notices", value_default = true,
        ui_description = "Show a notice when crops ripen on your island." }
}
