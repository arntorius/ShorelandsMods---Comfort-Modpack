mod_settings = {
    { id = "show_hud", ui_name = "Show sky orb", value_default = true },
    { id = "show_orb_icon", ui_name = "Show rotating orb", value_default = true,
        ui_description = "Turn off only the image for performance testing; time, weather and events remain available." },
    { id = "show_weather", ui_name = "Weather cloud", value_default = true },
    { id = "show_timer", ui_name = "Show time", value_default = true },
    { id = "time_mode", ui_name = "Time format", value_default = "timer",
        values = { { "timer", "Countdown" }, { "clock24", "24-hour (Europe)" },
            { "clock12", "12-hour (US)" } } },
    { id = "show_condition", ui_name = "Show weather condition", value_default = true },
    { id = "show_fireflies", ui_name = "Show events", value_default = true },
    { id = "position_info", ui_name = "Position info (show drag plate)", value_default = false },
    { id = "size", ui_name = "Size", value_default = "3",
        values = { { "1", "Small (24 px)" }, { "2", "Medium (32 px)" }, { "3", "Large (44 px)" } } },
    { id = "top_left_x", ui_name = "Top-left X offset", value_default = 6, value_min = 0, value_max = 160 },
    { id = "top_left_y", ui_name = "Top-left Y offset", value_default = 32, value_min = 0, value_max = 160 },
    { id = "corner", ui_name = "Position", value_default = "top_left",
        values = {
            { "top_left", "Top left" }, { "top", "Top" }, { "top_right", "Top right" },
            { "left", "Left" }, { "right", "Right" },
            { "bottom_left", "Bottom left" }, { "bottom_right", "Bottom right" }
        } }
}
