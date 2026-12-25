# Varginha Survivor — Slice 0 (protótipo co-op em rede local)

Roguelite horde-survival isométrico 3D em Godot 4.8 (GDScript), co-op de até 5 ETs
por ENet. Atmosfera sombria de mata noturna, horda autoritativa no host renderizada
por `MultiMeshInstance3D` e mapa procedural determinístico por seed.

## Requisitos

- Godot **4.8** (testado com `Godot_v4.8-stable_win64`, Forward+, Jolt Physics, D3D12).
- Abrir a pasta do projeto no editor (`project.godot`) e rodar com `F5`.

## Como jogar (2 a 5 instâncias no mesmo PC)

1. `F5` abre o menu (HOSPEDAR / ENTRAR / PRONTO / INICIAR PARTIDA).
2. Em uma janela: **HOSPEDAR** → **PRONTO**.
3. Nas outras: **ENTRAR** (IP `127.0.0.1`) → **PRONTO**.
4. O host só habilita **INICIAR PARTIDA** quando todos estão prontos.
5. Dentro da run: `WASD` move, ataques são automáticos, `ESC` abre/fecha Settings.

Para abrir 5 janelas de uma vez: `Debug → Customize Run Instances… → 5` e `F5`.
Alternativa: rodar `godot --path .` em processos separados.

Controles: `move_left/right/forward/back` (W/A/S/D), `dash` (Shift, reservado),
`interact` (E, reservado), `toggle_settings` (Esc).

## Testes automáticos (headless)

```powershell
$g = 'C:\Users\Nordil\Downloads\Godot_v4.8-stable_win64.exe\Godot_v4.8-stable_win64_console.exe'
$proj = 'C:\Users\Nordil\Desktop\varginnha_survivor'

# 1) Benchmark da horda: 250 inimigos x 600 ticks (orçamento: 2 ms por passo)
& $g --headless --path $proj res://tests/bench_horde.tscn

# 2) Smoke test de rede (2 processos): host em uma janela, cliente em outra
Start-Process $g -ArgumentList '--headless','--path',$proj,'res://tests/net_smoke.tscn','--','--role=host'
Start-Sleep 2
Start-Process $g -ArgumentList '--headless','--path',$proj,'res://tests/net_smoke.tscn','--','--role=client'
```

Resultados medidos nesta máquina (Slice 0):

| Teste | Resultado |
|---|---|
| `bench_horde` (250 inimigos, 15 Hz) | **1,62 ms/passo** (≈ 0,41 ms/frame a 60 fps) — PASS |
| Snapshot da horda | 2006 bytes → **19,6 KB/s por cliente** a 10 Hz |
| `net_smoke` host vs cliente | mesmo seed, 21 inimigos e 8 cristais idênticos nos dois lados |
| Movimento replicado | posição final do ET do host idêntica nas duas instâncias |
| Level-up | 40 XP no ET remoto → 2 ofertas → cliente escolhe → host aplica → broadcast |
| Erros de script | 0 no host, 0 no cliente |

## Estrutura

```
assets/            rig do ET (anims renomeadas idle/run/jump), 23 FBX do Nature Pack, texturas, shaders
data/              .tres: enemies(5), weapons(3), upgrades(10), props(7), loadouts(1)
src/core/          Consts (tuning/rede), Game e EventBus (autoloads)
src/data/          LoadoutConfig, EnemyArchetype, UpgradeDef, WeaponDef, PropDef
src/network/       NetworkManager (todos os RPCs), NetProtocol, PlayerRoster, MatchConfig, PlayerInputState
src/entities/      player.tscn/gd, PlayerStats, AutoAttackController, isometric_camera
src/horde/         HordeSim (arrays + grid), HordeSpawner (ondas), HordeRenderer (MultiMesh), HordeManager
src/pickups/       CrystalPickupSystem (pooling verde/azul + ímã + XP)
src/map/           ProceduralMapGenerator (chunks por seed), PropMeshCache, atmosphere
src/progression/   XpCurve, UpgradePool
src/ui/            hud/, upgrade_select/, menu/
scenes/            main/orchestrator.tscn (menu), arena/arena.tscn
tests/             bench_horde.tscn, net_smoke.tscn
tools/gen_data.ps1 gera os .tres base (UTF-8 sem BOM)
```

## Arquitetura de rede

| Fluxo | Canal | Modo | Taxa | Payload |
|---|---|---|---|---|
| Input cliente → host | 1 | `unreliable_ordered` | 20 Hz | 5 B (`PlayerInputState`) |
| Snapshot horda host → clientes | 2 | `unreliable` | 10 Hz | 6 B + 8 B/inimigo |
| Snapshot cristais | 2 | `unreliable` | 5 Hz | 2 B + 7 B/cristal |
| Estado dos ETs (5× `MultiplayerSynchronizer`) | 0 | reliable | 30 Hz | pos/rot/anim/hp/nível/xp |
| Eventos (spawn/morte/level-up/upgrade) | 3 | `reliable` | burst | 4–32 B |

- Host autoritativo: spawn, HP, dano, drops, XP, level-up, estado crítico dos ETs.
- Clientes **não simulam** horda: só interpolam snapshots.
- `HordeSim` roda a 15 Hz em arrays `Packed*` (sem nós, sem física, sem navegação),
  com grid espacial sem alocação, separação limitada a 8 vizinhos e LOD acima de 50 m.

## Escopo do Slice 0

Incluído: menu host/join/ready (até 5), seed sincronizada, arena procedural determinística
com props do Nature Pack, névoa noturna + luz por ET, 5 ETs com rig animado e loadout
(skin por shader + acessório em `BoneAttachment3D`), horda com escalonamento por onda
(soldado/cientista → HAZMAT → drone → APC), auto-attack hitscan, cristais com ímã/XP,
level-up com 3 cartas, HUD tático (cards, onda/timer/barra, settings, minimapa, upgrades).

Fora do Slice 0 (próximas fatias): lobby 3D vivo, minimapa com direção de ameaças,
elites/veículos como cenas completas com animação, dash, névoa radial por `FogVolume`
com shader, modo Fases com extração, modo Endless, retarget ActorCore, SFX/VFX de disparo.
