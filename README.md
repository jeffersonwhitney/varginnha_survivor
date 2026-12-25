# Varginha Survivor — Slice 0.5 (protótipo co-op em rede local)

Roguelite horde-survival isométrico 3D em Godot 4.8 (GDScript), co-op de até 5 ETs
por ENet. Mapa procedural determinístico por seed, horda autoritativa no host
renderizada por `MultiMeshInstance3D`, ciclo dia/noite sincronizado, HUD estilo
*survivor* (referência: render do mockup) e menu com splash-art.

## Requisitos

- Godot **4.8** (testado com `Godot_v4.8-stable_win64`, Forward+, Jolt Physics, D3D12).
- Abrir a pasta do projeto no editor (`project.godot`) e rodar com `F5`.
- O erro "Couldn't connect to the GDScript language server (127.0.0.1:6008)" no VS Code
  só significa que o editor Godot não está aberto no projeto: abra o editor e clique em
  *Retry* no aviso.

## Como jogar

**Solo (offline):** `F5` → aba **JOGAR** → **JOGAR**. Sem rede, tudo roda em processo.

**Co-op (2 a 5 instâncias no mesmo PC):**

1. Em uma janela: **HOSPEDAR** → **PRONTO**.
2. Nas outras: **ENTRAR** (IP `127.0.0.1`) → **PRONTO**.
3. O host só habilita **INICIAR PARTIDA** quando todos estão prontos.

Para abrir 5 janelas de uma vez: `Debug → Customize Run Instances… → 5` e `F5`.

**Aba PERSONAGEM (antes do play):** nome, cor do ET (4 presets de skin), itens
equipáveis (antena, mochila, visor, chapéu, óculos, capa, armadura — prévia em
primitivas, prontos para trocar por modelos reais em `Player._build_accessory_node`)
e uma **prévia 3D ao vivo** do ET no canto direito: atualiza na hora ao trocar cor/item,
fica em idle olhando para os lados com calma e gira ao clicar/arrastar com o botão esquerdo.

**Modelos de inimigos (drop-in):** coloque `assets/characters/enemies/<id>.glb|.gltf|.fbx|.tscn`
com `id` = `soldier`, `scientist`, `hazmat`, `drone` ou `apc`. O jogo detecta o arquivo no
boot, usa a malha no lugar da cápsula/caixa, normaliza a altura pela do placeholder
(soldado 1,75 m, cientista 1,70 m, HAZMAT 1,85 m, drone 0,32 m, APC 1,60 m), mantém
textura ou cores de vértice e o flash de dano continua funcionando
(`horde_model.gdshader`). Use malhas estáticas (sem skin). Sem arquivo, os placeholders
atuais continuam valendo.

## Controles e regras

| Ação | Tecla | Notas |
|---|---|---|
| Mover | `W A S D` | relativo à câmera |
| Dash | `Espaço` | `dash` (reservado no Slice 0) |
| Interagir | `E` | `interact` (reservado) |
| Pausa / ajustes | `Esc` | **offline pausa o jogo**; online só abre o menu (o host continua) |
| Escolher carta | clique ou `1` / `2` / `3` | o level-up pausa o jogo no offline |

- Ataques são automáticos; os projéteis são visíveis (traçantes, arco e orbe).
- **Ataques dos inimigos são visíveis e dão para desviar:** o **soldado é fuzileiro**
  (para a 8 m e atira), assim como o **drone** (6 m) e o **APC** (3,2 m); cientista e
  HAZMAT continuam corpo-a-corpo com golpe curto. O projétil inimigo **viaja** (13 m/s)
  e só causa dano ao chegar em você — se você sair da frente, ele erra. Cada ataque tem
  som próprio (`enemy_shot` / `enemy_slash`).
  Ao levar dano, o ET pisca em vermelho e o HUD mostra uma vinheta vermelha + uma seta
  apontando para quem bateu (direção calculada pela câmera; replicada via `hurt_from_x/z`).
- **4 personagens jogáveis** (Classic / Ash / Toxic / Ember) — cada um com modelo 3D
  próprio (GLB) rigado no esqueleto Mixamo compartilhado do ET, então as animações
  idle/corrida/pulo tocam em todos; troque na aba **PERSONAGEM** do menu (a cor de
  contorno de cada um é a futura cor da habilidade).

- Levar dano pisca o ET em vermelho (skin + luz).
- Movimentação do ET: por padrão toca o clip de **corrida** (`Locomotion.ANIMATION`, com
  braços/pernas animados) sobre uma camada procedural de pulo/inclinação/balanço. Troque
  para `PROCEDURAL` no `player.tscn` se quiser só o glide alienígena;
  `hop_height`/`hop_hz`/`lean_degrees`/`sway_degrees` ajustam a energia do pulo.
- Ritmo da horda: onda dura 60 s e o teto/taxa de spawn escala com o tamanho da equipe
  (`0,55 + 0,15 × jogadores`), então solo é bem mais tranquilo que 5 ETs. Inimigos
  nascem no anel de 16–23 m (fora do enquadramento) e já aparecem na posição de spawn.
- **Captura / game over:** no offline o primeiro *down* é a captura; no online a equipe
  é capturada quando **todos** os ETs caem ao mesmo tempo (um down isolado ainda revive).
  A tela "VOCÊ FOI CAPTURADO" mostra onda/tempo/abates/nível e oferece **JOGAR NOVAMENTE**
  (novo seed) e **VOLTAR AO MENU**.

## Câmera, luz e ciclo dia/noite

- Câmera ortográfica fixa em `-50°` de pitch com zoom fechado (`ortho_size = 12`,
  ~12 m de altura visível), seguindo o ET local.
- `atmosphere.gd` roda um ciclo completo em 300 s (começa no fim da tarde, entra na
  noite, amanhece e volta ao dia). A fase é derivada de `map_seed` + `Game.run_time`,
  então host e clientes ficam sempre no mesmo horário sem tráfego extra.
- Noite: névoa densa, luar azul, glow alto e luz verde pessoal de cada ET.

## Áudio e ícones (sem binários no repositório)

- `src/audio/sfx_synth.gd` sintetiza todos os SFX em `AudioStreamWAV` na hora
  (tiro, acerto, morte, dano, cristal, level-up, onda, captura, UI, ambiente em loop).
- Para usar um pacote real, basta soltar `assets/audio/<id>.wav` ou `.ogg`
  (`shoot_pulse`, `hit`, `kill`, `hurt`, `crystal`, `level_up`, ...): o override é
  detectado automaticamente e o som sintetizado deixa de ser usado.
- `AudioManager` cria os buses `SFX` e `Ambience`, controla volumes (persistidos em
  `user://audio.cfg`) e faz throttle por som para a horda não saturar o mixer.
- Ícones: `tools/gen_icons.ps1` gera os 37 SVGs de `assets/ui/icons/`
  (upgrades `upg_*`, armas `wpn_*`, UI `ui_*`, itens `item_*`).

## Testes automáticos (headless)

```powershell
$g = 'C:\Users\Nordil\Downloads\Godot_v4.8-stable_win64.exe\Godot_v4.8-stable_win64_console.exe'
$proj = 'C:\Users\Nordil\Desktop\varginnha_survivor'

# 1) Benchmark da horda: 250 inimigos x 600 ticks (orçamento: 2 ms por passo)
& $g --headless --path $proj res://tests/bench_horde.tscn

# 2) Smoke do fluxo solo: menu -> JOGAR -> dano -> level-up (pausa) -> captura -> retry -> menu
& $g --headless --path $proj res://tests/solo_smoke.tscn

# 3) Smoke de rede (2 processos): host em uma janela, cliente em outra
Start-Process $g -ArgumentList '--headless','--path',$proj,'res://tests/net_smoke.tscn','--','--role=host'
Start-Sleep 2
Start-Process $g -ArgumentList '--headless','--path',$proj,'res://tests/net_smoke.tscn','--','--role=client'
```

Resultados medidos nesta máquina (Slice 0.5):

| Teste | Resultado |
|---|---|
| `bench_horde` (250 inimigos, 15 Hz) | **1,9–2,7 ms/passo** (varia com a carga da máquina; orçamento 2 ms) |
| Snapshot da horda | 2006 bytes → **19,6 KB/s por cliente** a 10 Hz |
| `solo_smoke` | **RESULT: OK** — 13/13 checks (menu, snap de spawn no renderer, swap-remove sem linhas duplicadas, arena, flash de dano + seta de direção, pausa no level-up, FX de tiro, ataque inimigo real da simulação com dano + FX, captura, retry, volta ao menu) |
| `net_smoke` host vs cliente | mesmo seed, mesma contagem de inimigos e cristais nos dois lados (`RESULT: OK`, sem warnings) |
| Level-up online | 40 XP no ET remoto → 2 ofertas → cliente escolhe → host aplica → broadcast |

## Estrutura

```
assets/            rig do ET (anims idle/run/jump), 23 FBX do Nature Pack, texturas, shaders
assets/ui/         icons/*.svg (gerados por tools/gen_icons.ps1), menu/splash_art.jpeg
data/              .tres: enemies(5), weapons(3), upgrades(10), props(7), loadouts(1)
src/core/          Consts (tuning/rede), Game (estado + pausa offline) e EventBus (autoloads)
src/audio/         SfxSynth (WAV procedural) e AudioManager (autoload de buses/vozes/volumes)
src/data/          LoadoutConfig, AccessoryCatalog, EnemyArchetype, UpgradeDef, WeaponDef, PropDef
src/fx/            ProjectileFx (traçantes/arco/orbe em MultiMesh aditivo)
src/network/       NetworkManager (todos os RPCs), NetProtocol, PlayerRoster, MatchConfig, PlayerInputState
src/entities/      player.tscn/gd, PlayerStats, AutoAttackController, isometric_camera
src/horde/         HordeSim (arrays + grid), HordeSpawner (ondas), HordeRenderer (MultiMesh), EnemyModelData, HordeManager
src/pickups/       CrystalPickupSystem (pooling verde/azul + ímã + XP)
src/map/           ProceduralMapGenerator (chunks por seed), PropMeshCache, atmosphere (dia/noite)
src/progression/   XpCurve, UpgradePool
src/ui/            ui_style.gd, menu/, hud/ (cards, nameplates, minimap), upgrade_select/, pause/, game_over/
scenes/            main/orchestrator.tscn (menu), arena/arena.tscn
tests/             bench_horde, net_smoke, solo_smoke (+ reporters)
tools/             gen_data.ps1 (recursos .tres), gen_icons.ps1 (ícones SVG)
```

## Arquitetura de rede

| Fluxo | Canal | Modo | Taxa | Payload |
|---|---|---|---|---|
| Input cliente → host | 1 | `unreliable_ordered` | 20 Hz | 5 B (`PlayerInputState`) |
| Snapshot horda host → clientes | 2 | `unreliable` | 10 Hz | 6 B + 8 B/inimigo |
| Snapshot cristais | 2 | `unreliable` | 5 Hz | 2 B + 7 B/cristal |
| Traçante de disparo (cosmético) | 2 | `unreliable` | por tiro | 9 B (arma + 4 posições quantizadas) |
| Ataque inimigo (cosmético) | 2 | `unreliable` | por golpe | 9 B (arquétipo + 4 posições quantizadas) |
| Estado dos ETs (5× `MultiplayerSynchronizer`) | 0 | reliable | 30 Hz | pos/rot/anim/hp/nível/xp/hurt_serial/hurt_from |
| Eventos (spawn/morte/level-up/upgrade/captura) | 3 | `reliable` | burst | 4–40 B (spawn leva id + arquétipo + x/z) |

- Host autoritativo: spawn, HP, dano, drops, XP, level-up, estado crítico dos ETs e a
  decisão de captura (game over).
- Clientes **não simulam** horda: só interpolam snapshots. O pause só existe offline
  (`Game.set_pause_reason` ignora a pausa quando existe peer ENet).
- `HordeSim` roda a 15 Hz em arrays `Packed*` (sem nós, sem física, sem navegação),
  com grid espacial sem alocação, separação limitada a 8 vizinhos e LOD acima de 50 m.
- Projéteis são puramente cosméticos: `EventBus.shot_fired` alimenta o `ProjectileFx` no
  host (local) e nos clientes (via RPC de 9 bytes); o hitscan da simulação não mudou.

## Escopo do Slice 0.5

Incluído: menu com splash-art + aba de personagem, atalho **JOGAR** solo offline, lobby
host/join/ready (até 5), seed sincronizada, arena procedural determinística com props do
Nature Pack, ciclo dia/noite sincronizado, câmera ortográfica em -50° com zoom fechado,
4 ETs com rig Mixamo animado (4 modelos GLB próprios compartilhando o mesmo esqueleto +
animações; 7 itens em `BoneAttachment3D` com posicionamento corrigido),
horda com escalonamento por onda (soldado/cientista → HAZMAT → drone → APC), auto-attack
hitscan com projéteis visíveis, flash vermelho ao levar dano, cristais com ímã/XP,
level-up com 3 cartas (pausa offline, teclas 1/2/3, ícone grande por power-up), HUD estilo survivor (XP/nível, onda +
barra da horda, abates, cards com avatar, nameplates no mundo, atalhos, build em ícones),
pausa com mixer de áudio, tela de captura com retry/menu, pacote de SFX procedural e
pacote de 37 ícones SVG.

Fora do Slice 0.5 (próximas fatias): modelos reais para chapéu/óculos/capa/armadura,
armas visíveis nas mãos, minimapa com direção de ameaças, elites/veículos como cenas
completas com animação, dash, névoa radial por `FogVolume`, modo Fases com extração,
modo Endless, retarget ActorCore.

