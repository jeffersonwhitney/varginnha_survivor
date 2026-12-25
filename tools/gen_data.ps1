# Generates the Slice 0 data resources (.tres) for enemies, weapons, upgrades and props.
# Run once from the project root: powershell -File tools/gen_data.ps1
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot

function Write-File([string]$relativePath, [string]$content) {
    $full = Join-Path $root $relativePath
    $dir = Split-Path -Parent $full
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    # UTF8 without BOM: Godot's .tres parser rejects a leading BOM.
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($full, $content, $utf8NoBom)
    Write-Host "wrote $relativePath"
}

# ------------------------------------------------------------------ enemies
$enemies = @(
    @{ id = 'soldier';   tier = 0; mesh = 'CapsuleMesh'; meshProps = "radius = 0.32`nheight = 1.75"; hp = 20.0;  speed = 2.6; dmg = 4.0;  interval = 2.4; range = 8.0; radius = 0.4;  armor = 0.0;  xp = 3;  green = 0.60; blue = 0.04; wave = 1; max = 96; color = '0.34, 0.37, 0.31, 1' },
    @{ id = 'scientist'; tier = 1; mesh = 'CapsuleMesh'; meshProps = "radius = 0.30`nheight = 1.70"; hp = 14.0;  speed = 3.2; dmg = 5.0;  interval = 0.9; range = 1.5; radius = 0.38; armor = 0.0;  xp = 3;  green = 0.60; blue = 0.05; wave = 1; max = 64; color = '0.86, 0.87, 0.85, 1' },
    @{ id = 'hazmat';    tier = 2; mesh = 'CapsuleMesh'; meshProps = "radius = 0.38`nheight = 1.85"; hp = 45.0;  speed = 2.2; dmg = 12.0; interval = 1.1; range = 1.7; radius = 0.46; armor = 0.20; xp = 6;  green = 0.70; blue = 0.10; wave = 2; max = 64; color = '0.92, 0.80, 0.18, 1' },
    @{ id = 'drone';     tier = 3; mesh = 'BoxMesh';     meshProps = "size = Vector3(0.70, 0.32, 0.70)"; hp = 30.0; speed = 5.0; dmg = 6.0;  interval = 0.8; range = 6.0; radius = 0.45; armor = 0.05; xp = 8;  green = 0.65; blue = 0.12; wave = 3; max = 32; color = '0.22, 0.42, 0.48, 1' },
    @{ id = 'apc';       tier = 4; mesh = 'BoxMesh';     meshProps = "size = Vector3(2.60, 1.60, 5.00)"; hp = 600.0; speed = 3.0; dmg = 26.0; interval = 1.6; range = 3.2; radius = 1.7;  armor = 0.35; xp = 30; green = 0.90; blue = 0.35; wave = 4; max = 8;  color = '0.26, 0.30, 0.20, 1' }
)
foreach ($e in $enemies) {
    $content = @"
[gd_resource type="Resource" script_class="EnemyArchetype" load_steps=3 format=3]

[ext_resource type="Script" path="res://src/data/enemy_archetype.gd" id="1"]

[sub_resource type="$($e.mesh)" id="Mesh_1"]
$($e.meshProps)

[resource]
script = ExtResource("1")
id = &"$($e.id)"
tier = $($e.tier)
mesh = SubResource("Mesh_1")
max_hp = $($e.hp)
move_speed = $($e.speed)
damage = $($e.dmg)
attack_interval = $($e.interval)
attack_range = $($e.range)
body_radius = $($e.radius)
armor = $($e.armor)
xp_value = $($e.xp)
green_crystal_chance = $($e.green)
blue_crystal_chance = $($e.blue)
wave_min = $($e.wave)
spawn_weight = 1.0
max_instances = $($e.max)
is_elite = false
color = Color($($e.color))
bob_amplitude = 0.06
bob_speed = 6.0
"@
    Write-File "data/enemies/$($e.id).tres" $content
}

# ------------------------------------------------------------------ weapons
$weapons = @(
    @{ id = 'pulse_rifle'; name = 'Pulse Rifle'; dmg = 12.0; cd = 0.35; range = 12.0; pierce = 0; splash = 0.0; fx = 0; fxColor = '1.0, 0.62, 0.18, 1'; fxSpeed = 70.0 },
    @{ id = 'arc_emitter'; name = 'Arc Emitter'; dmg = 9.0;  cd = 0.50; range = 8.5;  pierce = 2; splash = 0.0; fx = 1; fxColor = '0.35, 1.0, 0.65, 1'; fxSpeed = 0.0 },
    @{ id = 'plasma_orb';  name = 'Plasma Orb';  dmg = 26.0; cd = 1.20; range = 10.0; pierce = 0; splash = 2.5; fx = 2; fxColor = '0.55, 0.45, 1.0, 1'; fxSpeed = 26.0 }
)
foreach ($w in $weapons) {
    $content = @"
[gd_resource type="Resource" script_class="WeaponDef" load_steps=2 format=3]

[ext_resource type="Script" path="res://src/data/weapon_def.gd" id="1"]

[resource]
script = ExtResource("1")
id = &"$($w.id)"
display_name = "$($w.name)"
base_damage = $($w.dmg)
base_cooldown = $($w.cd)
attack_range = $($w.range)
pierce = $($w.pierce)
splash_radius = $($w.splash)
splash_ratio = 0.6
fx_style = $($w.fx)
fx_color = Color($($w.fxColor))
fx_speed = $($w.fxSpeed)
"@
    Write-File "data/weapons/$($w.id).tres" $content
}

# ------------------------------------------------------------------ upgrades
$upgrades = @(
    @{ id = 'upg_armor';        title = 'Placas Balisticas';     desc = '+8% de resistencia ao dano.';              rarity = 0; weight = 1.0; max = 5; hp = 0.0;  speed = 0.0;  dmg = 0.0;  aspd = 0.0;  range = 0.0; magnet = 0.0;  armor = 0.08; regen = 0.0; weapon = '' },
    @{ id = 'upg_damage';       title = 'Frequencia Instavel';   desc = '+15% de dano em todas as armas.';         rarity = 0; weight = 1.0; max = 6; hp = 0.0;  speed = 0.0;  dmg = 0.15; aspd = 0.0;  range = 0.0; magnet = 0.0;  armor = 0.0;  regen = 0.0; weapon = '' },
    @{ id = 'upg_extra_arc';    title = 'Emissor de Arco';       desc = 'Nova arma automatica: ate 3 alvos.';      rarity = 1; weight = 0.7; max = 1; hp = 0.0;  speed = 0.0;  dmg = 0.0;  aspd = 0.0;  range = 0.0; magnet = 0.0;  armor = 0.0;  regen = 0.0; weapon = 'arc_emitter' },
    @{ id = 'upg_extra_plasma'; title = 'Orbe de Plasma';        desc = 'Nova arma automatica com explosao.';     rarity = 2; weight = 0.5; max = 1; hp = 0.0;  speed = 0.0;  dmg = 0.0;  aspd = 0.0;  range = 0.0; magnet = 0.0;  armor = 0.0;  regen = 0.0; weapon = 'plasma_orb' },
    @{ id = 'upg_magnet';       title = 'Campo Magnetico';       desc = '+40% no raio de atracao dos cristais.';    rarity = 0; weight = 1.0; max = 4; hp = 0.0;  speed = 0.0;  dmg = 0.0;  aspd = 0.0;  range = 0.0; magnet = 0.40; armor = 0.0;  regen = 0.0; weapon = '' },
    @{ id = 'upg_range';        title = 'Lente de Longo Alcance'; desc = '+2 m de alcance das armas.';              rarity = 0; weight = 1.0; max = 4; hp = 0.0;  speed = 0.0;  dmg = 0.0;  aspd = 0.0;  range = 2.0; magnet = 0.0;  armor = 0.0;  regen = 0.0; weapon = '' },
    @{ id = 'upg_rapid';        title = 'Sobrecarga';            desc = '+12% de velocidade de ataque.';            rarity = 1; weight = 0.9; max = 5; hp = 0.0;  speed = 0.0;  dmg = 0.0;  aspd = 0.12; range = 0.0; magnet = 0.0;  armor = 0.0;  regen = 0.0; weapon = '' },
    @{ id = 'upg_regen';        title = 'Tecido Regenerativo';   desc = 'Recupera 1.5 de vida por segundo.';        rarity = 1; weight = 0.8; max = 4; hp = 0.0;  speed = 0.0;  dmg = 0.0;  aspd = 0.0;  range = 0.0; magnet = 0.0;  armor = 0.0;  regen = 1.5; weapon = '' },
    @{ id = 'upg_speed';        title = 'Reflexo Rapido';        desc = '+10% de velocidade de movimento.';         rarity = 0; weight = 1.0; max = 4; hp = 0.0;  speed = 0.10; dmg = 0.0;  aspd = 0.0;  range = 0.0; magnet = 0.0;  armor = 0.0;  regen = 0.0; weapon = '' },
    @{ id = 'upg_vitality';     title = 'Nucleo Vital';          desc = '+20 de vida maxima.';                     rarity = 0; weight = 1.1; max = 5; hp = 20.0; speed = 0.0;  dmg = 0.0;  aspd = 0.0;  range = 0.0; magnet = 0.0;  armor = 0.0;  regen = 0.0; weapon = '' }
)
foreach ($u in $upgrades) {
    $content = @"
[gd_resource type="Resource" script_class="UpgradeDef" load_steps=2 format=3]

[ext_resource type="Script" path="res://src/data/upgrade_def.gd" id="1"]

[resource]
script = ExtResource("1")
id = &"$($u.id)"
title = "$($u.title)"
description = "$($u.desc)"
rarity = $($u.rarity)
weight = $($u.weight)
max_stacks = $($u.max)
max_hp_add = $($u.hp)
move_speed_mult = $($u.speed)
damage_mult = $($u.dmg)
attack_speed_mult = $($u.aspd)
range_add = $($u.range)
pickup_radius_mult = $($u.magnet)
armor_add = $($u.armor)
regen_per_sec = $($u.regen)
grant_weapon_id = &"$($u.weapon)"
"@
    Write-File "data/upgrades/$($u.id).tres" $content
}

# ------------------------------------------------------------------ props
$props = @(
    @{ id = 'grass';      fbx = 'Grass-convcol.fbx';             height = 0.45; blocking = 'false'; density = 6.0; max = 8; radius = 0.0;  shadow = 'false'; isGrass = 'true';  jitter = 'Vector2(0.75, 1.30)' },
    @{ id = 'bush';       fbx = 'Bush_1-convcol.fbx';            height = 1.10; blocking = 'false'; density = 2.0; max = 3; radius = 0.0;  shadow = 'true';  isGrass = 'false'; jitter = 'Vector2(0.80, 1.20)' },
    @{ id = 'log';        fbx = 'WoodLog_Moss-convcol.fbx';      height = 0.75; blocking = 'true';  density = 1.0; max = 2; radius = 0.55; shadow = 'true';  isGrass = 'false'; jitter = 'Vector2(0.85, 1.15)' },
    @{ id = 'rock';       fbx = 'Rock_1-convcol.fbx';            height = 1.10; blocking = 'true';  density = 1.0; max = 3; radius = 0.60; shadow = 'true';  isGrass = 'false'; jitter = 'Vector2(0.70, 1.30)' },
    @{ id = 'tree';       fbx = 'CommonTree_1-convcol.fbx';      height = 5.50; blocking = 'true';  density = 3.0; max = 4; radius = 0.35; shadow = 'true';  isGrass = 'false'; jitter = 'Vector2(0.80, 1.20)' },
    @{ id = 'tree_dead';  fbx = 'CommonTree_Dead_1-convcol.fbx'; height = 4.80; blocking = 'true';  density = 2.0; max = 3; radius = 0.30; shadow = 'true';  isGrass = 'false'; jitter = 'Vector2(0.80, 1.20)' },
    @{ id = 'birch_dead'; fbx = 'BirchTree_Dead_1-convcol.fbx';  height = 4.30; blocking = 'true';  density = 1.0; max = 2; radius = 0.25; shadow = 'true';  isGrass = 'false'; jitter = 'Vector2(0.85, 1.15)' }
)
foreach ($p in $props) {
    $content = @"
[gd_resource type="Resource" script_class="PropDef" load_steps=3 format=3]

[ext_resource type="Script" path="res://src/data/prop_def.gd" id="1"]
[ext_resource type="PackedScene" path="res://assets/props/nature/$($p.fbx)" id="2"]

[resource]
script = ExtResource("1")
id = &"$($p.id)"
scene = ExtResource("2")
target_height = $($p.height)
scale_jitter = $($p.jitter)
collision_radius = $($p.radius)
blocking = $($p.blocking)
density = $($p.density)
max_per_chunk = $($p.max)
cast_shadow = $($p.shadow)
is_grass = $($p.isGrass)
"@
    Write-File "data/props/$($p.id).tres" $content
}

# ------------------------------------------------------------------ default loadout
Write-File 'data/loadouts/default_et.tres' @"
[gd_resource type="Resource" script_class="LoadoutConfig" load_steps=2 format=3]

[ext_resource type="Script" path="res://src/data/loadout_config.gd" id="1"]

[resource]
script = ExtResource("1")
display_name = "ET"
skin_id = 0
accent_color = Color(0.35, 0.95, 0.55, 1)
accessory_ids = PackedStringArray("antenna")
starting_weapon_id = &"pulse_rifle"
"@

Write-Host 'data generation done'
