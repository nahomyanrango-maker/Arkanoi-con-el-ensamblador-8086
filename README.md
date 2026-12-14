# Arkanoid 8086

A Breakout/Arkanoid game written in **Intel 8086 assembly** for the Computer Architecture final exam (2026-2). It runs in DOSBox in **CGA mode (320×200, 4 colors)**, with sound from the **PC speaker**. It has **5 levels inspired by Bible stories**, with power-ups, hazards and a final boss: Goliath.

The game is built on the *8086 Assembly – Pong* tutorial series by Programming Dimension. The second paddle of Pong was replaced by a wall of destructible bricks.

**Video:** https://youtu.be/g9w7GKALR_E?si=LFvmX4wmrcG71NiC

| Title screen | Main menu | Level card |
|---|---|---|
| ![Title screen](screenshots/title.png) | ![Main menu](screenshots/menu.png) | ![Level card](screenshots/level_card.png) |

| 1 · The Creation | 2 · Noah's Ark | 3 · Walls of Jericho |
|---|---|---|
| ![Level 1](screenshots/level1_creation.png) | ![Level 2](screenshots/level2_noah.png) | ![Level 3](screenshots/level3_jericho.png) |

| 4 · The Red Sea | 5 · David vs Goliath |
|---|---|
| ![Level 4](screenshots/level4_red_sea.png) | ![Level 5](screenshots/level5_goliath.png) |

| Game over | Victory |
|---|---|
| ![Game over](screenshots/game_over.png) | ![You win](screenshots/you_win.png) |

---

## How to assemble and run

You need **DOSBox** with **MASM** and **LINK**, set up as in episode 02 of the tutorial (*Preparing Our Workspace*).

1. Copy `PONG.ASM` into the folder that has `MASM.EXE` and `LINK.EXE` (for example `C:\8086`).
2. Open DOSBox and go to that folder:
   ```
   mount c c:\8086
   c:
   ```
3. Assemble, link and run the game with the same commands as the tutorial:
   ```
   masm /a pong.asm
   link pong
   pong
   ```

| Command | What it does | What you do |
|---|---|---|
| `masm /a pong.asm` | Assembles the source into `PONG.OBJ`. The `/a` option puts the segments in alphabetical order, as in the tutorial. | MASM asks a few questions (object file, source listing, cross-reference). Press **Enter** for each one. It should end with `0 Severe Errors`. |
| `link pong` | Links `PONG.OBJ` into the program `PONG.EXE`. | LINK asks a few questions (run file, list file, libraries). Press **Enter** for each one. |
| `pong` | Runs the game. | Play. |

To skip the questions, end the first two commands with a semicolon: `masm /a pong.asm;` and `link pong;`.

The file is called `PONG.ASM` because the game grew out of the tutorial's Pong project, so it keeps the same file name and the same commands.

### Emulator settings

- The default DOSBox settings work (`cycles=auto`, PC speaker on). Nothing needs to be changed.
- The speed of the game does not depend on `cycles`. The game draws one frame each time the DOS clock changes (about 18 frames per second), so it runs at the same speed on any computer. More cycles only make the drawing smoother.
- `Alt+Enter` switches DOSBox to full screen and back.
- To play with the mouse, click inside the DOSBox window. `Ctrl+F10` releases the mouse.
- The comments in the source are in Spanish and the file is saved as UTF-8 (for the accents). Open it in an editor such as VS Code or Notepad++. The assembler ignores comments, so the accents don't affect it.

---

## How to play

| Key | Action |
|---|---|
| `A` / `D`, `←` / `→` or the **mouse** | Move the paddle |
| `Space` or **left click** | Launch the ball. In level 3, shoot an arrow. |
| `P` | Pause / resume |
| `Esc` | Back to the main menu |
| `S` / `E` (main menu) | Start a game / exit to DOS |
| `R` / `E` (end screen) | Play again / main menu |
| `N` | Skip the current level (demo shortcut) |

- **Goal:** break every breakable brick to finish the level. In level 5, break Goliath's forehead to win.
- **Lives:** you start with **3 lives**, shown as crowns in the top right corner. You lose a life when every ball falls past the paddle, or when a hazard touches the paddle. At 0 lives the game shows **GAME OVER** with the final score.
- **Paddle:** it has 6 zones. A ball that hits near an edge bounces at a steep angle, and one that hits near the center bounces almost straight up.

| Scoring | Points |
|---|---|
| Hit a brick that doesn't break yet (it cracks) | 10 |
| Break a brick | 20 for each hit it needed (20, 40 or 60) |
| Catch any item | 50 |
| Grapes (extra) | +100 |
| Break Goliath's forehead | 1000 |

The high score is kept while the program is running.

---

## Modifications to Pong

### Required by the exam

| Required modification | In this game |
|---|---|
| Replace the second paddle with a grid of destructible blocks (at least 3–4 rows) | A grid of 13 × 14 bricks, with a different map in each level. Bricks need 1, 2, 3 or 5 hits and show cracks. Towers never break. |
| Lives system (3 lives) | 3 crowns at the start and a GAME OVER screen at 0 lives. Some items give extra lives (9 at most). |
| Power-up (optional) | Wider paddle (apple, piece of wood) and slower ball (dove), plus the extra items below. |

### Extras

- **5 levels**, each one with its own CGA palette, background color, brick map, music and items.
- **Level transitions:** the screen flashes with a fanfare, two brick curtains close it, and a level card shows the name of the level and two tips.
- **More items:** shorter paddle (water drop), multiball (3 balls), +100 points (grapes), trumpet (every stone brick gets a hit), and items that give a life (crown, fish, bread, stone).
- **Arrows:** in level 3 the paddle shoots arrows that break bricks.
- **Hazards** that take lives: the snake (level 1), bombs (level 3) and Goliath's spears (level 5).
- **Final boss:** Goliath. His forehead needs 5 hits.
- **Title screen, animated main menu and end screen** with the final score, the high score and fireworks after a victory.
- **Original music** for the title screen and for each level, about 10 different sound effects and short melodies (start, lost life, game over, victory), all on the PC speaker. The music never stops the game.
- **Mouse support**, pause, and a skip-level key for demos.

### The levels

Each level is a **text map** of 13 × 14 characters inside the code, so it is easy to read and change.

| # | Level | Design | What's special | Items |
|---|---|---|---|---|
| 1 | **The Creation** | The Tree of Life: green leaves, red fruits, brown trunk | About 11 seconds after the launch, **a snake falls** from the tree (only once). If it touches the paddle you lose **2 lives**. | Apple (wide paddle), grapes (+100), crown (+1 life) |
| 2 | **Noah's Ark** | A wooden ark over green waves, on a blue sea | Wood needs 2 hits | Water drop (shorter paddle), piece of wood (longer paddle), dove (slower ball) |
| 3 | **The Walls of Jericho** | A gray stone wall with towers | Stone needs 3 hits, towers never break. You can **shoot arrows**. **Bombs** fall from the wall: each one that hits the paddle takes 1 life. | Trumpet (every stone gets a hit), crown |
| 4 | **The Red Sea** | Two walls of water and a corridor | Faster ball | Multiball, fish and bread (+1 life each, 3 at most) |
| 5 | **David vs Goliath** | A giant with armor (3 hits), a shield (2 hits) and a glowing forehead (5 hits) | **Final boss.** If you take too long, Goliath throws **spears** at the paddle: each one takes 1 life. | Stones (+1 life, 3 at most), dove, apple |

| Map character | Brick | Hits to break |
|---|---|---|
| `1` `2` `3` | plain brick in color 1, 2 or 3 | 1 |
| `W` | wood | 2 |
| `S` | stone / armor | 3 |
| `D` | exit of the Red Sea | 2 |
| `B` | Goliath's shield | 2 |
| `X` | tower | never |
| `H` | Goliath's forehead | 5 |

---

## Exam requirements

| Requirement | How the game meets it |
|---|---|
| Core mechanics and a clear relation to Pong | Paddle, ball and collisions, with the same game loop and rectangle collision test as the tutorial |
| The modifications for Arkanoid | See *Modifications to Pong* |
| Keyboard control, playable from start to game over | Title → menu → 5 levels → GAME OVER or YOU WIN, all with the keyboard |
| CGA graphics mode | Mode 04h (320×200, 4 colors) through `INT 10h` |
| PC speaker, at least 2 distinct sound effects | Walls, paddle, bricks, cracks, items, arrows, hazards, lives… plus music |
| Well-structured, commented code | 131 procedures with meaningful names. Every procedure has a header and every instruction has a comment. |
| Title/menu screen and game-over screen with the final score | `SHOW_SPLASH_SCREEN`, `DRAW_MAIN_MENU`, `DRAW_GAME_OVER_MENU` |

---

## How the code is organized

Everything is in one file, `PONG.ASM` (about 5,600 lines). Each procedure starts with a header that says what it does, what it receives (`ENTRADA`) and what it returns (`SALIDA`). The program has three segments, as in the tutorial:

- **STACK:** 256 bytes.
- **DATA:** variables, tables, level maps, sprites, music and texts (9,960 bytes).
- **CODE:** the procedures, grouped in sections:

| Section in the code | What it does | Main procedures |
|---|---|---|
| `MAIN` | Entry point and main loop | `MAIN` |
| `PREPARACIÓN DEL JUEGO` | Starts a game and builds a level | `START_NEW_GAME`, `INIT_LEVEL`, `LOAD_LEVEL_BRICKS` |
| `ENTRADA (TECLADO Y RATÓN)` | Keyboard, mouse, paddle, pause | `HANDLE_INPUT`, `HANDLE_MOUSE`, `MOVE_PADDLE`, `LAUNCH_BALL` |
| `PELOTAS` | Ball movement, bounces, lives | `MOVE_BALLS`, `CHECK_PADDLE_COLLISION`, `SET_BOUNCE_ANGLE`, `LOSE_LIVES` |
| `LADRILLOS` | Brick collisions, damage and drawing | `CHECK_BRICK_COLLISION`, `CHECK_CELL`, `DAMAGE_BRICK`, `CHECK_LEVEL_CLEARED` |
| `PODERES (OBJETOS, FLECHAS Y PELIGROS)` | Items, arrows, hazards, timers | `TRY_SPAWN_ITEM`, `APPLY_ITEM`, `MOVE_ARROWS`, `UPDATE_HAZARDS` |
| `DIBUJO DEL JUEGO` | Erases and draws what moves, and the score bar | `ERASE_OBJECTS`, `DRAW_OBJECTS`, `DRAW_PADDLE`, `DRAW_UI` |
| `EFECTOS DE CAMBIO DE NIVEL` | Flash, curtains, level card | `FLASH_SCREEN`, `CLOSE_CURTAIN`, `SHOW_LEVEL_CARD` |
| `PANTALLA DE TÍTULO Y MENÚS` | Title screen, menu, end screen | `SHOW_SPLASH_SCREEN`, `DRAW_LOGO`, `DRAW_MAIN_MENU`, `DRAW_GAME_OVER_MENU` |
| `UTILIDADES DE VIDEO Y TEXTO` | Video mode, palette, pixels, sprites, text | `CLEAR_SCREEN`, `SET_PALETTE`, `FILL_RECT`, `DRAW_SPRITE`, `PRINT_STRING` |
| `SONIDO (PARLANTE DE LA PC)` | Tones, sound effects, melodies, music | `START_TONE`, `PLAY_SOUND`, `PLAY_MELODY`, `MUSIC_TICK` |
| `VARIOS` | Random numbers, keyboard and mouse setup, exit | `RANDOM`, `INIT_MOUSE`, `CONCLUDE_EXIT_GAME` |

### The main loop

The loop has the same structure as the tutorial. It draws a new frame each time the DOS clock changes:

```
CHECK_TIME:
    ; exit? menu? game over? -> go to that screen
    MOV AH,2Ch          ; ask DOS for the time
    INT 21h             ; DL = hundredths of a second
    CMP DL,TIME_AUX     ; same as last time?
    JE CHECK_TIME       ; yes -> keep waiting
    MOV TIME_AUX,DL     ; no -> new frame
    CALL HANDLE_INPUT   ; keyboard (and mouse)
    CALL ERASE_OBJECTS  ; erase everything that moves
    CALL MOVE_BALLS     ; move the balls and check collisions
    ...                 ; arrows, items, hazards, timers
    CALL DRAW_OBJECTS   ; draw everything that moves
    CALL DRAW_UI        ; score, level and lives
    ...                 ; sound, music, level cleared?
    JMP CHECK_TIME      ; next frame
```

### Techniques

| Technique | How it works | Tutorial episode |
|---|---|---|
| Timing | One frame each time `INT 21h/2Ch` returns a new hundredth of a second | 07 |
| Drawing | Pixels with `INT 10h/0Ch`. Sprites are written as text (`'.'` empty, `'1'`–`'3'` color). | 04, 06 |
| Keyboard | `INT 16h`. Mouse with the `INT 33h` driver. | 12 |
| Paddle collision | Rectangle test: `maxx1 > minx2 && minx1 < maxx2 && maxy1 > miny2 && miny1 < maxy2` | 14 |
| Brick collision | The cell of the ball comes from two divisions: column = (x − 4) / 24, row = (y − 20) / 7. Only those cells (4 at most) get the rectangle test, instead of all 182 bricks. | 14 |
| Text | `INT 10h/0Eh` with the color in `BL` | 16, 17 |
| Screens | Scene variables (`CURRENT_SCENE`, `GAME_ACTIVE`, `EXITING_GAME`), as in the tutorial | 18 – 21 |
| No flicker | Only the objects that move are erased and redrawn. Items, arrows and hazards are drawn in **XOR mode**: drawing them twice removes them and restores the bricks under them. | — |
| Colors | `INT 10h/0Bh` chooses the CGA palette and background of each level | — |
| Sound | PIT channel 2 (ports 42h and 43h) and the speaker gate (port 61h). A frame counter turns each beep off, so sounds never stop the game. | — |

### Colors (CGA only)

The game only uses colors that a real CGA card can show. Each level picks a CGA palette and a background color:

| Level | Palette | Background | Colors 1 / 2 / 3 |
|---|---|---|---|
| Menus | 0 bright | black | light green / light red / yellow |
| 1 Eden | 0 | black | green leaves / red fruits / brown trunk |
| 2 Flood | 0 | blue | green waves / red windows / brown ark |
| 3 Jericho | 1 | dark gray | cyan towers / magenta / light gray stone |
| 4 Red Sea | 1 bright | brown | light cyan and white water / light magenta exit |
| 5 Goliath | 1 | red | cyan shield / magenta face / light gray armor |

In mode 04h each pixel stores a number from 0 to 3, and the palette decides which real color each number shows. Changing the palette recolors the whole screen at once, without redrawing anything.

---

## Main challenges

- **No flicker:** the screen is never cleared during play. Only the objects that move are erased and redrawn, and XOR drawing lets objects pass over the bricks without damaging them.
- **182 bricks, fast:** testing every brick in every frame would be slow, so two divisions find the cells under the ball and only those are tested.
- **Short jumps:** on the 8086 a conditional jump only reaches 127 bytes. In long procedures the condition is inverted and a `JMP` does the long jump.
- **Sound without stopping the game:** each beep is turned off by a frame counter, and the music plays one step per frame.
- **Only 4 colors:** each level uses a different CGA palette and background color, so the 5 levels look different.

---

## Credits

Based on the *8086 Assembly – Pong* video series by Programming Dimension. The level designs, graphics and music were made for this game.
