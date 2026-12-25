# Generates the UI icon pack (assets/ui/icons/*.svg).
# Icons are 64x64 white vector shapes; the UI tints them with modulate.
# Run from the project root: powershell -File tools/gen_icons.ps1
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$dir = Join-Path $root 'assets/ui/icons'
if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)

$icons = @()
# ---- upgrades (name matches data/upgrades/upg_<x>.tres)
$icons += @(
    @{ name = 'upg_armor';         body = '<path d="M12 2.6 20 5.8v5.6c0 5-3.4 8.2-8 10-4.6-1.8-8-5-8-10V5.8Z"/><path d="M8.6 12.2 11 14.6l4.6-4.6"/>' },
    @{ name = 'upg_damage';        body = '<path d="M13.5 2.5 5.5 13.5h5l-1 8 8.5-11.5h-5.2Z" fill="#ffffff" stroke="none"/>' },
    @{ name = 'upg_extra_arc';     body = '<circle cx="12" cy="12" r="8.6"/><path d="M13 7 9.2 12.6h2.9l-.9 4.6 3.8-5.8h-2.9Z" fill="#ffffff" stroke="none"/>' },
    @{ name = 'upg_extra_plasma';  body = '<circle cx="12" cy="12" r="3.6"/><circle cx="12" cy="12" r="8.4"/><path d="M12 3.6v2M12 18.4v2M3.6 12h2M18.4 12h2"/>' },
    @{ name = 'upg_magnet';        body = '<path d="M5 4v8.5a7 7 0 0 0 14 0V4h-3.8v8.5a3.2 3.2 0 0 1-6.4 0V4Z"/><path d="M5 8.4h3.8M15.2 8.4H19"/>' },
    @{ name = 'upg_range';         body = '<path d="M2.4 12S6 5.8 12 5.8 21.6 12 21.6 12 18 18.2 12 18.2 2.4 12 2.4 12Z"/><circle cx="12" cy="12" r="3"/>' },
    @{ name = 'upg_rapid';         body = '<path d="M3.6 6.4 10 12l-6.4 5.6Z" fill="#ffffff" stroke="none"/><path d="M12 6.4 18.4 12 12 17.6Z" fill="#ffffff" stroke="none"/>' },
    @{ name = 'upg_regen';         body = '<path d="M12 20.4S3.6 15.6 3.6 9.4A4.6 4.6 0 0 1 12 6.8a4.6 4.6 0 0 1 8.4 2.6c0 6.2-8.4 11-8.4 11Z"/><path d="M6.4 12.6h3l1.4-2.8 2 5 1.4-2.2h3.4"/>' },
    @{ name = 'upg_speed';         body = '<path d="M3 7.4h9M3 12h13M3 16.6h9"/><path d="m17 6.4 4 5.6-4 5.6"/>' },
    @{ name = 'upg_vitality';      body = '<path d="M12 20.4S3.6 15.6 3.6 9.4A4.6 4.6 0 0 1 12 6.8a4.6 4.6 0 0 1 8.4 2.6c0 6.2-8.4 11-8.4 11Z"/><path d="M12 10v5.2M9.4 12.6h5.2"/>' }
)
# ---- weapons
$icons += @(
    @{ name = 'wpn_pulse_rifle';   body = '<path d="M2.4 10.4h13.2l2.8-2.2h3.2v4.2h-4.4l-1.6 2.6H9.2l-.6-2.6H2.4Z"/><path d="M7 15v3.6h2.2V15"/>' },
    @{ name = 'wpn_arc_emitter';   body = '<path d="M3.6 8.4h8M3.6 12h8M3.6 15.6h8"/><path d="m17.4 3.8-4.6 6.6h4l-2.4 6.4 6.6-8.6h-4.2l2.2-4.4Z" fill="#ffffff" stroke="none"/>' },
    @{ name = 'wpn_plasma_orb';    body = '<circle cx="12" cy="12" r="4.2" fill="#ffffff" stroke="none"/><circle cx="12" cy="12" r="7.6"/><path d="M12 2.4v2M12 19.6v2M2.4 12h2M19.6 12h2"/>' }
)
# ---- HUD / menu
$icons += @(
    @{ name = 'ui_play';           body = '<path d="M7.6 4.8 19 12 7.6 19.2Z" fill="#ffffff" stroke="none"/>' },
    @{ name = 'ui_host';           body = '<path d="M12 20.6V11.2"/><circle cx="12" cy="9" r="2.2"/><path d="M7.4 5.4a6.6 6.6 0 0 0 0 7.2M16.6 5.4a6.6 6.6 0 0 1 0 7.2"/><path d="M9.2 20.6h5.6"/>' },
    @{ name = 'ui_join';           body = '<path d="M13 4.4h6.6v15.2H13"/><path d="M3.4 12h10"/><path d="m10.2 8.4 3.6 3.6-3.6 3.6"/>' },
    @{ name = 'ui_ready';          body = '<circle cx="12" cy="12" r="9"/><path d="m7.6 12.4 3 3 5.8-6.6"/>' },
    @{ name = 'ui_leave';          body = '<path d="M10.4 4.4H3.8v15.2h6.6"/><path d="M20.6 12h-10"/><path d="m14 8.4 3.6 3.6L14 15.6"/>' },
    @{ name = 'ui_pause';          body = '<rect x="6.4" y="4.8" width="4" height="14.4" rx="1.2" fill="#ffffff" stroke="none"/><rect x="13.6" y="4.8" width="4" height="14.4" rx="1.2" fill="#ffffff" stroke="none"/>' },
    @{ name = 'ui_settings';       body = '<circle cx="12" cy="12" r="3.2"/><path d="M12 2.8v2.6M12 18.6v2.6M2.8 12h2.6M18.6 12h2.6M5.5 5.5l1.9 1.9M16.6 16.6l1.9 1.9M18.5 5.5l-1.9 1.9M7.4 16.6l-1.9 1.9"/>' },
    @{ name = 'ui_skull';          body = '<path d="M12 3a7.4 7.4 0 0 0-7.4 7.4c0 2.4 1 3.7 2.2 4.7v2.6a1.2 1.2 0 0 0 1.2 1.2h8a1.2 1.2 0 0 0 1.2-1.2v-2.6c1.2-1 2.2-2.3 2.2-4.7A7.4 7.4 0 0 0 12 3Z"/><circle cx="9.2" cy="11" r="1.7" fill="#ffffff" stroke="none"/><circle cx="14.8" cy="11" r="1.7" fill="#ffffff" stroke="none"/><path d="M10.6 19.2v-2M13.4 19.2v-2"/>' },
    @{ name = 'ui_heart';          body = '<path d="M12 20.4S3.6 15.6 3.6 9.4A4.6 4.6 0 0 1 12 6.8a4.6 4.6 0 0 1 8.4 2.6c0 6.2-8.4 11-8.4 11Z" fill="#ffffff" stroke="none"/>' },
    @{ name = 'ui_clock';          body = '<circle cx="12" cy="12" r="8.8"/><path d="M12 6.8V12l3.6 2.2"/>' },
    @{ name = 'ui_level';          body = '<path d="m12 3.2 2.7 5.6 6.1.9-4.4 4.3 1.1 6.1L12 17.2 6.5 20.1l1.1-6.1L3.2 9.7l6.1-.9Z"/>' },
    @{ name = 'ui_wave';           body = '<path d="M3 8.4c3-2.4 6-2.4 9 0s6 2.4 9 0"/><path d="M3 13c3-2.4 6-2.4 9 0s6 2.4 9 0"/><path d="M3 17.6c3-2.4 6-2.4 9 0s6 2.4 9 0"/>' }
)
# ---- sound / misc
$icons += @(
    @{ name = 'ui_sound_on';       body = '<path d="M4 9.4h3.2L11.6 6v12L7.2 14.6H4Z"/><path d="M15 9.2a4.2 4.2 0 0 1 0 5.6M17.8 6.6a8 8 0 0 1 0 10.8"/>' },
    @{ name = 'ui_sound_off';      body = '<path d="M4 9.4h3.2L11.6 6v12L7.2 14.6H4Z"/><path d="m15.4 9.4 4.6 5.2M20 9.4l-4.6 5.2"/>' },
    @{ name = 'ui_palette';        body = '<path d="M12 3.2a8.8 8.8 0 1 0 0 17.6c1.2 0 2-.8 2-1.8 0-1.5 1.2-2.2 2.4-2.2h1.4a3 3 0 0 0 3-3A8.8 8.8 0 0 0 12 3.2Z"/><circle cx="8" cy="10" r="1.2" fill="#ffffff" stroke="none"/><circle cx="12" cy="7.6" r="1.2" fill="#ffffff" stroke="none"/><circle cx="16" cy="10" r="1.2" fill="#ffffff" stroke="none"/><circle cx="8.4" cy="14.6" r="1.2" fill="#ffffff" stroke="none"/>' },
    @{ name = 'ui_char';           body = '<circle cx="12" cy="6.4" r="3.2"/><path d="M5.2 20.4c0-4 3-6.6 6.8-6.6s6.8 2.6 6.8 6.6"/>' },
    @{ name = 'ui_lock';           body = '<rect x="5" y="10.6" width="14" height="10" rx="1.8"/><path d="M8.4 10.6V8a3.6 3.6 0 0 1 7.2 0v2.6"/>' }
)
# ---- customization items (name matches Consts.ACCESSORY_IDS entry)
$icons += @(
    @{ name = 'item_antenna';      body = '<path d="M12 20V9.4"/><circle cx="12" cy="7.2" r="1.8"/><path d="M8 4.4a5.8 5.8 0 0 0 0 5.6M16 4.4a5.8 5.8 0 0 1 0 5.6"/><path d="M8.6 20h6.8"/>' },
    @{ name = 'item_backpack';     body = '<rect x="6" y="6.6" width="12" height="14" rx="2.4"/><path d="M9 6.6V4.9a1.6 1.6 0 0 1 1.6-1.6h2.8A1.6 1.6 0 0 1 15 4.9v1.7"/><path d="M6 12.6h12"/><path d="M10.4 16h3.2"/>' },
    @{ name = 'item_visor';        body = '<rect x="3" y="9" width="18" height="6" rx="3"/><path d="M8 9v6M16 9v6"/>' },
    @{ name = 'item_hat';          body = '<ellipse cx="12" cy="18.4" rx="8.4" ry="2.2"/><path d="M8.4 18.4 9.6 8h4.8l1.2 10.4"/>' },
    @{ name = 'item_glasses';      body = '<circle cx="8" cy="12" r="3.2"/><circle cx="16" cy="12" r="3.2"/><path d="M11.2 12h1.6M4.8 11.2 3 9.8M19.2 11.2 21 9.8"/>' },
    @{ name = 'item_cape';         body = '<path d="M8.6 4h6.8l3 16-6.6-3.2L5.2 20Z"/>' },
    @{ name = 'item_armor';        body = '<path d="M12 3.2 6 5.6v5.6c0 4.2 2.4 7.4 6 9.4 3.6-2 6-5.2 6-9.4V5.6Z"/><path d="M12 3.2v17.4M8.4 8.4h7.2"/>' }
)

$written = 0
foreach ($i in $icons) {
    $svg = "<svg xmlns=`"http://www.w3.org/2000/svg`" width=`"64`" height=`"64`" viewBox=`"0 0 24 24`" fill=`"none`" stroke=`"#ffffff`" stroke-width=`"1.7`" stroke-linecap=`"round`" stroke-linejoin=`"round`">`n  $($i.body)`n</svg>`n"
    [System.IO.File]::WriteAllText((Join-Path $dir ($i.name + '.svg')), $svg, $utf8NoBom)
    $written += 1
}
Write-Host "wrote $written icons to assets/ui/icons"
