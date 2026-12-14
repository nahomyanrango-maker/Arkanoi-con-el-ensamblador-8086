;=============================================================================
;  ARKANOID 8086  -  Arquitectura de Computadoras, Examen Final 2026-2
;-----------------------------------------------------------------------------
;  Variante de Breakout/Arkanoid hecha sobre el juego del tutorial
;  "8086 Assembly - Pong" (Programming Dimension). La segunda paleta del Pong
;  se cambió por muros de ladrillos. El juego tiene 5 niveles bíblicos:
;
;    1  THE CREATION       Árbol de la Vida, frutos; la serpiente cae una vez
;                          del árbol (quita 2 vidas)
;    2  NOAH'S ARK         arca de madera (2 golpes) sobre las olas; las gotas
;                          acortan la paleta, los pedazos de madera la alargan
;    3  WALLS OF JERICHO   piedra (3 golpes), torres (irrompibles); flechas
;                          desde la paleta, esquivar las bombas (1 vida cada una);
;                          la trompeta hace temblar los muros
;    4  THE RED SEA        dos muros de agua, pelota más rápida, multibola;
;                          peces y pan dan vidas (3 como máximo)
;    5  DAVID VS GOLIATH   jefe: golpear su frente 5 veces; sus lanzas quitan
;                          una vida, las piedras que caen dan una (3 como máximo)
;
;  Video : CGA 320x200, 4 colores (modo 04h del BIOS), solo colores CGA.
;          Los menús usan la paleta CGA 0 sobre fondo negro. Cada nivel
;          elige su propia paleta CGA (0 o 1, normal o brillante) y su propio
;          color de fondo (ver LEVEL_BACKGROUND y LEVEL_PALETTE).
;  Sonido: parlante de la PC manejado por el canal 2 del PIT (8253/8254):
;          efectos de sonido, melodías cortas y música original épica y oscura
;          (una para el título y el menú, y una para cada nivel)
;  Entrada: teclado (BIOS INT 16h) y ratón (controlador INT 33h)
;  Tiempo: un cuadro nuevo cada vez que cambia el reloj de DOS
;          (INT 21h, AH=2Ch), igual que en el tutorial de Pong
;
;  Ensamblar, enlazar y ejecutar (dentro de DOSBox, igual que en el tutorial):
;      masm /a pong.asm          (Enter en cada pregunta)
;      link pong                 (Enter en cada pregunta)
;      pong
;
;  Convención de registros: las rutinas de utilidad (FILL_RECT, DRAW_SPRITE,
;  PRINT_STRING, PRINT_CENTERED, PRINT_NUMBER, RANDOM, START_TONE, PLAY_SOUND,
;  SPEAKER_OFF, PLAY_MELODY, DELAY_TICKS, BRICK_POSITION) conservan todos los
;  registros salvo sus salidas. Las rutinas del juego pueden cambiar AX, BX,
;  CX, DX, SI, DI y BP.
;
;  Cómo funciona un cuadro (ver MAIN):
;    1. leer el teclado y el ratón
;    2. BORRAR todo lo que se mueve (pelotas, objeto, flechas, peligros)
;    3. MOVER todo y resolver los choques
;    4. DIBUJAR todo lo que se mueve en su nueva posición
;  Solo se redibuja lo que se mueve, así la pantalla nunca parpadea.
;=============================================================================

;-----------------------------------------------------------------------------
;  CONSTANTES (EQU = un nombre para un número; no ocupan memoria)
;-----------------------------------------------------------------------------
;   números de color. En los menús (paleta CGA 0) son verde, rojo y café;
;   dentro de un nivel cada número muestra el color de la paleta del nivel
COLOR_BLACK         EQU 0           ;color 0 = fondo
COLOR_GREEN         EQU 1           ;color 1 (verde en la paleta 0)
COLOR_RED           EQU 2           ;color 2 (rojo en la paleta 0)
COLOR_BROWN         EQU 3           ;color 3 (café en la paleta 0)
COLOR_YELLOW        EQU 3           ;color 3 (amarillo en la paleta 0 brillante)
XOR_PIXEL           EQU 80h         ;bit 7 del color = XOR con la pantalla

SCENE_MENU          EQU 0           ;CURRENT_SCENE: menú principal
SCENE_GAME          EQU 1           ;CURRENT_SCENE: jugando

;   campo de juego (píxeles). Paredes arriba, izquierda y derecha; abajo no
WALL_TOP_Y          EQU 10          ;primera línea de la pared de arriba
FIELD_TOP           EQU 12          ;primera línea libre bajo la pared de arriba
FIELD_LEFT          EQU 4           ;primera columna libre a la derecha de la pared izquierda
FIELD_RIGHT         EQU 316         ;primera columna de la pared derecha
FIELD_BOTTOM        EQU 200         ;fondo de la pantalla (ahí se pierde la pelota)

;   ladrillos: 13 columnas x 14 filas, llenan el campo de pared a pared
BRICK_ROWS          EQU 14          ;filas de la cuadrícula
BRICK_COLS          EQU 13          ;columnas de la cuadrícula
BRICK_COUNT         EQU 182         ;BRICK_ROWS * BRICK_COLS
BRICK_WIDTH         EQU 23          ;tamaño de un ladrillo en píxeles
BRICK_HEIGHT        EQU 6           ;(1 píxel de separación abajo)
BRICK_STEP_X        EQU 24          ;ancho + 1 píxel de separación
BRICK_STEP_Y        EQU 7           ;alto + 1 píxel de separación
BRICKS_X            EQU 4           ;x de la primera columna
BRICKS_Y            EQU 20          ;y de la primera fila
BRICKS_END_X        EQU 316         ;BRICKS_X + BRICK_COLS * BRICK_STEP_X
BRICKS_BOTTOM       EQU 118         ;BRICKS_Y + BRICK_ROWS * BRICK_STEP_Y
INDESTRUCTIBLE      EQU 0FFh        ;"golpes que faltan" de una torre

;   cómo se dibuja cada tipo de ladrillo
STYLE_PLAIN         EQU 0           ;un solo color
STYLE_PLANK         EQU 1           ;madera: tablones
STYLE_STONE         EQU 2           ;piedra/armadura: borde + centro
STYLE_BEVEL         EQU 3           ;torre: sombra a la derecha y abajo
STYLE_WEAK          EQU 4           ;frente de Goliat: joya que parpadea
KIND_SIZE           EQU 5           ;bytes por fila de KIND_TABLE

;   paleta (un pergamino: puntas enrolladas + pergamino)
PADDLE_Y            EQU 184         ;línea donde se dibuja la paleta
PADDLE_HEIGHT       EQU 5                                   ;5 píxeles de alto
PADDLE_NARROW_W     EQU 24          ;ancho después de una gota de agua
PADDLE_NORMAL_W     EQU 40          ;ancho normal
PADDLE_WIDE_W       EQU 64          ;ancho con una manzana o un pedazo de madera
PADDLE_START_X      EQU 140         ;centrada: (4 + 316 - 40) / 2
PADDLE_SPEED        EQU 8           ;píxeles por cada tecla
PADDLE_CAP          EQU 4           ;ancho de las puntas enrolladas
ZONE_COUNT          EQU 6           ;la paleta se divide en 6 zonas de rebote

;   pelotas
BALL_SIZE           EQU 4           ;la pelota mide 4 x 4 píxeles
BALL_HALF           EQU 2           ;BALL_SIZE / 2
MAX_BALLS           EQU 3           ;hasta 3 pelotas con la multibola
MIN_SPEED           EQU 2           ;la paloma no la puede frenar más que esto

;   objetos que caen (los poderes que sueltan los ladrillos)
ITEM_W              EQU 8           ;tamaño del dibujo de un objeto
ITEM_H              EQU 7                                   ;7 píxeles de alto
ITEM_SIZE           EQU 56          ;ITEM_W * ITEM_H bytes por dibujo
ITEM_SPEED          EQU 2           ;píxeles por cuadro al caer
ITEM_APPLE          EQU 1           ;paleta ancha
ITEM_GRAPES         EQU 2           ;+100 puntos
ITEM_DOVE           EQU 3           ;pelota más lenta
ITEM_TRUMPET        EQU 4           ;los muros tiemblan (1 golpe a cada piedra)
ITEM_MULTIBALL      EQU 5           ;3 pelotas
ITEM_DROP           EQU 6           ;gota de agua: paleta más corta
ITEM_WOOD           EQU 7           ;pedazo de madera: paleta más larga
ITEM_CROWN          EQU 8           ;vida extra   (los objetos 8 a 11 dan una vida)
ITEM_FISH           EQU 9           ;vida extra
ITEM_BREAD          EQU 10          ;vida extra
ITEM_STONE          EQU 11          ;vida extra
ITEMS_PER_LEVEL     EQU 4           ;bytes por nivel en LEVEL_ITEMS
LIFE_ITEMS          EQU 3           ;objetos de vida que se pueden atrapar por nivel
ITEM_POINTS         EQU 50          ;puntos por atrapar cualquier objeto
GRAPES_POINTS       EQU 100         ;puntos extra de las uvas

;   temporizadores (cuadros, unos 18 por segundo)
SIZE_DURATION       EQU 270         ;paleta más larga o más corta: ~15 segundos
HUD_MSG_DURATION    EQU 40          ;unos 2 segundos

;   flechas (nivel 3: ESPACIO / clic las dispara desde la paleta)
ARROW_LEVEL         EQU 3           ;el nivel con flechas
ARROW_W             EQU 3           ;tamaño del dibujo de una flecha
ARROW_H             EQU 7           ;7 píxeles de alto
ARROW_SPEED         EQU 6           ;píxeles por cuadro al subir
MAX_ARROWS          EQU 2           ;flechas en pantalla al mismo tiempo

;   peligros: cosas que caen y quitan vidas si tocan la paleta
HAZARD_SNAKE        EQU 1           ;nivel 1: la serpiente (solo una vez)
HAZARD_BOMB         EQU 2           ;nivel 3: bombas desde el muro
HAZARD_SPEAR        EQU 3           ;nivel 5: las lanzas de Goliat
HAZARD_ENTRY        EQU 12          ;bytes por fila de HAZARD_TABLE
SNAKE_LEVEL         EQU 1           ;nivel de la serpiente
SNAKE_DELAY         EQU 200         ;cuadros después del lanzamiento (~11 s)
SNAKE_START_Y       EQU 70          ;cae desde el árbol
BOMB_LEVEL          EQU 3           ;nivel de las bombas
BOMB_INTERVAL       EQU 100         ;una bomba cada ~5,5 s
BOMB_START_Y        EQU 84          ;justo debajo del muro
BOSS_LEVEL          EQU 5           ;el nivel de Goliat
GOLIATH_PATIENCE    EQU 180         ;cuadros hasta su primera lanza (10 s)
GOLIATH_REPEAT      EQU 75          ;después una lanza cada ~4 s
SPEAR_START_Y       EQU 90          ;sus manos (fila 9)
LEFT_HAND_X         EQU 14          ;x de su mano izquierda
RIGHT_HAND_X        EQU 278         ;x de su mano derecha
WEAK_POINTS         EQU 1000        ;puntos por romper su frente

;   reglas
START_LIVES         EQU 3           ;vidas al empezar una partida
MAX_LIVES           EQU 9           ;el marcador tiene lugar para 9 coronas
MAX_LEVEL           EQU 5           ;el último nivel

;   texto (fuente 8x8 -> 40 columnas x 25 filas)
HUD_ROW             EQU 0           ;fila de texto del marcador
HUD_MSG_COL         EQU 13          ;mensaje de 15 letras en el marcador
LIVES_X             EQU 232         ;x de la primera corona de las vidas
LAUNCH_ROW          EQU 16          ;posición de "PRESS SPACE OR CLICK"
LAUNCH_COL          EQU 10                                  ;(columna)

;   dibujos (sprites)
SPRITE_OPAQUE       EQU 0           ;el '.' se pinta negro
SPRITE_TRANSPARENT  EQU 1           ;el '.' no se pinta
SPRITE_XOR          EQU 2           ;el '.' no se pinta, lo demás va en XOR

;   teclado
KEY_ESC             EQU 1Bh         ;código ASCII de ESC
SCAN_LEFT           EQU 4Bh         ;código de la flecha izquierda
SCAN_RIGHT          EQU 4Dh         ;código de la flecha derecha

;   parlante: divisor del PIT = 1193180 / frecuencia
SND_WALL            EQU 2983        ;400 Hz
SND_PADDLE          EQU 1705        ;700 Hz
SND_LAUNCH          EQU 1193        ;1000 Hz
SND_ITEM            EQU 542         ;2200 Hz
SND_CLINK           EQU 398         ;3000 Hz (torre: irrompible)
SND_CRACK           EQU 1491        ;800 Hz  (ladrillo dañado)
SND_ARROW           EQU 904         ;1320 Hz (flecha)
SND_THROW           EQU 5424        ;220 Hz  (un peligro empieza a caer)
SND_HURT            EQU 9122        ;131 Hz  (un peligro toca la paleta)
SND_SHAKE           EQU 11930       ;100 Hz  (los muros tiemblan)
SND_CURTAIN         EQU 7954        ;150 Hz  (golpe del telón)
SND_READY           EQU 1522        ;784 Hz  (parpadeo de "GET READY!")
SND_LETTER_FIRST    EQU 2280        ;Do5: cada letra del logo suena más aguda
SND_LETTER_STEP     EQU 160         ;el divisor baja esto cada vez
NOTE_REST           EQU 1           ;"divisor" de un silencio en una melodía

;   palabras grandes en perspectiva (DRAW_LOGO): ARKANOID, DON'T BE, AFRAID
;   y LEVEL n. Cada una se describe con una tabla LOGO_xxx (ver los datos).
LOGO_GLYPH_W        EQU 6           ;columnas de una letra de LOGO_FONT
LOGO_MAX_LETTERS    EQU 9           ;palabra más larga ("GAME OVER")
LOGO_TONE_FIRST     EQU 4000        ;tono que sube mientras aparece un logo
LOGO_TONE_STEP      EQU 60          ;(el divisor baja en cada línea)

;   pantalla de título, menú y tarjeta de nivel
BRIGHT              EQU 10h         ;SET_PALETTE: bit 4 = colores brillantes
HORIZON_Y           EQU 177         ;piso del menú: línea amarilla del horizonte
GRID_VP_Y           EQU 167         ;punto de fuga de las líneas de la rejilla
GRID_STEP           EQU 7           ;separación de las líneas de la rejilla en el
                                    ;horizonte (se abren hacia abajo)
GRID_LINES          EQU 22          ;líneas de la rejilla a cada lado del centro
STAR_COUNT          EQU 44          ;estrellas del menú (tabla STARS)
MENU_TEXT           EQU 0           ;tipos de elemento de MENU_LAYOUT: texto,
MENU_KEY            EQU 1           ;una tecla en un recuadro amarillo,
MENU_ARROW          EQU 2           ;o una flechita roja
MENU_ITEM_SIZE      EQU 10          ;bytes de un elemento (5 palabras)
ICON_W              EQU 14          ;íconos de la tarjeta: 14 x 22, dibujados al doble
ICON_H              EQU 22          ;(28 x 44 píxeles en pantalla)
ITALIC_W            EQU 12          ;texto itálico grande: 12 píxeles por letra
ITALIC_LINES        EQU 16          ;8 filas de la fuente del BIOS x 2 líneas
CARD_TIP_SIZE       EQU 14          ;bytes de una línea de consejo (7 palabras)
FW_COUNT            EQU 4           ;fuegos artificiales de la pantalla de victoria
FW_SIZE             EQU 8           ;bytes de un fuego artificial (4 palabras)
FW_RINGS            EQU 7           ;fases 0-6: crece un anillo de chispas
FW_PHASES           EQU 11          ;fases 7-10: oscuro (luego empieza de nuevo)
FW_TRAIL            EQU 3           ;anillos visibles al mismo tiempo
FW_DIRS_COUNT       EQU 16          ;chispas en cada anillo
SPARK_COUNT         EQU 22          ;chispas fijas de la pantalla final
FONT_FIRST          EQU 32          ;FONT_COPY: caracteres 32 (espacio) a 95
FONT_CHARS          EQU 64          ;(dígitos, signos y letras mayúsculas)

;   gato del menú
CAT_W               EQU 16          ;tamaño del dibujo del gato
CAT_H               EQU 12          ;(alto)
CAT_Y               EQU 165         ;camina sobre el horizonte (y = 177)
CAT_MIN_X           EQU 8           ;donde se da la vuelta
CAT_MAX_X           EQU 296         ;(extremo derecho)

;   ratón del menú: corre delante del gato y salta sobre él en los bordes.
;   (Sus nombres empiezan con RAT_ para no confundirlo con el ratón de la
;   computadora, INT 33h.)
RAT_W               EQU 12          ;tamaño del dibujo del ratón
RAT_H               EQU 7           ;(alto)
RAT_GROUND_Y        EQU 170         ;corre sobre el horizonte (y = 177)
RAT_MIN_X           EQU 4           ;donde se da la vuelta
RAT_MAX_X           EQU 304         ;(extremo derecho: 304 + 12 = 316)
RAT_SPEED           EQU 2           ;píxeles por tic al correr
RAT_JUMP_DX         EQU 4           ;píxeles por tic al saltar
RAT_JUMP_GAP        EQU 10          ;salta cuando el gato está así de cerca
RAT_JUMP_STEPS      EQU 13          ;tics de un salto (RAT_JUMP_DY)

;=============================================================================
;  SEGMENTO DE PILA: memoria para PUSH, POP, CALL y RET
;=============================================================================
STACK SEGMENT PARA STACK
    DB 256 DUP (0)                  ;256 bytes de pila
STACK ENDS

;=============================================================================
;  SEGMENTO DE DATOS: todas las variables, tablas, dibujos y textos
;=============================================================================
DATA SEGMENT PARA 'DATA'

;-------------------------------------------------------- estado del juego ---
    TIME_AUX            DB 0        ;último valor de 1/100 s leído (reloj de cuadros)
    GAME_ACTIVE         DB 1        ;1 -> jugando, 0 -> pantalla de fin
    EXITING_GAME        DB 0        ;1 -> salir del programa
    CURRENT_SCENE       DB 0        ;0 -> menú principal, 1 -> juego
    GAME_WON            DB 0        ;1 -> Goliat fue derrotado
    NEW_RECORD          DB 0        ;1 -> esta partida hizo un récord nuevo
    MOUSE_PRESENT       DB 0        ;1 -> respondió un controlador de ratón (INT 33h)

    SCORE               DW 0        ;puntos de la partida actual
    HIGH_SCORE          DW 0        ;mejor puntaje desde que empezó el programa
    LIVES               DB START_LIVES ;vidas que quedan
    LEVEL               DB 1        ;nivel actual (1..5)
    HUD_DIRTY           DB 1        ;1 -> hay que redibujar el marcador
    HUD_MSG_TIMER       DW 0        ;cuadros que dura el mensaje del marcador
    HUD_MSG_PTR         DW 0        ;texto del mensaje del marcador
    FRAME_COUNT         DW 0        ;cuadros desde que empezó el programa

;   colores del nivel actual (copiados de LEVEL_STYLES)
    COLOR_WALL          DB 3        ;paredes del campo
    COLOR_BALL          DB 3        ;las pelotas
    COLOR_BODY          DB 3        ;pergamino de la paleta
    COLOR_ROLL          DB 2        ;puntas enrolladas del pergamino
    COLOR_LINE          DB 1        ;línea de "texto" del pergamino
    COLOR_LABEL         DB 1        ;palabras del marcador ("SCORE", "LEVEL")
    COLOR_VALUE         DB 3        ;números y mensajes del marcador

;---------------------------------------------------------------- pelotas ---
;   la pelota que se está moviendo (copia de trabajo de un lugar de los arreglos)
    BALL_X              DW 0        ;columna de la pelota
    BALL_Y              DW 0        ;línea de la pelota
    BALL_OLD_X          DW 0        ;posición antes del último movimiento
    BALL_OLD_Y          DW 0                                ;(y antes del movimiento)
    BALL_VELOCITY_X     DW 2        ;píxeles por cuadro (negativo = izquierda)
    BALL_VELOCITY_Y     DW -3       ;píxeles por cuadro (negativo = arriba)
    BALL_LOST           DB 0        ;1 -> esta pelota se cayó de la pantalla
    CURRENT_BALL        DW 0        ;índice * 2 de la pelota que se mueve
;   todas las pelotas (hasta 3 con la multibola); índice * 2 = posición en palabras
    BALLS_ON            DW MAX_BALLS DUP (0)    ;1 -> esta pelota está en juego
    BALLS_X             DW MAX_BALLS DUP (0)    ;posiciones
    BALLS_Y             DW MAX_BALLS DUP (0)                ;(líneas)
    BALLS_VX            DW MAX_BALLS DUP (0)    ;velocidades
    BALLS_VY            DW MAX_BALLS DUP (0)                ;(vertical)
    BALL_SPEED          DW 2        ;velocidad vertical de todas las pelotas
    BALL_STUCK          DB 1        ;1 -> la pelota 0 espera sobre la paleta

;----------------------------------------------------------------- paleta ---
    PADDLE_X            DW PADDLE_START_X   ;columna izquierda de la paleta
    PADDLE_WIDTH        DW PADDLE_NORMAL_W  ;40 o 64 píxeles
    PADDLE_DRAWN_X      DW PADDLE_START_X   ;lo que hay en pantalla ahora mismo
    PADDLE_DRAWN_W      DW PADDLE_NORMAL_W                  ;ancho en pantalla
    PADDLE_DIRTY        DB 1        ;1 -> hay que redibujar la paleta
    SIZE_TIMER          DW 0        ;cuadros que le quedan a la paleta larga / corta

;-------------------------------------------- objetos, flechas y peligros ---
    ITEM_ACTIVE         DB 0        ;1 -> está cayendo un objeto
    ITEM_TYPE           DB 0        ;ITEM_APPLE .. ITEM_STONE
    ITEM_X              DW 0        ;posición del objeto
    ITEM_Y              DW 0        ;(línea)
    LIFE_ITEMS_LEFT     DB 0        ;objetos de vida que todavía se pueden atrapar
    ARROWS_ON           DW MAX_ARROWS DUP (0)   ;1 -> esta flecha está volando
    ARROWS_X            DW MAX_ARROWS DUP (0)   ;posiciones de las flechas
    ARROWS_Y            DW MAX_ARROWS DUP (0)   ;(líneas)
    FIRE_REQUEST        DB 0        ;1 -> crear una flecha en este cuadro
    HAZARD_ON           DB 0        ;1 -> está cayendo un peligro
    HAZARD_TYPE         DB 0        ;HAZARD_SNAKE / BOMB / SPEAR
    HAZARD_X            DW 0        ;posición del peligro
    HAZARD_Y            DW 0        ;(línea)
    HAZARD_VX           DW 0        ;velocidad horizontal
    HAZARD_VY           DW 0        ;velocidad vertical
    HAZARD_SPRITE       DW 0        ;copiados de HAZARD_TABLE: dibujo,
    HAZARD_W            DW 0        ;  ancho,
    HAZARD_H            DW 0        ;  alto,
    HAZARD_DAMAGE       DW 0        ;  vidas que quita,
    HAZARD_MSG          DW 0        ;  mensaje del marcador
    HAZARD_TIMER        DW 0        ;cuadros hasta el próximo peligro
    SNAKE_DONE          DB 0        ;1 -> la serpiente ya apareció
    WEAK_INDEX          DW 0FFFFh   ;ladrillo de la frente de Goliat (FFFF = ninguno)
    WEAK_PHASE          DB 0        ;0/1: la frente parpadea

;-------------------------------------------------------------- ladrillos ---
    BRICK_HITS          DB BRICK_COUNT DUP (0)  ;golpes que faltan (0 = no hay ladrillo)
    BRICK_KIND          DB BRICK_COUNT DUP (0)  ;letra del mapa del nivel
    BRICKS_LEFT         DW 0        ;ladrillos rompibles que siguen en pie
    BRICK_X_POS         DW 0        ;salidas de BRICK_POSITION
    BRICK_Y_POS         DW 0                                ;línea del ladrillo
    BRICK_ROW           DW 0                                ;fila del ladrillo (0..13)
    HIT_X               DW 0        ;rectángulo que se prueba contra los ladrillos
    HIT_Y               DW 0                                ;(línea)
    HIT_W               DW 0                                ;(ancho)
    HIT_H               DW 0                                ;(alto)
    CBC_ROW             DW 0        ;celdas que cubre ese rectángulo
    CBC_ROW_END         DW 0                                ;última fila a probar
    CBC_COL             DW 0                                ;columna que se está probando
    CBC_COL_START       DW 0                                ;primera columna a probar
    CBC_COL_END         DW 0                                ;última columna a probar
    KIND_BASE           DB 0        ;salidas de FIND_KIND
    KIND_DETAIL         DB 0                                ;color de los detalles
    KIND_HITS           DB 0                                ;golpes que necesita para romperse
    KIND_STYLE          DB 0                                ;cómo se dibuja

;   tipos de ladrillo:  letra del mapa, color base, color de detalle, golpes, estilo
    KIND_TABLE          DB '1',1,0,1,STYLE_PLAIN          ;liso, color 1
                        DB '2',2,0,1,STYLE_PLAIN          ;liso, color 2
                        DB '3',3,0,1,STYLE_PLAIN          ;liso, color 3
                        DB 'W',3,0,2,STYLE_PLANK          ;madera del arca
                        DB 'S',3,0,3,STYLE_STONE          ;piedra / armadura
                        DB 'D',2,0,2,STYLE_STONE          ;salida del Mar Rojo
                        DB 'B',1,0,2,STYLE_STONE          ;escudo de Goliat
                        DB 'X',1,0,INDESTRUCTIBLE,STYLE_BEVEL ;torre
                        DB 'H',3,1,5,STYLE_WEAK           ;frente de Goliat
                        DB 0                              ;fin de la tabla

;-------------------------------------------------- datos de los niveles ---
;   mapas: 14 filas de 13 letras por nivel ('.' = vacío)
    LEVEL_MAPS          DB '.............'      ;1 THE CREATION          fila 0
                        DB '....11111....'      ;  Árbol de la Vida:     fila 1
                        DB '...1121211...'      ;  1 hojas               fila 2
                        DB '..112111211..'      ;  2 frutos              fila 3
                        DB '.11111211111.'      ;  3 tronco              fila 4
                        DB '.12111111121.'      ;                        fila 5
                        DB '..111121111..'      ;                        fila 6
                        DB '...1112111...'      ;                        fila 7
                        DB '.....131.....'      ;                        fila 8
                        DB '......3......'      ;                        fila 9
                        DB '......3......'      ;                        fila 10
                        DB '.....333.....'      ;                        fila 11
                        DB '....33.33....'      ;                        fila 12
                        DB '.............'      ;                        fila 13

                        DB '.............'      ;2 NOAH'S ARK            fila 0
                        DB '......3......'      ;  3 el mástil           fila 1
                        DB '.....WWW.....'      ;  W madera (2 golpes)   fila 2
                        DB '....W222W....'      ;  2 ventanas            fila 3
                        DB 'WWWWWWWWWWWWW'      ;                        fila 4
                        DB '.WWWWWWWWWWW.'      ;                        fila 5
                        DB '..WWWWWWWWW..'      ;                        fila 6
                        DB '.............'      ;  1 olas                fila 7
                        DB '..1...1...1..'      ;                        fila 8
                        DB '.111.111.111.'      ;                        fila 9
                        DB '1111111111111'      ;                        fila 10
                        DB '.............'      ;                        fila 11
                        DB '.............'      ;                        fila 12
                        DB '.............'      ;                        fila 13

                        DB '.............'      ;3 WALLS OF JERICHO      fila 0
                        DB '.............'      ;  S piedra (3 golpes)   fila 1
                        DB '.............'      ;  X torres              fila 2
                        DB 'X..X.....X..X'      ;    (irrompibles)       fila 3
                        DB 'XSSXSS.SSXSSX'      ;  una entrada           fila 4
                        DB 'SSSSSS.SSSSSS'      ;  angosta en el         fila 5
                        DB 'SSSXSS.SSXSSS'      ;  centro                fila 6
                        DB 'SSSSSS.SSSSSS'      ;                        fila 7
                        DB 'XSSSSS.SSSSSX'      ;                        fila 8
                        DB '.............'      ;                        fila 9
                        DB '.............'      ;                        fila 10
                        DB '.............'      ;                        fila 11
                        DB '.............'      ;                        fila 12
                        DB '.............'      ;                        fila 13

                        DB '.............'      ;4 THE RED SEA           fila 0
                        DB '....DDDDD....'      ;  D salida (2 golpes)   fila 1
                        DB '1313.DDD.3131'      ;  1 3 muros de          fila 2
                        DB '3131.....1313'      ;    agua                fila 3
                        DB '1313.....3131'      ;                        fila 4
                        DB '3131.....1313'      ;                        fila 5
                        DB '1313.....3131'      ;                        fila 6
                        DB '3131.....1313'      ;                        fila 7
                        DB '1313.....3131'      ;                        fila 8
                        DB '3131.....1313'      ;                        fila 9
                        DB '1313.....3131'      ;                        fila 10
                        DB '.............'      ;                        fila 11
                        DB '.............'      ;                        fila 12
                        DB '.............'      ;                        fila 13

                        DB '....SSSSS....'      ;5 DAVID VS GOLIATH      fila 0
                        DB '...SSSSSSS...'      ;  S armadura (3 golpes) fila 1
                        DB '...S22H22S...'      ;  H frente (5)          fila 2
                        DB '....22222....'      ;  2 cara                fila 3
                        DB '.............'      ;  B escudo (2)          fila 4
                        DB '.SSSSS.SSSSS.'      ;  3 manos               fila 5
                        DB 'SS.SSS.SSS.SS'      ;                        fila 6
                        DB 'SS.........SS'      ;                        fila 7
                        DB 'SS.BBBBBBB.SS'      ;                        fila 8
                        DB '33.BBBBBBB.33'      ;                        fila 9
                        DB '...BBBBBBB...'      ;                        fila 10
                        DB '...SSS.SSS...'      ;                        fila 11
                        DB '...SS...SS...'      ;                        fila 12
                        DB '..SSS...SSS..'      ;                        fila 13

    LEVEL_SPEEDS        DB 3,3,3,4,4        ;velocidad vertical de la pelota
    LEVEL_DROP_MASK     DB 3,3,7,7,7        ;objeto cuando (azar AND máscara) = 0
;   4 objetos por nivel, se elige uno al azar (repetido = sale más seguido)
    LEVEL_ITEMS         DB ITEM_APPLE,ITEM_GRAPES,ITEM_APPLE,ITEM_CROWN  ;1
                        DB ITEM_DROP,ITEM_DROP,ITEM_WOOD,ITEM_DOVE       ;2
                        DB ITEM_TRUMPET,ITEM_TRUMPET,ITEM_CROWN,ITEM_TRUMPET ;3
                        DB ITEM_FISH,ITEM_BREAD,ITEM_MULTIBALL,ITEM_FISH ;4
                        DB ITEM_STONE,ITEM_DOVE,ITEM_STONE,ITEM_APPLE    ;5
;   objeto que se usa en vez de uno de vida cuando ya no se pueden dar vidas
    LEVEL_FALLBACK      DB ITEM_GRAPES,ITEM_WOOD,ITEM_TRUMPET,ITEM_MULTIBALL,ITEM_DOVE ;no quedan vidas

;   colores de cada nivel (INT 10h, AH=0Bh)
;   BH=00h -> bits 0-3 de BL = color de fondo (cualquiera de los 16),
;             bit 4 = versión brillante de la paleta
;   BH=01h -> BL = paleta: 0 = verde, rojo, café
;                           1 = cian, magenta, gris claro
;   nivel 1 Edén     : paleta 0, fondo negro
;   nivel 2 Diluvio  : paleta 0, fondo azul (el mar): madera café
;   nivel 3 Jericó   : paleta 1, fondo gris oscuro (piedra de noche)
;   nivel 4 Mar Rojo : paleta 1 brillante (cian claro, magenta claro, blanco),
;                      fondo café (el fondo seco del mar)
;   nivel 5 Goliat   : paleta 1, fondo rojo (batalla)
    LEVEL_BACKGROUND    DB 00h,01h,08h,16h,04h  ;un byte por nivel
    LEVEL_PALETTE       DB 00h,00h,01h,01h,01h  ;un byte por nivel
;   número de color de: pared, pelota, cuerpo del pergamino, puntas, línea,
;   palabras del marcador, números del marcador
    LEVEL_STYLES        DB 3,2,3,2,1,1,2        ;nivel 1
                        DB 3,2,3,2,1,1,2        ;nivel 2
                        DB 3,1,3,1,2,1,3        ;nivel 3
                        DB 1,3,3,1,2,1,3        ;nivel 4
                        DB 3,3,1,3,2,1,3        ;nivel 5

;   textos de la tarjeta "LEVEL n" (direcciones de los textos, una por nivel)
    LEVEL_NAMES         DW TEXT_NAME_1,TEXT_NAME_2,TEXT_NAME_3,TEXT_NAME_4,TEXT_NAME_5 ;nombres
    LEVEL_SUBTITLES     DW TEXT_SUB_1,TEXT_SUB_2,TEXT_SUB_3,TEXT_SUB_4,TEXT_SUB_5 ;subtítulos

;   destello al terminar un nivel: (fondo, paleta) + nota en cada paso
    FLASH_COLORS        DB 00h,00h, 10h,00h, 00h,01h, 10h,01h ;4 pasos
    FLASH_NOTES         DW 2280,1810,1522,1140              ;C5 E5 G5 C6

;   velocidad horizontal que da cada zona de la paleta (izquierda -> derecha)
    PADDLE_ZONE_VX      DB -3,-2,-1,1,2,3                   ;6 zonas

;------------------------------------------------------ dibujos (sprites) ---
;   '.' = vacío, '1' '2' '3' = número de color
    ITEM_SPRITES        DB '....11..'           ;1 manzana: color 2 con
                        DB '...1....'           ;  una hoja de color 1
                        DB '.22.22..'           ;fila 2
                        DB '2222222.'           ;fila 3
                        DB '2222222.'           ;fila 4
                        DB '2222222.'           ;fila 5
                        DB '.22222..'           ;fila 6
                        DB '...11...'           ;2 uvas
                        DB '...1....'           ;fila 1
                        DB '.2.2.2..'           ;fila 2
                        DB '..2.2...'           ;fila 3
                        DB '.2.2.2..'           ;fila 4
                        DB '..2.2...'           ;fila 5
                        DB '...2....'           ;fila 6
                        DB '...3....'           ;3 paloma con una ramita
                        DB '..33....'           ;fila 1
                        DB '.3333.3.'           ;fila 2
                        DB '33333333'           ;fila 3
                        DB '.33333.1'           ;fila 4
                        DB '..333.11'           ;fila 5
                        DB '........'           ;fila 6
                        DB '........'           ;4 trompeta
                        DB '......33'           ;fila 1
                        DB '3....333'           ;fila 2
                        DB '33333333'           ;fila 3
                        DB '3....333'           ;fila 4
                        DB '......33'           ;fila 5
                        DB '........'           ;fila 6
                        DB '...33...'           ;5 multibola
                        DB '...33...'           ;fila 1
                        DB '........'           ;fila 2
                        DB '33....33'           ;fila 3
                        DB '33....33'           ;fila 4
                        DB '........'           ;fila 5
                        DB '........'           ;fila 6
                        DB '...1....'           ;6 gota de agua (solo
                        DB '...1....'           ;  el contorno: por
                        DB '..1.1...'           ;  dentro se ve el
                        DB '.1...1..'           ;  mar azul)
                        DB '.1...1..'           ;fila 4
                        DB '..111...'           ;fila 5
                        DB '........'           ;fila 6
                        DB '........'           ;7 pedazo de madera
                        DB '........'           ;fila 1
                        DB '33333333'           ;fila 2
                        DB '32333323'           ;fila 3: 2 = clavos
                        DB '33333333'           ;fila 4
                        DB '........'           ;fila 5
                        DB '........'           ;fila 6
                        DB '3..3..3.'           ;8 corona (vida extra)
                        DB '33.3.33.'           ;fila 1
                        DB '3333333.'           ;fila 2
                        DB '3232323.'           ;fila 3
                        DB '3333333.'           ;fila 4
                        DB '........'           ;fila 5
                        DB '........'           ;fila 6
                        DB '........'           ;9 pez (vida extra)
                        DB '.1111..1'           ;fila 1
                        DB '13111111'           ;fila 2: 3 = ojo
                        DB '11111111'           ;fila 3
                        DB '.1111..1'           ;fila 4
                        DB '........'           ;fila 5
                        DB '........'           ;fila 6
                        DB '........'           ;10 pan (vida extra)
                        DB '..3333..'           ;fila 1
                        DB '.333333.'           ;fila 2
                        DB '33233233'           ;fila 3: cortes de la
                        DB '33333333'           ;fila 4  corteza
                        DB '.333333.'           ;fila 5
                        DB '........'           ;fila 6
                        DB '........'           ;11 piedra (vida extra)
                        DB '..3333..'           ;fila 1
                        DB '.333333.'           ;fila 2
                        DB '33333331'           ;fila 3: 1 = sombra
                        DB '.333331.'           ;fila 4
                        DB '..1111..'           ;fila 5
                        DB '........'           ;fila 6
    LIFE_SPRITE         DB '3..3..3'            ;vidas: coronas (7 x 5)
                        DB '33.3.33'            ;fila 1
                        DB '3333333'            ;fila 2
                        DB '3232323'            ;fila 3
                        DB '3333333'            ;fila 4
    SNAKE_SPRITE        DB '...11...'           ;la serpiente (8 x 10),
                        DB '....11..'           ;  cabeza abajo:
                        DB '.....11.'           ;  repta hacia
                        DB '....11..'           ;  la paleta
                        DB '...11...'           ;fila 4
                        DB '..11....'           ;fila 5
                        DB '...11...'           ;fila 6
                        DB '..1111..'           ;fila 7: cabeza
                        DB '..2112..'           ;fila 8: ojos rojos
                        DB '...22...'           ;fila 9: lengua
    BOMB_SPRITE         DB '....3..'            ;una bomba (7 x 7)
                        DB '...3...'            ;fila 1: mecha
                        DB '..222..'            ;fila 2
                        DB '.22222.'            ;fila 3
                        DB '.22222.'            ;fila 4
                        DB '.22222.'            ;fila 5
                        DB '..222..'            ;fila 6
    SPEAR_SPRITE        DB '.3.'                ;lanza de Goliat (3 x 12)
                        DB '.3.'                ;fila 1: asta
                        DB '.3.'                ;fila 2
                        DB '.3.'                ;fila 3
                        DB '.3.'                ;fila 4
                        DB '.3.'                ;fila 5
                        DB '.3.'                ;fila 6
                        DB '.3.'                ;fila 7
                        DB '.3.'                ;fila 8
                        DB '111'                ;fila 9: punta de hierro
                        DB '111'                ;fila 10
                        DB '.1.'                ;fila 11
    ARROW_SPRITE        DB '.3.'                ;flecha que sube (3 x 7)
                        DB '333'                ;fila 1: punta
                        DB '.3.'                ;fila 2
                        DB '.3.'                ;fila 3
                        DB '.3.'                ;fila 4
                        DB '.3.'                ;fila 5
                        DB '1.1'                ;fila 6: plumas
;   peligros: dibujo, ancho, alto, velocidad vertical, vidas que quita, mensaje
    HAZARD_TABLE        DW SNAKE_SPRITE,8,10,2,2,TEXT_MSG_SNAKE  ;1 serpiente
                        DW BOMB_SPRITE,7,7,2,1,TEXT_MSG_BOMB     ;2 bomba
                        DW SPEAR_SPRITE,3,12,3,1,TEXT_MSG_SPEAR  ;3 lanza
    CAT_FRAME_1         DB '...........3...3'   ;gato del menú (16 x 12):
                        DB '.3.........33.33'   ;  3 pelo naranja
                        DB '3..........33333'   ;  1 ojos verdes
                        DB '3..........31313'   ;  2 nariz roja
                        DB '.3.........33233'   ;fila 1
                        DB '..3333333333333.'   ;fila 2
                        DB '..333333333333..'   ;fila 3
                        DB '..333333333333..'   ;fila 4
                        DB '...3333333333...'   ;fila 5
                        DB '...3.3....3.3...'   ;patas, paso 1
                        DB '...3.3....3.3...'   ;fila 7
                        DB '..33.33..33.33..'   ;fila 8
    CAT_FRAME_2         DB '...........3...3'   ;el mismo gato,
                        DB '.3.........33.33'   ;  otro paso
                        DB '3..........33333'   ;fila 2
                        DB '3..........31313'   ;fila 3
                        DB '.3.........33233'   ;fila 4
                        DB '..3333333333333.'   ;fila 5
                        DB '..333333333333..'   ;fila 6
                        DB '..333333333333..'   ;fila 7
                        DB '...3333333333...'   ;fila 8
                        DB '..3...3..3...3..'   ;patas, paso 2
                        DB '..3...3..3...3..'   ;fila 10
                        DB '.33..33.33..33..'   ;fila 11
    RAT_FRAME_1         DB '.......22...'   ;ratón del menú (12 x 7), mirando
                        DB '......2332..'   ;  a la derecha: 2 pelo rojo,
                        DB '...222222...'   ;  3 oreja, nariz y cola cafés,
                        DB '..222222212.'   ;  1 ojo verde
                        DB '3.2222222223'   ;fila 4
                        DB '.32222222...'   ;fila 5
                        DB '...2.2..2.2.'   ;patas, paso 1
    RAT_FRAME_2         DB '.......22...'   ;el mismo ratón,
                        DB '......2332..'   ;  otro paso
                        DB '...222222...'   ;fila 2
                        DB '..222222212.'   ;fila 3
                        DB '3.2222222223'   ;fila 4
                        DB '.32222222...'   ;fila 5
                        DB '..2...22...2'   ;patas, paso 2
;   el salto del ratón: cambio de y en cada uno de sus 13 tics (sube y
;   baja; suman 0, así vuelve a caer al piso)
    RAT_JUMP_DY         DW -6,-4,-3,-2,-1,0,0,0,1,2,3,4,6 ;sube 16, baja 16
    SPR_W               DW 0        ;entradas de DRAW_SPRITE: ancho
    SPR_H               DW 0        ;alto
    SPR_MODE            DB 0        ;SPRITE_OPAQUE / TRANSPARENT / XOR
    SPR_MIRROR          DB 0        ;1 -> dibujarlo mirando al otro lado
    SPR_ROWS_LEFT       DW 0        ;contador del bucle de DRAW_SPRITE


;------------------------------------------------------------------- menú ---
;   letras negritas de las palabras grandes: 6 columnas x 7 filas, bit 5 =
;   columna izquierda, trazos de 2 columnas (una letra que falta, como el
;   espacio, se dibuja vacía)
    LOGO_FONT           DB 'A',1Eh,33h,33h,3Fh,33h,33h,33h  ;.####. ##..## ...
                        DB 'B',3Eh,33h,33h,3Eh,33h,33h,3Eh  ;#####. ##..## ...
                        DB 'D',3Eh,33h,33h,33h,33h,33h,3Eh  ;#####. ##..## ...
                        DB 'G',1Fh,30h,30h,37h,33h,33h,1Fh  ;.##### ##.... ...
                        DB 'M',21h,33h,3Fh,2Dh,21h,21h,21h  ;#....# ##..## ...
                        DB 'U',33h,33h,33h,33h,33h,33h,1Eh  ;##..## ##..## ...
                        DB 'W',21h,21h,2Dh,2Dh,3Fh,33h,21h  ;#....# #....# ...
                        DB 'Y',33h,33h,1Eh,0Ch,0Ch,0Ch,0Ch  ;##..## ##..## ...
                        DB '!',0Ch,0Ch,0Ch,0Ch,0Ch,00h,0Ch  ;..##.. ..##.. ...
                        DB 'E',3Fh,30h,30h,3Eh,30h,30h,3Fh  ;###### ##.... ...
                        DB 'F',3Fh,30h,30h,3Eh,30h,30h,30h  ;###### ##.... ...
                        DB 'I',1Eh,0Ch,0Ch,0Ch,0Ch,0Ch,1Eh  ;.####. ..##.. ...
                        DB 'K',33h,36h,3Ch,38h,3Ch,36h,33h  ;##..## ##.##. ...
                        DB 'L',30h,30h,30h,30h,30h,30h,3Fh  ;##.... ##.... ...
                        DB 'N',33h,3Bh,3Fh,37h,33h,33h,33h  ;##..## ###.## ...
                        DB 'O',1Eh,33h,33h,33h,33h,33h,1Eh  ;.####. ##..## ...
                        DB 'R',3Eh,33h,33h,3Eh,36h,33h,33h  ;#####. ##..## ...
                        DB 'T',3Fh,0Ch,0Ch,0Ch,0Ch,0Ch,0Ch  ;###### ..##.. ...
                        DB 'V',33h,33h,33h,1Eh,1Eh,0Ch,0Ch  ;##..## ##..## ...
                        DB '1',1Ch,3Ch,0Ch,0Ch,0Ch,0Ch,3Fh  ;.###.. ####.. ...
                        DB '2',1Eh,33h,03h,06h,0Ch,18h,3Fh  ;.####. ##..## ...
                        DB '3',3Eh,03h,03h,1Eh,03h,03h,3Eh  ;#####. ....## ...
                        DB '4',06h,0Eh,1Eh,36h,3Fh,06h,06h  ;....## ...### ...
                        DB '5',3Fh,30h,3Eh,03h,03h,33h,1Eh  ;###### ##.... ...
                        DB 27h,0Ch,0Ch,18h,00h,00h,00h,00h  ;apóstrofo (27h)
                        DB 0                                ;fin de la fuente
;   las palabras grandes: texto, primera línea, líneas por fila de la fuente
;   (la palabra mide 7 filas), ancho de una columna en la primera línea (1/16 px),
;   crecimiento (el ancho crece 1/16 px cada 2^n líneas: 1 -> cada 2 líneas),
;   animada (1 = aparece línea por línea con un tono que sube), sombra x, y
    LOGO_TITLE          DW TEXT_LOGO,40,6,65,1,1,-3,2       ;ARKANOID (título)
    LOGO_DONT_BE        DW TEXT_DONT_BE,18,3,44,2,0,-1,1    ;DON'T BE (menú)
    LOGO_AFRAID         DW TEXT_AFRAID,42,6,74,1,0,-3,2     ;AFRAID (menú)
    LOGO_LEVEL          DW TEXT_CARD_LEVEL,30,6,70,2,1,-3,2 ;LEVEL n (tarjeta)
    LOGO_YOU_WIN        DW TEXT_YOU_WIN,30,6,62,3,1,-3,2    ;YOU WIN! (final)
    LOGO_GAME_OVER      DW TEXT_GAME_OVER,30,6,68,3,1,-2,1  ;GAME OVER (final)
;   la palabra que se dibuja (DRAW_LOGO la copia de su tabla)
    LOGO_TEXT_PTR       DW 0        ;-> texto de la palabra
    LOGO_TOP            DW 0        ;primera línea en pantalla
    LOGO_ROW_H          DW 0        ;líneas por fila de la fuente
    LOGO_W16_FIRST      DW 0        ;ancho de una columna en la primera línea
    LOGO_GROW           DW 0        ;crecimiento (cantidad de corrimiento)
    LOGO_ANIMATE        DW 0        ;1 = línea por línea, con un tono
    LOGO_SHADOW_X       DW 0        ;desplazamiento de la sombra
    LOGO_SHADOW_Y       DW 0        ;(x, después y)
    LOGO_LETTERS        DW 0        ;letras de la palabra
    LOGO_COLS           DW 0        ;columnas de la fuente: letras * 7 - 1
    LOGO_LINES          DW 0        ;líneas: 7 * LOGO_ROW_H
    LOGO_YELLOW_END     DW 0        ;primer tercio: color 3
    LOGO_RED_END        DW 0        ;segundo tercio: color 2 (después color 1)
    LOGO_GLYPHS         DW LOGO_MAX_LETTERS DUP (0) ;-> filas de cada letra
    LOGO_BLANK          DB 7 DUP (0) ;letra vacía (carácter que no está en la fuente)
    LOGO_LINE           DW 0        ;línea del logo que se dibuja
    LOGO_FONT_ROW       DW 0        ;fila de la fuente para esa línea (0..6)
    LOGO_Y              DW 0        ;línea de pantalla donde se dibuja
    LOGO_X0             DW 0        ;extremo izquierdo de la palabra en esa línea
    LOGO_W16            DW 0        ;ancho de una columna de la fuente (1/16 px)
    LOGO_ACC            DW 0        ;x dentro de la palabra (1/16 px)
    LOGO_BITS           DB 0        ;bits de la fila actual de la letra
    LOGO_COLOR          DB 0        ;color de la línea que se dibuja
;   triangulitos amarillos a los lados de "PRESS ANY KEY" (3 x 5)
    POINTER_SPRITE      DB '3..'    ;fila 0
                        DB '33.'    ;fila 1
                        DB '333'    ;fila 2: la punta apunta a la derecha
                        DB '33.'    ;fila 3
                        DB '3..'    ;fila 4
    RED_POINTER_SPRITE  DB '2..'    ;el mismo triángulo en rojo (menú y
                        DB '22.'    ;  tarjeta de nivel)
                        DB '222'    ;fila 2
                        DB '22.'    ;fila 3
                        DB '2..'    ;fila 4

;----------------------------------------------------- tarjeta de nivel ---
;   color de la fila de ladrillos de abajo de DRAW_MENU_DECORATION
    DECO_BOTTOM_COLOR   DB 3        ;3 (título, fin del juego) o 2 (tarjeta)
;   íconos a los lados de "LEVEL n" (14 x 22, dibujados al doble):
;   1 hojas verdes, 2 frutos rojos, 3 tronco amarillo (en el nivel 1; los
;   otros niveles los muestran con sus propios colores)
    ICON_TREE           DB '....111111....'   ;fila 0
                        DB '..1111111111..'   ;fila 1
                        DB '.111121111111.'   ;fila 2
                        DB '.111111112111.'   ;fila 3
                        DB '11211111111111'   ;fila 4
                        DB '11111111111211'   ;fila 5
                        DB '11111211111111'   ;fila 6
                        DB '11111111211111'   ;fila 7
                        DB '.112111111111.'   ;fila 8
                        DB '.111111121111.'   ;fila 9
                        DB '..1111111111..'   ;fila 10
                        DB '....111111....'   ;fila 11
                        DB '......33......'   ;fila 12
                        DB '......33......'   ;fila 13
                        DB '......33......'   ;fila 14
                        DB '......33......'   ;fila 15
                        DB '......33......'   ;fila 16
                        DB '......33......'   ;fila 17
                        DB '......33......'   ;fila 18
                        DB '......33......'   ;fila 19
                        DB '.....3333.....'   ;fila 20
                        DB '....333333....'   ;fila 21
    ICON_TREE_SNAKE     DB '....111111....'   ;fila 0
                        DB '..1111111111..'   ;fila 1
                        DB '.111121111111.'   ;fila 2
                        DB '.111111112111.'   ;fila 3
                        DB '11211111111111'   ;fila 4
                        DB '11111111111211'   ;fila 5
                        DB '11111211111111'   ;fila 6
                        DB '11111111211111'   ;fila 7
                        DB '.112111111111.'   ;fila 8
                        DB '.111111121111.'   ;fila 9
                        DB '..1111111111..'   ;fila 10
                        DB '....111111....'   ;fila 11
                        DB '......33.11...'   ;fila 12
                        DB '......3312....'   ;fila 13
                        DB '.....1133.....'   ;fila 14
                        DB '....11.33.....'   ;fila 15
                        DB '......3311....'   ;fila 16
                        DB '......33.11...'   ;fila 17
                        DB '.....1133.....'   ;fila 18
                        DB '....11.33.....'   ;fila 19
                        DB '.....3333.....'   ;fila 20
                        DB '....333333....'   ;fila 21
    ICON_ARK            DB '..............'   ;fila 0
                        DB '..3.....3.....'   ;fila 1
                        DB '..33...33.....'   ;fila 2
                        DB '...33333......'   ;fila 3
                        DB '....333.......'   ;fila 4
                        DB '..............'   ;fila 5
                        DB '......3.......'   ;fila 6
                        DB '......3.......'   ;fila 7
                        DB '...2222222....'   ;fila 8
                        DB '...2.2.2.2....'   ;fila 9
                        DB '...2222222....'   ;fila 10
                        DB '33333333333333'   ;fila 11
                        DB '.333333333333.'   ;fila 12
                        DB '.3.3.3.3.3.3..'   ;fila 13
                        DB '..3333333333..'   ;fila 14
                        DB '...33333333...'   ;fila 15
                        DB '..............'   ;fila 16
                        DB '.1...1...1...1'   ;fila 17
                        DB '111.111.111.11'   ;fila 18
                        DB '11111111111111'   ;fila 19
                        DB '.1111111111111'   ;fila 20
                        DB '..............'   ;fila 21
    ICON_TOWER          DB '..............'   ;fila 0
                        DB '.33.33.33.33..'   ;fila 1
                        DB '.33.33.33.33..'   ;fila 2
                        DB '.3333333333...'   ;fila 3
                        DB '.3333333333...'   ;fila 4
                        DB '..33333333....'   ;fila 5
                        DB '..33333333....'   ;fila 6
                        DB '..3.3333.3....'   ;fila 7
                        DB '..33333333....'   ;fila 8
                        DB '..33322333....'   ;fila 9
                        DB '..33322333....'   ;fila 10
                        DB '..33333333....'   ;fila 11
                        DB '..3.3333.3....'   ;fila 12
                        DB '..33333333....'   ;fila 13
                        DB '..33333333....'   ;fila 14
                        DB '..33333333....'   ;fila 15
                        DB '..33311333....'   ;fila 16
                        DB '..33111133....'   ;fila 17
                        DB '..31111113....'   ;fila 18
                        DB '..31111113....'   ;fila 19
                        DB '.3333333333...'   ;fila 20
                        DB '333333333333..'   ;fila 21
    ICON_WAVE           DB '..............'   ;fila 0
                        DB '......3333....'   ;fila 1
                        DB '....33111133..'   ;fila 2
                        DB '...3111111113.'   ;fila 3
                        DB '..311333311113'   ;fila 4
                        DB '..3113...31113'   ;fila 5
                        DB '.3113....31113'   ;fila 6
                        DB '.313.....31113'   ;fila 7
                        DB '.33.....311113'   ;fila 8
                        DB '........311113'   ;fila 9
                        DB '.......3111113'   ;fila 10
                        DB '......31111113'   ;fila 11
                        DB '.....311111113'   ;fila 12
                        DB '....3111111113'   ;fila 13
                        DB '...31111111113'   ;fila 14
                        DB '..311111111113'   ;fila 15
                        DB '.3111111111113'   ;fila 16
                        DB '31111111111113'   ;fila 17
                        DB '31111111111113'   ;fila 18
                        DB '31111111111113'   ;fila 19
                        DB '31111111111113'   ;fila 20
                        DB '33333333333333'   ;fila 21
    ICON_SHIELD         DB '......3.......'   ;fila 0
                        DB '.....333......'   ;fila 1
                        DB '.....333......'   ;fila 2
                        DB '......3.......'   ;fila 3
                        DB '......3.......'   ;fila 4
                        DB '..1111311111..'   ;fila 5
                        DB '.11222322211..'   ;fila 6
                        DB '1122223222211.'   ;fila 7
                        DB '1122233322211.'   ;fila 8
                        DB '1122233322211.'   ;fila 9
                        DB '1122223222211.'   ;fila 10
                        DB '.11222322211..'   ;fila 11
                        DB '..1122322111..'   ;fila 12
                        DB '...11131111...'   ;fila 13
                        DB '.....131......'   ;fila 14
                        DB '......3.......'   ;fila 15
                        DB '......3.......'   ;fila 16
                        DB '......3.......'   ;fila 17
                        DB '......3.......'   ;fila 18
                        DB '......3.......'   ;fila 19
                        DB '......3.......'   ;fila 20
                        DB '.....333......'   ;fila 21
;   ícono izquierdo y derecho de cada nivel
    CARD_ICONS          DW ICON_TREE,ICON_TREE_SNAKE        ;1 árboles, serpiente
                        DW ICON_ARK,ICON_ARK                ;2 arca y paloma
                        DW ICON_TOWER,ICON_TOWER            ;3 torres
                        DW ICON_WAVE,ICON_WAVE              ;4 muros de agua
                        DW ICON_SHIELD,ICON_SHIELD          ;5 lanza y escudo
;   dos líneas de consejo por nivel: ícono, su ancho y alto, primer texto
;   y su color, segundo texto y su color
    CARD_TIPS           DW ITEM_SPRITES+(ITEM_APPLE-1)*ITEM_SIZE,8,7 ;1
                        DW TEXT_T_APPLE,COLOR_RED,TEXT_T_WIDE,COLOR_GREEN       ;sus textos y colores
                        DW SNAKE_SPRITE,8,10                         ;1
                        DW TEXT_T_BEWARE,COLOR_GREEN,TEXT_T_SNAKE,COLOR_RED     ;sus textos y colores
                        DW ITEM_SPRITES+(ITEM_WOOD-1)*ITEM_SIZE,8,7  ;2
                        DW TEXT_T_WOOD,COLOR_RED,TEXT_T_LONGER,COLOR_GREEN      ;sus textos y colores
                        DW ITEM_SPRITES+(ITEM_DROP-1)*ITEM_SIZE,8,7  ;2
                        DW TEXT_T_WATER,COLOR_RED,TEXT_T_SHORTER,COLOR_GREEN    ;sus textos y colores
                        DW ARROW_SPRITE,3,7                          ;3
                        DW TEXT_T_SPACE,COLOR_RED,TEXT_T_ARROWS,COLOR_GREEN     ;sus textos y colores
                        DW BOMB_SPRITE,7,7                           ;3
                        DW TEXT_T_DODGE,COLOR_GREEN,TEXT_T_BOMBS,COLOR_RED      ;sus textos y colores
                        DW ITEM_SPRITES+(ITEM_FISH-1)*ITEM_SIZE,8,7  ;4
                        DW TEXT_T_FISH,COLOR_RED,TEXT_T_LIFE,COLOR_GREEN        ;sus textos y colores
                        DW ITEM_SPRITES+(ITEM_BREAD-1)*ITEM_SIZE,8,7 ;4
                        DW TEXT_T_BREAD,COLOR_RED,TEXT_T_LIFE,COLOR_GREEN       ;sus textos y colores
                        DW ITEM_SPRITES+(ITEM_STONE-1)*ITEM_SIZE,8,7 ;5
                        DW TEXT_T_FOREHEAD,COLOR_RED,TEXT_T_HITS,COLOR_GREEN    ;sus textos y colores
                        DW SPEAR_SPRITE,3,12                         ;5
                        DW TEXT_T_DODGE,COLOR_GREEN,TEXT_T_SPEARS,COLOR_RED     ;sus textos y colores
;   texto itálico grande: dónde empieza cada una de las 8 columnas de una
;   letra del BIOS y cuánto mide (1 o 2 píxeles: 12 píxeles por letra)
    ITALIC_COL_X        DB 0,1,3,4,6,7,9,10                 ;inicio de la columna
    ITALIC_COL_W        DB 1,2,1,2,1,2,1,2                  ;ancho de la columna
    FONT_SEG            DW 0F000h   ;fuente 8x8 del BIOS (INT 10h AX=1130h; el
    FONT_OFF            DW 0FA6Eh   ;  BIOS CGA la tiene en F000:FA6E)
    ITALIC_LINE         DW 0        ;línea del texto itálico (0..15)
    ITALIC_X0           DW 0        ;extremo izquierdo del texto
    ITALIC_Y            DW 0        ;primera línea del texto
    ITALIC_COLOR        DB 0        ;color que se dibuja
    TIP_X               DW 0        ;x del texto de una línea de consejo
    ICON_X              DW 0        ;x del ícono que se dibuja
    ICON_ROWS_LEFT      DW 0        ;filas del ícono que faltan
    ITALIC_CHAR_X       DW 0        ;x de la letra que se dibuja
    ITALIC_PTR          DW 0        ;-> letra que se dibuja
    ITALIC_BITS         DB 0        ;bits de la fila de esa letra
    FONT_COPY           DB FONT_CHARS*8 DUP (0) ;fuente 8x8 del BIOS, 8 bytes cada letra

;----------------------------------------------------------------- menú ---
;   el menú, elemento por elemento: tipo, columna, fila, color, texto
;   (tipos: MENU_TEXT, MENU_KEY = tecla en recuadro amarillo, MENU_ARROW)
    MENU_LAYOUT         DW MENU_ARROW,12,11,2,0                ;fila 11
                        DW MENU_KEY,14,11,3,TEXT_KEY_S          ;tecla en la columna 14, fila 11
                        DW MENU_TEXT,16,11,3,TEXT_START_GAME    ;texto en la columna 16, fila 11
                        DW MENU_KEY,14,13,3,TEXT_KEY_E         ;fila 13
                        DW MENU_TEXT,16,13,2,TEXT_EXIT_GAME     ;texto en la columna 16, fila 13
                        DW MENU_KEY,11,15,3,TEXT_KEY_A         ;fila 15
                        DW MENU_KEY,13,15,3,TEXT_KEY_D          ;tecla en la columna 13, fila 15
                        DW MENU_TEXT,15,15,1,TEXT_OR_MOUSE      ;texto en la columna 15, fila 15
                        DW MENU_ARROW,24,15,2,0                 ;flecha en la columna 24, fila 15
                        DW MENU_TEXT,26,15,1,TEXT_MOVE          ;texto en la columna 26, fila 15
                        DW MENU_KEY,9,17,3,TEXT_KEY_SPACE      ;fila 17
                        DW MENU_TEXT,15,17,1,TEXT_OR_CLICK      ;texto en la columna 15, fila 17
                        DW MENU_ARROW,24,17,2,0                 ;flecha en la columna 24, fila 17
                        DW MENU_TEXT,26,17,1,TEXT_M_LAUNCH      ;texto en la columna 26, fila 17
                        DW MENU_KEY,9,19,3,TEXT_KEY_P          ;fila 19
                        DW MENU_ARROW,11,19,2,0                 ;flecha en la columna 11, fila 19
                        DW MENU_TEXT,13,19,1,TEXT_PAUSE         ;texto en la columna 13, fila 19
                        DW MENU_KEY,21,19,3,TEXT_KEY_ESC        ;tecla en la columna 21, fila 19
                        DW MENU_ARROW,25,19,2,0                 ;flecha en la columna 25, fila 19
                        DW MENU_TEXT,27,19,1,TEXT_MENU_WORD     ;texto en la columna 27, fila 19
                        DW 0FFFFh                              ;fin
;   las opciones de la pantalla final (GAME OVER / YOU WIN!), como en el menú
    END_LAYOUT          DW MENU_ARROW,12,17,2,0                ;fila 17
                        DW MENU_KEY,14,17,3,TEXT_KEY_R         ;tecla en la columna 14
                        DW MENU_TEXT,16,17,3,TEXT_PLAY_AGAIN   ;texto en la columna 16
                        DW MENU_KEY,14,19,3,TEXT_KEY_E         ;fila 19
                        DW MENU_TEXT,16,19,2,TEXT_BACK_TO_MENU ;texto en la columna 16
                        DW 0FFFFh                              ;fin
;   fuegos artificiales de la victoria: x, y del centro, fase (0-6: un
;   anillo de chispas de radio 2 + 2 * fase, 7-10: oscuro), primer tic
    FIREWORKS           DW 26,62,0,0                ;arriba a la izquierda
                        DW 292,58,0,6               ;arriba a la derecha
                        DW 34,128,0,12              ;abajo a la izquierda
                        DW 286,130,0,18             ;abajo a la derecha
    FW_LEFT             DW 0        ;fuegos que faltan por actualizar
    FW_SPARKS_LEFT      DW 0        ;chispas del anillo que faltan por dibujar
    FW_SPARK_X          DW 0        ;x de la chispa que se dibuja
    FW_COLOR            DB 0        ;color del anillo (con XOR_PIXEL)
;   las 16 direcciones de las chispas: x, y para un radio de 8 píxeles
    FW_DIRS             DB 8,0,7,3,6,6,3,7,0,8,-3,7,-6,6,-7,3   ;derecha, abajo...
                        DB -8,0,-7,-3,-6,-6,-3,-7,0,-8,3,-7,6,-6,7,-3 ;...arriba
;   chispas fijas alrededor de los fuegos: x, y, color
    SPARKS              DW 32,38,1,310,54,1,316,76,1,288,77,2,302,77,1,39,79,3   ;x, y, color
                        DW 227,79,3,2,83,1,70,92,3,314,92,3,46,108,2,6,113,2     ;x, y, color
                        DW 9,123,2,306,130,2,9,133,1,69,136,3,45,146,3,28,149,2  ;x, y, color
                        DW 264,150,3,302,152,3,9,164,1,233,172,2                 ;x, y, color
;   piso del menú: líneas de la rejilla bajo el horizonte (se juntan a lo
;   lejos, como un piso en perspectiva)
    GRID_ROWS           DB 179,182,186,191,197,0            ;y de cada línea
    GRID_K              DW 0        ;línea de la rejilla que se dibuja (-22..22)
    GRID_Y              DW 0        ;y que se dibuja
;   estrellas del fondo del menú: x, y, color (parpadean)
    STARS               DW 54,3,2,146,4,2,234,5,3,316,9,1,16,10,3,254,18,2       ;x, y, color
                        DW 300,18,3,264,19,1,282,19,1,21,25,3,37,26,3,276,28,3   ;x, y, color
                        DW 9,29,2,75,29,3,291,34,2,27,49,2,303,49,3,13,55,3      ;x, y, color
                        DW 27,59,1,313,59,1,11,67,1,296,79,3,19,82,2,2,88,3      ;x, y, color
                        DW 58,90,1,33,93,3,267,96,2,11,101,3,281,103,3,46,104,3  ;x, y, color
                        DW 284,111,1,274,112,3,297,117,3,29,119,3,13,121,3,44,124,3 ;x, y, color
                        DW 286,126,1,61,127,3,267,129,3,306,130,3,15,138,3,301,138,2 ;x, y, color
                        DW 39,140,1,274,141,3                                    ;x, y, color
    CAT_X               DW CAT_MIN_X ;columna del gato
    CAT_DIR             DW 2        ;+2 -> camina a la derecha, -2 -> a la izquierda
    CAT_FRAME           DB 0        ;0/1: qué patas se dibujan
    RAT_X               DW CAT_MIN_X+CAT_W+24 ;columna del ratón (adelante)
    RAT_Y               DW RAT_GROUND_Y ;fila del ratón (salta)
    RAT_DIR             DW RAT_SPEED ;+2 -> corre a la derecha, -2 -> a la izquierda
    RAT_JUMP            DW 0        ;0 = corriendo, 1..13 = paso del salto
    RAT_OLD_X           DW 0        ;dónde estaba antes de este tic
    RAT_OLD_Y           DW 0        ;(para borrar solo lo que deja atrás)
    MENU_TICKS          DW 0        ;tics desde que se mostró el menú

;----------------------------------------------------------------- sonido ---
    SOUND_TIMER         DB 0        ;cuadros que le quedan al pitido actual
    RANDOM_SEED         DW 1234h    ;estado del generador de números al azar
;   melodías: (divisor, duración en tics de 55 ms) ... 0
    MELODY_START        DW 2280,1,1522,1,1140,2,0               ;C G C
    MELODY_LOSE_LIFE    DW 3044,2,4063,2,5424,2,9122,4,0        ;bajando
    MELODY_GAME_OVER    DW 3044,4,3620,4,4560,4,6088,9,0        ;triste
    MELODY_WIN          DW 2280,2,1810,2,1522,2,1140,3,1522,2,1140,8,0 ;alegre
;-----------------------------------------------------------------------------
;   MÚSICA DE FONDO: temas originales épicos y oscuros (miedo + épica), uno
;   para el título y el menú y otro distinto por nivel. Se repiten mientras corre el juego (MUSIC_TICK toca
;   un paso por tic). Cada nota es: divisor (1193182 / frecuencia), tics
;   (1 tic = 55 ms); NOTE_REST = silencio, 0 = fin (vuelve al principio).
;   El último tic de cada nota es silencio, así las notas suenan separadas
;   y fuertes. Los efectos del juego van primero: la música espera.
;   Recursos para el "miedo": tonalidades menores, semitonos (Mi-Fa, Re-Mib),
;   el tritono (Re-Sol#, Do-Fa#) y arpegios disminuidos. Para lo "épico": un
;   bajo grave que empuja, arpegios rápidos que suenan como acordes, y el
;   acorde mayor de dominante (La mayor en Re menor, Sol mayor en Do menor) al final.
;-----------------------------------------------------------------------------
;   título: miedo + épica - latido con un tritono, un golpe oscuro, un bajo que empuja (Re menor)
    MUSIC_TITLE         DW 8126,2,NOTE_REST,6,8126,2,NOTE_REST,6,5746,2,NOTE_REST,6,8126,2,NOTE_REST,6 ;1: D3 - D3 - G#3 -...
                        DW 8126,2,NOTE_REST,6,8126,2,NOTE_REST,6,7670,2,NOTE_REST,2,8126,2,NOTE_REST,2,5424,1 ;2a: D3 - D3...
                        DW 5119,1,5424,1,5119,1,NOTE_REST,4                      ;2b: Bb3 A3 Bb3 -
                        DW 4063,1,3417,1,2873,1,2416,1,2032,1,1708,1,1437,1,1208,1,1016,12 ;3a: D4 F4 G#4 B4 D5 F5 G#5 B5 D6
                        DW NOTE_REST,2,1076,4,1280,6                             ;3b: - C#6 Bb5
                        DW 8126,2,8126,2,4063,2,8126,2,3835,2,8126,2,2712,2,8126,2,8126,2 ;4a: D3 D3 D4 D3 Eb4 D3 A4 D3 D3
                        DW 8126,2,4063,2,8126,2,3835,2,8126,2,2712,2,8126,2      ;4b: D3 D4 D3 Eb4 D3 A4 D3
                        DW 10238,2,10238,2,5119,2,10238,2,4063,2,10238,2,3417,2,10238,2,10238,2 ;5a: Bb2 Bb2 Bb3 Bb2 D4 Bb...
                        DW 10238,2,5119,2,10238,2,4063,2,10238,2,3417,2,10238,2  ;5b: Bb2 Bb3 Bb2 D4 Bb2 F4 Bb2
                        DW 1016,8,1076,4,1016,4,1280,8,1356,4,1708,4             ;6: D6 C#6 D6 Bb5 A5 F5
                        DW 2560,1,2032,1,1708,1,1280,1,2560,1,2032,1,1708,1,1280,1,1280,8 ;7a: Bb4 D5 F5 Bb5 Bb4 D5 F5 Bb5...
                        DW 2712,1,2152,1,1810,1,1356,1,2712,1,2152,1,1810,1,1356,1,1356,8 ;7b: A4 C#5 E5 A5 A4 C#5 E5 A5 A5
                        DW 2032,1,1708,1,1356,1,1016,1,2032,1,1708,1,1356,1,1016,1,2032,1 ;8a: D5 F5 A5 D6 D5 F5 A5 D6 D5
                        DW 1708,1,1356,1,1016,1,1016,12,NOTE_REST,4,7670,2,8126,2,0 ;8b: F5 A5 D6 D6 - Eb3 D3
;   nivel 1: épica oscura y misteriosa, la Creación (La menor)
    MUSIC_LEVEL1        DW 5424,2,5424,2,3620,2,5424,2,3417,2,5424,2,3620,2,5424,2,5424,2 ;1a: A3 A3 E4 A3 F4 A3 E4 A3 A3
                        DW 5424,2,3620,2,5424,2,3417,2,5424,2,3620,2,5424,2      ;1b: A3 E4 A3 F4 A3 E4 A3
                        DW 5424,2,5424,2,3620,2,5424,2,3044,2,5424,2,3417,2,5424,2,5424,2 ;2a: A3 A3 E4 A3 G4 A3 F4 A3 A3
                        DW 5424,2,3620,2,5424,2,3044,2,5424,2,3417,2,5424,2      ;2b: A3 E4 A3 G4 A3 F4 A3
                        DW 2712,8,2280,4,2416,4,1810,12,NOTE_REST,4              ;3: A4 C5 B4 E5 -
                        DW 1708,4,1810,4,1918,4,1810,4,2416,16                   ;4: F5 E5 D#5 E5 B4
                        DW 6833,2,6833,2,4561,2,6833,2,2712,2,6833,2,2280,2,6833,2,6833,2 ;5a: F3 F3 C4 F3 A4 F3 C5 F3 F3
                        DW 6833,2,4561,2,6833,2,2712,2,6833,2,2280,2,6833,2      ;5b: F3 C4 F3 A4 F3 C5 F3
                        DW 7240,2,7240,2,4832,2,7240,2,2873,2,7240,2,2416,2,7240,2,7240,2 ;6a: E3 E3 B3 E3 G#4 E3 B4 E3 E3
                        DW 7240,2,4832,2,7240,2,2873,2,7240,2,2416,2,7240,2      ;6b: E3 B3 E3 G#4 E3 B4 E3
                        DW 1356,8,1437,4,1356,4,1140,8,1208,4,1437,4             ;7: A5 G#5 A5 C6 B5 G#5
                        DW 2712,1,2280,1,1810,1,1356,1,2712,1,2280,1,1810,1,1356,1,2712,1 ;8a: A4 C5 E5 A5 A4 C5 E5 A5 A4
                        DW 2280,1,1810,1,1356,1,1356,12,NOTE_REST,4,3620,2,3620,2,0 ;8b: C5 E5 A5 A5 - E4 E4
;   nivel 2: tormenta de miedo, el Diluvio - olas oscuras (Mi menor)
    MUSIC_LEVEL2        DW 3620,1,3044,1,2416,1,1810,1,1522,1,1810,1,2416,1,3044,1,3620,1 ;1a: E4 G4 B4 E5 G5 E5 B4 G4 E4
                        DW 3044,1,2416,1,1810,1,1522,1,1810,1,2416,1,3044,1,1208,8,1140,4 ;1b: G4 B4 E5 G5 E5 B4 G4 B5 C6
                        DW 1208,4                                                ;1c: B5
                        DW 4561,1,3620,1,3044,1,2280,1,1810,1,2280,1,3044,1,3620,1,4561,1 ;2a: C4 E4 G4 C5 E5 C5 G4 E4 C4
                        DW 3620,1,3044,1,2280,1,1810,1,2280,1,3044,1,3620,1,1810,8,1708,4 ;2b: E4 G4 C5 E5 C5 G4 E4 E5 F5
                        DW 1810,4                                                ;2c: E5
                        DW 5119,1,4305,1,3620,1,3044,1,2560,1,3044,1,3620,1,4305,1,5119,1 ;3a: A#3 C#4 E4 G4 A#4 G4 E4 C#4...
                        DW 4305,1,3620,1,3044,1,2560,1,3044,1,3620,1,4305,1,1522,8,1612,4 ;3b: C#4 E4 G4 A#4 G4 E4 C#4 G5 F#5
                        DW 1810,4                                                ;3c: E5
                        DW 4832,1,3835,1,3225,1,2416,1,1918,1,2416,1,3225,1,3835,1,4832,1 ;4a: B3 D#4 F#4 B4 D#5 B4 F#4 D#...
                        DW 3835,1,3225,1,2416,1,1918,1,2416,1,3225,1,3835,1,1612,8,1918,8 ;4b: D#4 F#4 B4 D#5 B4 F#4 D#4 F...
                        DW 1810,4,1810,4,1522,4,1208,4,905,12,854,4              ;5: E5 E5 G5 B5 E6 F6
                        DW 905,8,959,4,905,4,1208,8,1522,8                       ;6: E6 D#6 E6 B5 G5
                        DW 7240,2,7240,2,3620,2,7240,2,3417,2,7240,2,2416,2,7240,2,7240,2 ;7a: E3 E3 E4 E3 F4 E3 B4 E3 E3
                        DW 7240,2,3620,2,7240,2,3417,2,7240,2,2416,2,7240,2      ;7b: E3 E4 E3 F4 E3 B4 E3
                        DW 1208,16,2560,8,2416,8,0                               ;8: B5 A#4 B4
;   nivel 3: marcha de asedio oscura, Jericó - trompetas amenazantes (Sol menor)
    MUSIC_LEVEL3        DW 6088,4,6088,2,6088,2,6088,4,4063,4,3044,8,NOTE_REST,8 ;1: G3 G3 G3 G3 D4 G4 -
                        DW 6088,4,6088,2,6088,2,6088,4,4305,4,3044,8,NOTE_REST,8 ;2: G3 G3 G3 G3 Db4 G4 -
                        DW 3044,4,2560,4,2032,4,1522,4,1612,4,1522,4,2032,8      ;3: G4 Bb4 D5 G5 F#5 G5 D5
                        DW 1918,4,2032,4,2152,4,2032,4,2712,16                   ;4: Eb5 D5 C#5 D5 A4
                        DW 2032,2,2032,2,2032,2,2032,2,1522,8,2032,2,2032,2,2032,2,2032,2 ;5a: D5 D5 D5 D5 G5 D5 D5 D5 D5
                        DW 1437,8                                                ;5b: Ab5
                        DW 2032,2,2032,2,2032,2,2032,2,1280,8,1140,8,1016,8      ;6: D5 D5 D5 D5 Bb5 C6 D6
                        DW 959,8,1016,4,1140,4,1280,4,1356,4,1612,8              ;7: Eb6 D6 C6 Bb5 A5 F#5
                        DW 1522,1,1280,1,1016,1,761,1,1522,1,1280,1,1016,1,761,1,761,16 ;8a: G5 Bb5 D6 G6 G5 Bb5 D6 G6 G6
                        DW NOTE_REST,4,4063,2,6088,2,0                           ;8b: - D4 G3
;   nivel 4: temible y majestuoso, se abre el Mar Rojo (Fa menor -> Fa mayor)
    MUSIC_LEVEL4        DW 6833,2,NOTE_REST,2,4561,2,NOTE_REST,2,3417,4,2873,4,2280,16 ;1: F3 - C4 - F4 Ab4 C5
                        DW 2152,4,2280,4,2560,4,2873,4,3044,16                   ;2: Db5 C5 Bb4 Ab4 G4
                        DW 4305,2,NOTE_REST,2,2873,2,NOTE_REST,2,2152,4,1708,4,1437,16 ;3: Db4 - Ab4 - Db5 F5 Ab5
                        DW 1522,4,1708,4,1810,4,1708,4,2280,16                   ;4: G5 F5 E5 F5 C5
                        DW 1708,4,1708,4,1522,4,1437,4,1280,8,1140,8             ;5: F5 F5 G5 Ab5 Bb5 C6
                        DW 1076,4,1140,4,1280,4,1437,4,1522,8,1810,8             ;6: Db6 C6 Bb5 Ab5 G5 E5
                        DW 1076,1,1437,1,1708,1,2152,1,1076,1,1437,1,1708,1,2152,1,1076,8 ;7a: Db6 Ab5 F5 Db5 Db6 Ab5 F5 D...
                        DW 1140,1,1522,1,1810,1,2280,1,1140,1,1522,1,1810,1,2280,1,1140,8 ;7b: C6 G5 E5 C5 C6 G5 E5 C5 C6
                        DW 1708,1,1356,1,1140,1,854,1,1708,1,1356,1,1140,1,854,1,1708,1 ;8a: F5 A5 C6 F6 F5 A5 C6 F6 F5
                        DW 1356,1,1140,1,854,1,854,16,NOTE_REST,4,0              ;8b: A5 C6 F6 F6 -
;   nivel 5: terror y poder, el gigante Goliat (Do menor)
    MUSIC_LEVEL5        DW 9121,2,9121,2,4561,2,9121,2,4305,2,9121,2,3044,2,9121,2,9121,2 ;1a: C3 C3 C4 C3 Db4 C3 G4 C3 C3
                        DW 9121,2,4561,2,9121,2,4305,2,9121,2,3044,2,9121,2      ;1b: C3 C4 C3 Db4 C3 G4 C3
                        DW 9121,2,9121,2,4561,2,9121,2,3835,2,9121,2,3225,2,9121,2,9121,2 ;2a: C3 C3 C4 C3 Eb4 C3 F#4 C3 C3
                        DW 9121,2,4561,2,9121,2,3835,2,9121,2,3225,2,9121,2      ;2b: C3 C4 C3 Eb4 C3 F#4 C3
                        DW 11492,2,11492,2,5746,2,11492,2,4561,2,11492,2,3835,2,11492,2,11492,2 ;3a: Ab2 Ab2 Ab3 Ab2 C4 Ab...
                        DW 11492,2,5746,2,11492,2,4561,2,11492,2,3835,2,11492,2  ;3b: Ab2 Ab3 Ab2 C4 Ab2 Eb4 Ab2
                        DW 12175,2,12175,2,6088,2,12175,2,4832,2,12175,2,4063,2,12175,2,12175,2 ;4a: G2 G2 G3 G2 B3 G2 D4 ...
                        DW 12175,2,6088,2,12175,2,4832,2,12175,2,4063,2,12175,2  ;4b: G2 G3 G2 B3 G2 D4 G2
                        DW 2280,4,1918,4,1522,8,1612,4,1522,4,1437,8             ;5: C5 Eb5 G5 Gb5 G5 Ab5
                        DW 1522,4,1612,4,1522,4,1076,4,1140,16                   ;6: G5 F#5 G5 Db6 C6
                        DW 2873,1,2280,1,1918,1,1437,1,2873,1,2280,1,1918,1,1437,1,1437,8 ;7a: Ab4 C5 Eb5 Ab5 Ab4 C5 Eb5 A...
                        DW 3044,1,2416,1,2032,1,1522,1,3044,1,2416,1,2032,1,1522,1,1522,8 ;7b: G4 B4 D5 G5 G4 B4 D5 G5 G5
                        DW 2280,1,1918,1,1612,1,1356,1,2280,1,1918,1,1612,1,1356,1,1140,8 ;8a: C5 Eb5 Gb5 A5 C5 Eb5 Gb5 A5 C6
                        DW NOTE_REST,4,9121,2,9121,2,9121,2,9121,2,NOTE_REST,4,0 ;8b: - C3 C3 C3 C3 -
;   la música de cada nivel
    LEVEL_MUSIC         DW MUSIC_LEVEL1,MUSIC_LEVEL2,MUSIC_LEVEL3 ;niveles 1-3
                        DW MUSIC_LEVEL4,MUSIC_LEVEL5             ;niveles 4-5
    MUSIC_START         DW 0        ;primera nota (la música se repite)
    MUSIC_PTR           DW 0        ;siguiente nota de la música (0 = sin música)
    MUSIC_LEFT          DW 0        ;tics que le quedan a la nota actual
    MUSIC_NOTE          DW 0        ;divisor de la nota actual
    MUSIC_LEN           DW 0        ;duración de la nota actual (tics)
    MUSIC_ON_SPEAKER    DW 0        ;divisor que la música puso en el parlante
                                    ;(0 = el parlante no está tocando música)

;----------------------------------------------------------------- textos ---
;   ('$' marca el final, como en la función 09h de DOS)
    TEXT_SCORE          DB 'SCORE','$'                      ;palabra del marcador
    TEXT_HUD_LEVEL      DB '    LEVEL 1    ','$'    ;mensajes del marcador: 15 letras
    TEXT_PAUSED         DB '  ** PAUSED ** ','$'            ;se muestra durante la pausa
    TEXT_MSG_APPLE      DB '  WIDE PADDLE  ','$'            ;1 manzana
    TEXT_MSG_GRAPES     DB '  +100 POINTS  ','$'            ;2 uvas
    TEXT_MSG_DOVE       DB '   SLOW BALL   ','$'            ;3 paloma
    TEXT_MSG_TRUMPET    DB 'WALLS TREMBLE! ','$'            ;4 trompeta
    TEXT_MSG_MULTIBALL  DB '   MULTIBALL   ','$'            ;5 multibola
    TEXT_MSG_DROP       DB 'SHORTER PADDLE ','$'            ;6 gota de agua
    TEXT_MSG_WOOD       DB ' LONGER PADDLE ','$'            ;7 pedazo de madera
    TEXT_MSG_CROWN      DB '  EXTRA LIFE   ','$'            ;8 corona
    TEXT_MSG_FISH       DB '  FISH: +1 LIFE','$'            ;9 pez
    TEXT_MSG_BREAD      DB ' BREAD: +1 LIFE','$'            ;10 pan
    TEXT_MSG_STONE      DB ' STONE: +1 LIFE','$'            ;11 piedra
    TEXT_MSG_SNAKE      DB 'SNAKE! -2 LIVES','$'            ;te mordió la serpiente
    TEXT_MSG_BOMB       DB ' BOMB! -1 LIFE ','$'            ;explotó una bomba
    TEXT_MSG_SPEAR      DB 'SPEAR! -1 LIFE ','$'            ;te golpeó una lanza
    ITEM_MESSAGES       DW TEXT_MSG_APPLE,TEXT_MSG_GRAPES,TEXT_MSG_DOVE ;mensaje de
                        DW TEXT_MSG_TRUMPET,TEXT_MSG_MULTIBALL         ;cada objeto
                        DW TEXT_MSG_DROP,TEXT_MSG_WOOD,TEXT_MSG_CROWN  ;(por tipo
                        DW TEXT_MSG_FISH,TEXT_MSG_BREAD,TEXT_MSG_STONE ;de objeto)
    TEXT_LAUNCH         DB 'PRESS SPACE OR CLICK','$'       ;pelota esperando sobre la paleta
    TEXT_LAUNCH_CLEAR   DB '                    ','$'       ;(espacios para borrarlo)
    NUMBER_BUFFER       DB '00000','$'          ;PRINT_NUMBER escribe aquí

    TEXT_LOGO           DB 'ARKANOID','$'                   ;logo grande
    TEXT_SUB_8086       DB '8086','$'                       ;pantalla de título (rojo)
    TEXT_SUB_EDITION    DB 'ASSEMBLY EDITION','$'           ;(verde)
    TEXT_PRESS_KEY      DB 'PRESS ANY KEY','$'              ;texto que parpadea
    TEXT_PRESS_CLEAR    DB '             ','$'              ;(espacios para ocultarlo)
    TEXT_DONT_BE        DB 'DON',27h,'T BE','$'          ;27h = apóstrofo
    TEXT_AFRAID         DB 'AFRAID','$'                     ;palabra grande del menú

    TEXT_MENU_TITLE     DB 'A R K A N O I D','$'            ;título del menú
    TEXT_START_GAME     DB 'START GAME','$'                 ;textos del menú
    TEXT_EXIT_GAME      DB 'EXIT GAME','$'              ;texto del menú
    TEXT_OR_MOUSE       DB 'OR MOUSE','$'               ;texto del menú
    TEXT_MOVE           DB 'MOVE','$'                   ;texto del menú
    TEXT_OR_CLICK       DB 'OR CLICK','$'               ;texto del menú
    TEXT_M_LAUNCH       DB 'LAUNCH','$'                 ;texto del menú
    TEXT_PAUSE          DB 'PAUSE','$'                  ;texto del menú
    TEXT_MENU_WORD      DB 'MENU','$'                   ;texto del menú
    TEXT_KEY_S          DB 'S','$'                          ;teclas en recuadros
    TEXT_KEY_E          DB 'E','$'                      ;nombre de una tecla en recuadro
    TEXT_KEY_A          DB 'A','$'                      ;nombre de una tecla en recuadro
    TEXT_KEY_D          DB 'D','$'                      ;nombre de una tecla en recuadro
    TEXT_KEY_SPACE      DB 'SPACE','$'                  ;nombre de una tecla en recuadro
    TEXT_KEY_P          DB 'P','$'                      ;nombre de una tecla en recuadro
    TEXT_KEY_ESC        DB 'ESC','$'                    ;nombre de una tecla en recuadro
    TEXT_HIGH_SCORE     DB 'HIGH SCORE','$'                 ;etiqueta del récord

    TEXT_CARD_LEVEL     DB 'LEVEL 1','$'                    ;texto grande de la tarjeta
    TEXT_CARD_READY     DB 'GET READY!','$'                 ;texto que parpadea
    TEXT_CARD_CLEAR     DB '          ','$'                 ;(espacios para ocultarlo)
    TEXT_NAME_1         DB 'THE CREATION','$'               ;nombre del nivel 1
    TEXT_NAME_2         DB 'NOAH',27h,'S ARK','$'           ;nombre del nivel 2 (27h = apóstrofo)
    TEXT_NAME_3         DB 'THE WALLS OF JERICHO','$'       ;nombre del nivel 3
    TEXT_NAME_4         DB 'THE RED SEA','$'                ;nombre del nivel 4
    TEXT_NAME_5         DB 'DAVID VS GOLIATH','$'           ;nombre del nivel 5
    TEXT_SUB_1          DB 'THE GARDEN OF EDEN','$'         ;subtítulo del nivel 1
    TEXT_SUB_2          DB 'THE GREAT FLOOD','$'            ;subtítulo del nivel 2
    TEXT_SUB_3          DB 'THE SIEGE','$'                  ;subtítulo del nivel 3
    TEXT_SUB_4          DB 'THE DIVIDED PATH','$'           ;subtítulo del nivel 4
    TEXT_SUB_5          DB 'THE FINAL BOSS','$'             ;subtítulo del nivel 5
    TEXT_T_APPLE        DB 'APPLE:','$'                     ;textos de los consejos
    TEXT_T_WIDE         DB ' WIDE','$'                      ;(tarjeta de nivel)
    TEXT_T_BEWARE       DB 'BEWARE THE','$'             ;consejo de la tarjeta de nivel
    TEXT_T_SNAKE        DB ' SNAKE!','$'                ;consejo de la tarjeta de nivel
    TEXT_T_WOOD         DB 'WOOD:','$'                  ;consejo de la tarjeta de nivel
    TEXT_T_LONGER       DB ' LONGER','$'                ;consejo de la tarjeta de nivel
    TEXT_T_WATER        DB 'WATER:','$'                 ;consejo de la tarjeta de nivel
    TEXT_T_SHORTER      DB ' SHORTER','$'               ;consejo de la tarjeta de nivel
    TEXT_T_SPACE        DB 'SPACE:','$'                 ;consejo de la tarjeta de nivel
    TEXT_T_ARROWS       DB ' ARROWS','$'                ;consejo de la tarjeta de nivel
    TEXT_T_DODGE        DB 'DODGE THE','$'              ;consejo de la tarjeta de nivel
    TEXT_T_BOMBS        DB ' BOMBS!','$'                ;consejo de la tarjeta de nivel
    TEXT_T_FISH         DB 'FISH:','$'                  ;consejo de la tarjeta de nivel
    TEXT_T_BREAD        DB 'BREAD:','$'                 ;consejo de la tarjeta de nivel
    TEXT_T_LIFE         DB ' +1 LIFE','$'               ;consejo de la tarjeta de nivel
    TEXT_T_FOREHEAD     DB 'FOREHEAD:','$'              ;consejo de la tarjeta de nivel
    TEXT_T_HITS         DB ' 5 HITS','$'                ;consejo de la tarjeta de nivel
    TEXT_T_SPEARS       DB ' SPEARS!','$'               ;consejo de la tarjeta de nivel

    TEXT_GAME_OVER      DB 'GAME OVER','$'                  ;palabras grandes de la
    TEXT_YOU_WIN        DB 'YOU WIN!','$'                   ;pantalla final
    TEXT_FINAL_SCORE    DB 'FINAL SCORE','$'                ;etiqueta
    TEXT_NEW_RECORD     DB 'NEW HIGH SCORE!','$'            ;se muestra si hubo récord
    TEXT_PLAY_AGAIN     DB 'PLAY AGAIN','$'                 ;opciones de la
    TEXT_BACK_TO_MENU   DB 'MAIN MENU','$'                  ;pantalla final
    TEXT_KEY_R          DB 'R','$'                          ;nombre de una tecla en recuadro

DATA ENDS


;=============================================================================
;  SEGMENTO DE CÓDIGO: todos los procedimientos
;=============================================================================
CODE SEGMENT PARA 'CODE'

;-----------------------------------------------------------------------------
; MAIN - punto de entrada y bucle principal del juego
;   La misma estructura del tutorial de Pong: un bucle que mira la escena
;   actual (menú, juego, fin, salir) y, mientras se juega, hace un cuadro
;   cada vez que cambia el reloj de DOS (1/100 s).
;-----------------------------------------------------------------------------
    MAIN PROC FAR
    ASSUME CS:CODE,DS:DATA,SS:STACK      ;le dice al ensamblador cuáles son nuestros segmentos
        MOV AX,DATA                      ;carga la dirección del segmento DATA
        MOV DS,AX                        ;en DS para llegar a las variables

        CALL SET_KEYBOARD_RATE           ;teclas que se repiten más rápido -> paleta más suave
        CALL CLEAR_SCREEN                ;modo CGA 04h + paleta 0
        CALL INIT_MOUSE                  ;controlador del ratón (INT 33h), si existe
        CALL SHOW_SPLASH_SCREEN          ;logo grande de ARKANOID

    CHECK_TIME:                          ;bucle principal (misma estructura que el Pong)
        CMP EXITING_GAME,01h             ;¿el jugador eligió SALIR?
        JE START_EXIT_PROCESS            ;sí -> salir del programa
        CMP CURRENT_SCENE,SCENE_MENU     ;¿estamos en el menú principal?
        JE SHOW_MAIN_MENU                ;sí -> mostrar el menú
        CMP GAME_ACTIVE,00h              ;¿terminó la partida?
        JE SHOW_GAME_OVER                ;sí -> mostrar la pantalla de fin

        MOV AH,2Ch                       ;pide la hora del sistema
        INT 21h                          ;CH=hora CL=minuto DH=segundo DL=1/100 s
        CMP DL,TIME_AUX                  ;¿es igual a la anterior?
        JE CHECK_TIME                    ;sí -> revisar otra vez
        MOV TIME_AUX,DL                  ;no -> pasó el tiempo: cuadro nuevo

        CALL HANDLE_INPUT                ;teclado
        CMP CURRENT_SCENE,SCENE_MENU     ;¿se presionó ESC?
        JE CHECK_TIME                    ;sí -> saltar el resto del cuadro
        CALL HANDLE_MOUSE                ;ratón

        CALL ERASE_OBJECTS               ;borra todo lo que se mueve
        CALL MOVE_BALLS                  ;pelotas y sus choques
        CALL MOVE_ARROWS                 ;flechas (nivel 3)
        CALL MOVE_ITEM                   ;poder que cae
        CALL UPDATE_HAZARDS              ;serpiente, bombas y lanzas
        CALL UPDATE_TIMERS               ;tamaño de la paleta, mensajes, parpadeo
        CALL DRAW_OBJECTS                ;dibuja todo lo que se mueve
        CALL DRAW_UI                     ;puntaje, nivel y vidas
        CALL UPDATE_SOUND                ;apaga el pitido cuando se acaba su tiempo
        CALL MUSIC_TICK                  ;música de fondo (después de los pitidos)
        CALL CHECK_LEVEL_CLEARED         ;nivel siguiente / victoria

        JMP CHECK_TIME                   ;siguiente cuadro

    SHOW_GAME_OVER:
        CALL DRAW_GAME_OVER_MENU         ;espera R (otra vez) o E (menú)
        JMP CHECK_TIME                   ;de vuelta al bucle principal

    SHOW_MAIN_MENU:
        CALL DRAW_MAIN_MENU              ;espera S (jugar) o E (salir)
        JMP CHECK_TIME                   ;de vuelta al bucle principal

    START_EXIT_PROCESS:
        CALL CONCLUDE_EXIT_GAME          ;modo texto y de vuelta a DOS
        RET                              ;(nunca se llega aquí)
    MAIN ENDP

;=============================================================================
;  PREPARACIÓN DEL JUEGO
;=============================================================================

;-----------------------------------------------------------------------------
; START_NEW_GAME - puntaje 0, 3 vidas, nivel 1, y arma el primer nivel
;-----------------------------------------------------------------------------
    START_NEW_GAME PROC NEAR             ;reinicia puntaje y vidas y arma el nivel 1
        MOV SCORE,0                      ;todavía sin puntos
        MOV LIVES,START_LIVES            ;3 vidas
        MOV LEVEL,1                      ;primer nivel
        MOV GAME_WON,0                   ;Goliat todavía no está derrotado
        MOV NEW_RECORD,0                 ;todavía no hay récord nuevo

        PUSH ES                          ;siembra los números al azar con el
        MOV AX,0040h                     ;contador de tics del BIOS (0040:006C), así
        MOV ES,AX                        ;cada partida suelta objetos distintos
        MOV BX,006Ch                     ;posición del contador de tics
        MOV AX,ES:[BX]                   ;AX = tics desde la medianoche
        MOV RANDOM_SEED,AX               ;se usan como semilla
        POP ES                           ;restaura ES

        CALL INIT_LEVEL                  ;tarjeta + armar el nivel 1
        RET                              ;regresa a quien la llamó
    START_NEW_GAME ENDP

;-----------------------------------------------------------------------------
; LEVEL_INDEX - el nivel como índice de una tabla
;   SALIDA: BX = LEVEL - 1 (0..4)
;-----------------------------------------------------------------------------
    LEVEL_INDEX PROC NEAR                ;SALIDA: BX = LEVEL - 1
        MOV BL,LEVEL                     ;BL = 1..5
        XOR BH,BH                        ;BX = 1..5
        DEC BX                           ;BX = 0..4
        RET                              ;regresa a quien la llamó
    LEVEL_INDEX ENDP

;-----------------------------------------------------------------------------
; INIT_LEVEL - muestra la tarjeta "LEVEL n" y arma el nivel actual:
;   colores, paredes, ladrillos, marcador, paleta al centro y pelota sobre ella
;-----------------------------------------------------------------------------
    INIT_LEVEL PROC NEAR                 ;muestra la tarjeta y arma un nivel
        CALL STOP_MUSIC                  ;silencio
        CALL LOAD_LEVEL_STYLE            ;colores de este nivel
        CALL SHOW_LEVEL_CARD             ;"LEVEL n - nombre - GET READY!"

        CALL CLEAR_SCREEN                ;pantalla vacía
        CALL SET_LEVEL_PALETTE           ;paleta CGA de este nivel
        CALL DRAW_WALLS                  ;paredes de arriba, izquierda y derecha
        CALL LOAD_LEVEL_BRICKS           ;lee el mapa de texto del nivel
        MOV HUD_MSG_TIMER,0              ;(ningún mensaje del nivel anterior)
        MOV HUD_DIRTY,1                  ;dibuja el marcador ahora
        CALL DRAW_UI                     ;dibuja el marcador
        CALL DRAW_ALL_BRICKS             ;animado: el muro se construye fila por fila

        CALL LEVEL_INDEX                 ;velocidad de la pelota en este nivel
        MOV AL,LEVEL_SPEEDS[BX]          ;AL = 2, 3 o 4
        XOR AH,AH                        ;AX = AL
        MOV BALL_SPEED,AX                ;BALL_SPEED = AX

        MOV PADDLE_WIDTH,PADDLE_NORMAL_W ;la paleta vuelve al centro
        MOV PADDLE_X,PADDLE_START_X      ;con su ancho normal
        MOV PADDLE_DRAWN_X,PADDLE_START_X ;nada viejo que borrar
        MOV PADDLE_DRAWN_W,PADDLE_NORMAL_W ;PADDLE_DRAWN_W = PADDLE_NORMAL_W
        MOV PADDLE_DIRTY,1               ;dibujarla en el siguiente cuadro
        CALL CLEAR_POWER_UPS             ;sin objetos, flechas, peligros ni temporizadores
        MOV HAZARD_TIMER,0               ;los peligros empiezan a contar de nuevo
        MOV SNAKE_DONE,0                 ;la serpiente todavía no aparece
        MOV LIFE_ITEMS_LEFT,LIFE_ITEMS   ;se pueden atrapar 3 objetos de vida
        MOV HUD_MSG_TIMER,0              ;sin mensaje en el marcador

        CALL RESET_BALL_ON_PADDLE        ;la pelota espera ESPACIO / clic
        CALL FLUSH_KEYBOARD              ;olvida las teclas presionadas durante la tarjeta
        CALL DISCARD_MOUSE_INPUT         ;y los movimientos / clics del ratón

        CALL LEVEL_INDEX                 ;empieza la música de este nivel
        SHL BX,1                         ;BX = (nivel - 1) * 2
        MOV SI,LEVEL_MUSIC[BX]           ;SI -> su música
        CALL START_MUSIC                 ;llama a START_MUSIC
        RET                              ;regresa a quien la llamó
    INIT_LEVEL ENDP

;-----------------------------------------------------------------------------
; CLEAR_POWER_UPS - quita el objeto que cae, las flechas, el peligro y el
;   temporizador de la paleta (al empezar un nivel y al perder una vida)
;-----------------------------------------------------------------------------
    CLEAR_POWER_UPS PROC NEAR            ;sin objeto, flecha, peligro ni temporizador
        MOV ITEM_ACTIVE,0                ;ningún objeto cae
        MOV HAZARD_ON,0                  ;ningún peligro cae
        MOV ARROWS_ON,0                  ;sin flecha 0
        MOV [ARROWS_ON+2],0              ;sin flecha 1
        MOV FIRE_REQUEST,0               ;sin disparo pendiente
        MOV SIZE_TIMER,0                 ;se acaba el efecto de tamaño de la paleta
        RET                              ;regresa a quien la llamó
    CLEAR_POWER_UPS ENDP

;-----------------------------------------------------------------------------
; LOAD_LEVEL_STYLE - copia los 7 colores del nivel desde LEVEL_STYLES
;   (pared, pelota, cuerpo, puntas y línea del pergamino, etiqueta y valor del marcador)
;-----------------------------------------------------------------------------
    LOAD_LEVEL_STYLE PROC NEAR           ;copia los 7 colores del nivel
        CALL LEVEL_INDEX                 ;BX = nivel - 1
        MOV AX,BX                        ;AX = BX
        MOV CL,7                         ;7 bytes por nivel
        MUL CL                           ;AX = (nivel - 1) * 7
        MOV SI,AX                        ;SI = AX
        ADD SI,OFFSET LEVEL_STYLES       ;SI -> colores de este nivel
        MOV AL,[SI]                      ;pared
        MOV COLOR_WALL,AL                ;COLOR_WALL = AL
        MOV AL,[SI+1]                    ;pelota
        MOV COLOR_BALL,AL                ;COLOR_BALL = AL
        MOV AL,[SI+2]                    ;cuerpo del pergamino
        MOV COLOR_BODY,AL                ;COLOR_BODY = AL
        MOV AL,[SI+3]                    ;puntas del pergamino
        MOV COLOR_ROLL,AL                ;COLOR_ROLL = AL
        MOV AL,[SI+4]                    ;línea del pergamino
        MOV COLOR_LINE,AL                ;COLOR_LINE = AL
        MOV AL,[SI+5]                    ;palabras del marcador
        MOV COLOR_LABEL,AL               ;COLOR_LABEL = AL
        MOV AL,[SI+6]                    ;números del marcador
        MOV COLOR_VALUE,AL               ;COLOR_VALUE = AL
        RET                              ;regresa a quien la llamó
    LOAD_LEVEL_STYLE ENDP

;-----------------------------------------------------------------------------
; LOAD_LEVEL_BRICKS - lee el mapa de texto del nivel en BRICK_KIND (la
;   letra) y BRICK_HITS (golpes necesarios), cuenta los ladrillos rompibles y
;   recuerda dónde está la frente de Goliat ('H')
;-----------------------------------------------------------------------------
    LOAD_LEVEL_BRICKS PROC NEAR          ;lee el mapa de texto del nivel
        CALL LEVEL_INDEX                 ;BX = nivel - 1
        MOV AX,BX                        ;AX = BX
        MOV CX,BRICK_COUNT               ;182 letras por mapa
        MUL CX                           ;AX = (nivel - 1) * 182
        MOV SI,AX                        ;SI = AX
        ADD SI,OFFSET LEVEL_MAPS         ;SI -> primera letra del mapa
        XOR BX,BX                        ;BX = número de ladrillo (0..181)
        MOV BRICKS_LEFT,0                ;vuelve a contar los ladrillos
        MOV WEAK_INDEX,0FFFFh            ;(todavía) no hay frente
    LLB_NEXT:
        MOV AL,[SI]                      ;AL = letra de esta celda
        MOV BRICK_KIND[BX],AL            ;la guarda
        MOV BRICK_HITS[BX],0             ;no hay ladrillo salvo que encontremos uno
        CMP AL,'.'                       ;celda vacía
        JE LLB_SKIP                      ;si son iguales, salta a LLB_SKIP
        CALL FIND_KIND                   ;¿cuántos golpes necesita?
        MOV AL,KIND_HITS                 ;AL = KIND_HITS
        MOV BRICK_HITS[BX],AL            ;el ladrillo está vivo
        CMP AL,INDESTRUCTIBLE            ;las torres no se cuentan
        JE LLB_SKIP                      ;si son iguales, salta a LLB_SKIP
        INC BRICKS_LEFT                  ;un ladrillo más por romper
        CMP BRICK_KIND[BX],'H'           ;recuerda la frente de Goliat
        JNE LLB_SKIP                     ;si no son iguales, salta a LLB_SKIP
        MOV WEAK_INDEX,BX                ;WEAK_INDEX = BX
    LLB_SKIP:
        INC SI                           ;siguiente letra
        INC BX                           ;siguiente ladrillo
        CMP BX,BRICK_COUNT               ;¿ya van los 182?
        JB LLB_NEXT                      ;si es menor, salta a LLB_NEXT
        RET                              ;regresa a quien la llamó
    LOAD_LEVEL_BRICKS ENDP

;-----------------------------------------------------------------------------
; FIND_KIND - busca una letra del mapa en KIND_TABLE
;   ENTRADA: AL = letra del mapa
;   SALIDA: KIND_BASE, KIND_DETAIL (colores), KIND_HITS, KIND_STYLE
;-----------------------------------------------------------------------------
    FIND_KIND PROC NEAR                  ;ENTRADA: AL = letra del mapa
        PUSH BX                          ;SALIDA: KIND_BASE/DETAIL/HITS/STYLE
        MOV BX,OFFSET KIND_TABLE         ;BX -> primera fila de la tabla
    FK_NEXT_KIND:
        CMP BYTE PTR [BX],0              ;fin de la tabla: ladrillo liso
        JE FK_FOUND                      ;si son iguales, salta a FK_FOUND
        CMP [BX],AL                      ;¿es esta letra?
        JE FK_FOUND                      ;si son iguales, salta a FK_FOUND
        ADD BX,KIND_SIZE                 ;siguiente fila (5 bytes)
        JMP FK_NEXT_KIND                 ;salta a FK_NEXT_KIND
    FK_FOUND:
        CMP BYTE PTR [BX],0              ;¿llegamos al final?
        JNE FK_COPY                      ;si no son iguales, salta a FK_COPY
        MOV BX,OFFSET KIND_TABLE         ;letra desconocida -> primer tipo
    FK_COPY:
        MOV AL,[BX+1]                    ;color base
        MOV KIND_BASE,AL                 ;KIND_BASE = AL
        MOV AL,[BX+2]                    ;color de detalle
        MOV KIND_DETAIL,AL               ;KIND_DETAIL = AL
        MOV AL,[BX+3]                    ;golpes necesarios
        MOV KIND_HITS,AL                 ;KIND_HITS = AL
        MOV AL,[BX+4]                    ;estilo de dibujo
        MOV KIND_STYLE,AL                ;KIND_STYLE = AL
        POP BX                           ;restaura BX
        RET                              ;regresa a quien la llamó
    FIND_KIND ENDP

;-----------------------------------------------------------------------------
; RESET_BALL_ON_PADDLE - solo la pelota 0 en juego, esperando sobre la
;   paleta, y el mensaje "PRESS SPACE OR CLICK"
;-----------------------------------------------------------------------------
    RESET_BALL_ON_PADDLE PROC NEAR       ;una pelota, esperando sobre la paleta
        MOV BALL_STUCK,1                 ;la pelota 0 sigue a la paleta
        MOV BALLS_ON,1                   ;pelota 0 en juego
        MOV [BALLS_ON+2],0               ;pelotas 1 y 2 fuera
        MOV [BALLS_ON+4],0               ;[BALLS_ON+4] = 0
        CALL STICK_BALL_TO_PADDLE        ;BALL_X, BALL_Y sobre la paleta
        MOV AX,BALL_X                    ;las copia a la pelota 0
        MOV BALLS_X,AX                   ;BALLS_X = AX
        MOV AX,BALL_Y                    ;AX = BALL_Y
        MOV BALLS_Y,AX                   ;BALLS_Y = AX

        MOV SI,OFFSET TEXT_LAUNCH        ;"PRESS SPACE OR CLICK"
        MOV DH,LAUNCH_ROW                ;fila
        MOV DL,LAUNCH_COL                ;columna
        MOV BL,COLOR_VALUE               ;color
        CALL PRINT_STRING                ;escribe el texto
        RET                              ;regresa a quien la llamó
    RESET_BALL_ON_PADDLE ENDP

;-----------------------------------------------------------------------------
; STICK_BALL_TO_PADDLE - pone la pelota de trabajo centrada sobre la paleta
;   SALIDA: BALL_X, BALL_Y
;-----------------------------------------------------------------------------
    STICK_BALL_TO_PADDLE PROC NEAR       ;pelota centrada sobre la paleta
        MOV AX,PADDLE_WIDTH              ;AX = ancho / 2
        SHR AX,1                         ;AX = AX / 2
        ADD AX,PADDLE_X                  ;AX = centro de la paleta
        SUB AX,BALL_HALF                 ;menos la mitad de la pelota
        MOV BALL_X,AX                    ;BALL_X = AX
        MOV BALL_Y,PADDLE_Y-BALL_SIZE    ;justo encima de la paleta
        RET                              ;regresa a quien la llamó
    STICK_BALL_TO_PADDLE ENDP

;=============================================================================
;  ENTRADA (TECLADO Y RATÓN)
;=============================================================================

;-----------------------------------------------------------------------------
; HANDLE_INPUT - lee todas las teclas que esperan en el búfer del BIOS
;   flechas / A D: mover   ESPACIO: lanzar o disparar   P: pausa
;   N: saltar el nivel (demo)   ESC: volver al menú
;-----------------------------------------------------------------------------
    HANDLE_INPUT PROC NEAR               ;lee todas las teclas que esperan en el búfer
    HI_NEXT_KEY:
        MOV AH,01h                       ;¿hay alguna tecla esperando?
        INT 16h                          ;(ZF = 1 -> no hay tecla)
        JNZ HI_READ_KEY                  ;ZF = 0 -> sí
        RET                              ;búfer vacío -> listo
    HI_READ_KEY:
        MOV AH,00h                       ;la lee: AH = código de tecla, AL = ASCII
        INT 16h                          ;servicio 16h del BIOS

        CMP AH,SCAN_LEFT                 ;¿flecha izquierda?
        JE HI_LEFT                       ;si son iguales, salta a HI_LEFT
        CMP AH,SCAN_RIGHT                ;¿flecha derecha?
        JE HI_RIGHT                      ;si son iguales, salta a HI_RIGHT
        CMP AL,' '                       ;¿barra espaciadora?
        JE HI_ACTION                     ;si son iguales, salta a HI_ACTION
        CMP AL,KEY_ESC                   ;¿ESC?
        JE HI_ESCAPE                     ;si son iguales, salta a HI_ESCAPE
        OR AL,20h                        ;letras a minúscula ('A' -> 'a')
        CMP AL,'a'                       ;A = izquierda
        JE HI_LEFT                       ;si son iguales, salta a HI_LEFT
        CMP AL,'d'                       ;D = derecha
        JE HI_RIGHT                      ;si son iguales, salta a HI_RIGHT
        CMP AL,'p'                       ;P = pausa
        JE HI_PAUSE                      ;si son iguales, salta a HI_PAUSE
        CMP AL,'n'                       ;N = nivel siguiente (demo)
        JE HI_SKIP_LEVEL                 ;si son iguales, salta a HI_SKIP_LEVEL
        JMP HI_NEXT_KEY                  ;cualquier otra tecla se ignora

    HI_LEFT:
        MOV AX,-PADDLE_SPEED             ;8 píxeles a la izquierda
        CALL MOVE_PADDLE                 ;mueve la paleta
        JMP HI_NEXT_KEY                  ;siguiente tecla

    HI_RIGHT:
        MOV AX,PADDLE_SPEED              ;8 píxeles a la derecha
        CALL MOVE_PADDLE                 ;mueve la paleta
        JMP HI_NEXT_KEY                  ;siguiente tecla

    HI_ACTION:
        CALL PRIMARY_ACTION              ;lanza la pelota o dispara
        JMP HI_NEXT_KEY                  ;siguiente tecla

    HI_SKIP_LEVEL:                       ;N: atajo de demo, termina el nivel
        MOV BRICKS_LEFT,0                ;CHECK_LEVEL_CLEARED hace lo demás
        JMP HI_NEXT_KEY                  ;siguiente tecla

    HI_PAUSE:
        CALL PAUSE_GAME                  ;espera P (o ESC)
        CMP CURRENT_SCENE,SCENE_MENU     ;se presionó ESC durante la pausa
        JNE HI_NEXT_KEY                  ;no -> sigue leyendo teclas
        RET                              ;sí -> de vuelta al bucle principal

    HI_ESCAPE:                           ;salir al menú principal
        CALL STOP_MUSIC                  ;silencio
        CALL UPDATE_HIGH_SCORE           ;guarda el mejor puntaje
        MOV CURRENT_SCENE,SCENE_MENU     ;el bucle principal mostrará el menú
        RET                              ;regresa a quien la llamó
    HANDLE_INPUT ENDP

;-----------------------------------------------------------------------------
; HANDLE_MOUSE - el ratón mueve la paleta; un clic izquierdo = ESPACIO
;   (INT 33h: AX=0Bh da el movimiento desde la última vez, AX=05h los clics)
;-----------------------------------------------------------------------------
    HANDLE_MOUSE PROC NEAR               ;ratón: mueve la paleta, clic = acción
        CMP MOUSE_PRESENT,0              ;no hay controlador de ratón -> nada que hacer
        JE HM_DONE                       ;si son iguales, salta a HM_DONE
        MOV AX,000Bh                     ;movimiento desde la última llamada
        INT 33h                          ;CX = mickeys horizontales (con signo)
        MOV AX,CX                        ;AX = píxeles a mover
        CMP AX,0                         ;¿se movió?
        JE HM_BUTTONS                    ;si son iguales, salta a HM_BUTTONS
        CALL MOVE_PADDLE                 ;1 mickey = 1 píxel
    HM_BUTTONS:
        MOV AX,0005h                     ;información de los botones
        MOV BX,0000h                     ;BX = 0 -> botón izquierdo
        INT 33h                          ;BX = clics desde la última llamada
        CMP BX,0                         ;¿algún clic?
        JE HM_DONE                       ;si son iguales, salta a HM_DONE
        CALL PRIMARY_ACTION              ;igual que ESPACIO
    HM_DONE:
        RET                              ;regresa a quien la llamó
    HANDLE_MOUSE ENDP

;-----------------------------------------------------------------------------
; MOVE_PADDLE - mueve la paleta
;   ENTRADA: AX = píxeles (negativo = izquierda)
;-----------------------------------------------------------------------------
    MOVE_PADDLE PROC NEAR                ;ENTRADA: AX = píxeles (negativo = izquierda)
        ADD PADDLE_X,AX                  ;posición nueva
        CALL CLAMP_PADDLE                ;pero no dentro de las paredes
        MOV PADDLE_DIRTY,1               ;redibujarla en este cuadro
        RET                              ;regresa a quien la llamó
    MOVE_PADDLE ENDP

;-----------------------------------------------------------------------------
; SET_PADDLE_WIDTH - cambia el ancho de la paleta manteniendo su centro
;   ENTRADA: AX = ancho nuevo (24, 40 o 64)
;-----------------------------------------------------------------------------
    SET_PADDLE_WIDTH PROC NEAR           ;ENTRADA: AX = ancho nuevo
        MOV BX,PADDLE_WIDTH              ;BX = ancho viejo - ancho nuevo
        SUB BX,AX                        ;BX = BX - AX
        SAR BX,1                         ;la mitad (puede ser negativa)
        ADD PADDLE_X,BX                  ;el mismo centro de antes
        MOV PADDLE_WIDTH,AX              ;el ancho nuevo
        CALL CLAMP_PADDLE                ;no dentro de las paredes
        MOV PADDLE_DIRTY,1               ;redibujarla
        RET                              ;regresa a quien la llamó
    SET_PADDLE_WIDTH ENDP

;-----------------------------------------------------------------------------
; CLAMP_PADDLE - mantiene PADDLE_X entre la pared izquierda y la derecha
;-----------------------------------------------------------------------------
    CLAMP_PADDLE PROC NEAR               ;mantiene la paleta entre las paredes
        PUSH AX                          ;guarda AX
        CMP PADDLE_X,FIELD_LEFT          ;¿demasiado a la izquierda?
        JGE CP_CHECK_RIGHT               ;si es mayor o igual (con signo), salta a CP_CHECK_RIGHT
        MOV PADDLE_X,FIELD_LEFT          ;se detiene en la pared izquierda
    CP_CHECK_RIGHT:
        MOV AX,FIELD_RIGHT               ;AX = FIELD_RIGHT
        SUB AX,PADDLE_WIDTH              ;AX = mayor x permitida
        CMP PADDLE_X,AX                  ;¿demasiado a la derecha?
        JLE CP_DONE                      ;si es menor o igual (con signo), salta a CP_DONE
        MOV PADDLE_X,AX                  ;se detiene en la pared derecha
    CP_DONE:
        POP AX                           ;restaura AX
        RET                              ;regresa a quien la llamó
    CLAMP_PADDLE ENDP

;-----------------------------------------------------------------------------
; PRIMARY_ACTION - ESPACIO o clic: lanza la pelota si espera sobre la
;   paleta; en el nivel 3 dispara una flecha desde el centro de la paleta
;-----------------------------------------------------------------------------
    PRIMARY_ACTION PROC NEAR             ;ESPACIO / clic
        CMP BALL_STUCK,0                 ;¿la pelota está esperando?
        JE PA_SHOOT                      ;si son iguales, salta a PA_SHOOT
        CALL LAUNCH_BALL                 ;pelota sobre la paleta -> lanzarla
        RET                              ;regresa a quien la llamó
    PA_SHOOT:
        CMP LEVEL,ARROW_LEVEL            ;nivel 3 -> disparar una flecha
        JNE PA_DONE                      ;(se crea en MOVE_ARROWS, después de
        MOV FIRE_REQUEST,1               ;borrar el cuadro anterior)
    PA_DONE:
        RET                              ;regresa a quien la llamó
    PRIMARY_ACTION ENDP

;-----------------------------------------------------------------------------
; LAUNCH_BALL - suelta la pelota 0 hacia arriba, a la izquierda o a la derecha al azar
;-----------------------------------------------------------------------------
    LAUNCH_BALL PROC NEAR                ;suelta la pelota 0
        MOV BALL_STUCK,0                 ;ya no sigue a la paleta
        MOV BALLS_VX,2                   ;dirección al azar: izquierda o derecha
        CALL RANDOM                      ;AX = número al azar
        TEST AH,80h                      ;un bit al azar
        JZ LB_SET_Y                      ;si es cero, salta a LB_SET_Y
        MOV BALLS_VX,-2                  ;a la izquierda
    LB_SET_Y:
        MOV AX,BALL_SPEED                ;siempre sube primero
        NEG AX                           ;negativo = arriba
        MOV BALLS_VY,AX                  ;BALLS_VY = AX

        MOV SI,OFFSET TEXT_LAUNCH_CLEAR  ;borra "PRESS SPACE OR CLICK"
        MOV DH,LAUNCH_ROW                ;(espacios en negro)
        MOV DL,LAUNCH_COL                ;DL = LAUNCH_COL
        MOV BL,COLOR_BLACK               ;BL = COLOR_BLACK
        CALL PRINT_STRING                ;escribe el texto

        MOV AX,SND_LAUNCH                ;pitido de 1000 Hz
        MOV CL,2                         ;durante 2 cuadros
        CALL PLAY_SOUND                  ;empieza el pitido
        RET                              ;regresa a quien la llamó
    LAUNCH_BALL ENDP

;-----------------------------------------------------------------------------
; PAUSE_GAME - escribe "PAUSED" en el marcador y espera P (seguir) o ESC
;   (volver al menú)
;-----------------------------------------------------------------------------
    PAUSE_GAME PROC NEAR                 ;P: espera hasta que se presione P otra vez
        CALL SPEAKER_OFF                 ;silencio
        MOV SI,OFFSET TEXT_PAUSED        ;"** PAUSED **" en el marcador
        MOV DH,HUD_ROW                   ;DH = HUD_ROW
        MOV DL,HUD_MSG_COL               ;DL = HUD_MSG_COL
        MOV BL,COLOR_VALUE               ;BL = COLOR_VALUE
        CALL PRINT_STRING                ;escribe el texto
    PG_WAIT_KEY:
        MOV AH,00h                       ;espera una tecla
        INT 16h                          ;AL = ASCII
        CMP AL,KEY_ESC                   ;¿ESC?
        JE PG_QUIT                       ;si son iguales, salta a PG_QUIT
        OR AL,20h                        ;minúscula
        CMP AL,'p'                       ;¿otra vez P?
        JE PG_RESUME                     ;si son iguales, salta a PG_RESUME
        JMP PG_WAIT_KEY                  ;otras teclas: sigue esperando
    PG_QUIT:
        CALL STOP_MUSIC                  ;ESC: salir al menú principal
        CALL UPDATE_HIGH_SCORE           ;guarda el mejor puntaje
        MOV CURRENT_SCENE,SCENE_MENU     ;CURRENT_SCENE = SCENE_MENU
        RET                              ;regresa a quien la llamó
    PG_RESUME:
        MOV HUD_DIRTY,1                  ;se vuelve a escribir el marcador
        CALL DISCARD_MOUSE_INPUT         ;ignora el ratón durante la pausa
        RET                              ;regresa a quien la llamó
    PAUSE_GAME ENDP

;=============================================================================
;  PELOTAS
;  Hasta 3 pelotas viven en los arreglos BALLS_ON/X/Y/VX/VY. En cada cuadro
;  cada pelota se copia a la "pelota de trabajo" (BALL_X, BALL_Y, ...), se
;  mueve con el mismo código del Pong y se copia de vuelta.
;=============================================================================

;-----------------------------------------------------------------------------
; MOVE_BALLS - mueve cada pelota en juego; si no queda ninguna, se pierde una vida
;-----------------------------------------------------------------------------
    MOVE_BALLS PROC NEAR                 ;mueve cada pelota que está en juego
        XOR BX,BX                        ;BX = número de pelota * 2 (0, 2, 4)
    MBS_NEXT_BALL:
        CMP BALLS_ON[BX],0               ;¿esta pelota está en juego?
        JE MBS_SKIP                      ;si son iguales, salta a MBS_SKIP
        MOV CURRENT_BALL,BX              ;recuerda qué pelota movemos
        CALL LOAD_BALL                   ;arreglos -> copia de trabajo
        CALL MOVE_BALL                   ;la mueve, rebota, rompe ladrillos
        MOV BX,CURRENT_BALL              ;(las llamadas de arriba cambian BX)
        CALL STORE_BALL                  ;copia de trabajo -> arreglos
    MBS_SKIP:
        ADD BX,2                         ;siguiente pelota
        CMP BX,MAX_BALLS*2               ;compara BX con MAX_BALLS*2
        JB MBS_NEXT_BALL                 ;si es menor, salta a MBS_NEXT_BALL

        MOV AX,BALLS_ON                  ;¿no queda ninguna pelota en juego?
        OR AX,[BALLS_ON+2]               ;(OR de las 3 banderas = 0)
        OR AX,[BALLS_ON+4]               ;AX = AX OR [BALLS_ON+4]
        JNZ MBS_DONE                     ;si no es cero, salta a MBS_DONE
        MOV AL,1                         ;cayeron todas las pelotas: 1 vida menos
        CALL LOSE_LIVES                  ;llama a LOSE_LIVES
    MBS_DONE:
        RET                              ;regresa a quien la llamó
    MOVE_BALLS ENDP

;-----------------------------------------------------------------------------
; LOAD_BALL - copia la pelota BX de los arreglos a la pelota de trabajo
;   ENTRADA: BX = número de pelota * 2
;-----------------------------------------------------------------------------
    LOAD_BALL PROC NEAR                  ;ENTRADA: BX = número de pelota * 2
        MOV AX,BALLS_X[BX]               ;posición
        MOV BALL_X,AX                    ;BALL_X = AX
        MOV AX,BALLS_Y[BX]               ;AX = BALLS_Y[BX]
        MOV BALL_Y,AX                    ;BALL_Y = AX
        MOV AX,BALLS_VX[BX]              ;velocidad
        MOV BALL_VELOCITY_X,AX           ;BALL_VELOCITY_X = AX
        MOV AX,BALLS_VY[BX]              ;AX = BALLS_VY[BX]
        MOV BALL_VELOCITY_Y,AX           ;BALL_VELOCITY_Y = AX
        MOV BALL_LOST,0                  ;no perdida (todavía)
        RET                              ;regresa a quien la llamó
    LOAD_BALL ENDP

;-----------------------------------------------------------------------------
; STORE_BALL - copia la pelota de trabajo de vuelta a los arreglos; una
;   pelota perdida sale del juego
;   ENTRADA: BX = número de pelota * 2
;-----------------------------------------------------------------------------
    STORE_BALL PROC NEAR                 ;ENTRADA: BX = número de pelota * 2
        MOV AX,BALL_X                    ;posición
        MOV BALLS_X[BX],AX               ;BALLS_X[BX] = AX
        MOV AX,BALL_Y                    ;AX = BALL_Y
        MOV BALLS_Y[BX],AX               ;BALLS_Y[BX] = AX
        MOV AX,BALL_VELOCITY_X           ;velocidad
        MOV BALLS_VX[BX],AX              ;BALLS_VX[BX] = AX
        MOV AX,BALL_VELOCITY_Y           ;AX = BALL_VELOCITY_Y
        MOV BALLS_VY[BX],AX              ;BALLS_VY[BX] = AX
        CMP BALL_LOST,0                  ;¿se cayó?
        JE SB_DONE                       ;si son iguales, salta a SB_DONE
        MOV BALLS_ON[BX],0               ;esta pelota se cayó de la pantalla
    SB_DONE:
        RET                              ;regresa a quien la llamó
    STORE_BALL ENDP

;-----------------------------------------------------------------------------
; MOVE_BALL - mueve la pelota de trabajo un cuadro (o la deja sobre la paleta)
;-----------------------------------------------------------------------------
    MOVE_BALL PROC NEAR                  ;mueve la pelota de trabajo un cuadro
        CMP BALL_STUCK,0                 ;¿esperando ESPACIO?
        JE MB_FLYING                     ;si son iguales, salta a MB_FLYING
        CALL STICK_BALL_TO_PADDLE        ;esperando: sigue a la paleta
        RET                              ;regresa a quien la llamó
    MB_FLYING:
        CALL MOVE_BALL_HORIZONTALLY      ;X e Y se mueven por separado para
        CALL MOVE_BALL_VERTICALLY        ;saber qué velocidad invertir
        RET                              ;regresa a quien la llamó
    MOVE_BALL ENDP

;-----------------------------------------------------------------------------
; SET_HIT_FROM_BALL - el rectángulo para CHECK_BRICK_COLLISION es la pelota
;-----------------------------------------------------------------------------
    SET_HIT_FROM_BALL PROC NEAR          ;el rectángulo a probar es la pelota
        MOV AX,BALL_X                    ;x, y de la pelota
        MOV HIT_X,AX                     ;HIT_X = AX
        MOV AX,BALL_Y                    ;AX = BALL_Y
        MOV HIT_Y,AX                     ;HIT_Y = AX
        MOV HIT_W,BALL_SIZE              ;4 x 4 píxeles
        MOV HIT_H,BALL_SIZE              ;HIT_H = BALL_SIZE
        RET                              ;regresa a quien la llamó
    SET_HIT_FROM_BALL ENDP

;-----------------------------------------------------------------------------
; MOVE_BALL_HORIZONTALLY - movimiento en X: paredes de los lados y ladrillos
;   Al golpear un ladrillo la pelota vuelve a su X anterior y se invierte VX
;-----------------------------------------------------------------------------
    MOVE_BALL_HORIZONTALLY PROC NEAR
        MOV AX,BALL_X                    ;recuerda la posición anterior
        MOV BALL_OLD_X,AX                ;BALL_OLD_X = AX
        MOV AX,BALL_VELOCITY_X           ;BALL_X = BALL_X + VX
        ADD BALL_X,AX                    ;BALL_X = BALL_X + AX

        CMP BALL_X,FIELD_LEFT            ;¿pared izquierda?
        JGE MBH_RIGHT_WALL               ;si es mayor o igual (con signo), salta a MBH_RIGHT_WALL
        MOV BALL_X,FIELD_LEFT            ;se queda dentro del campo
        JMP MBH_WALL_BOUNCE              ;salta a MBH_WALL_BOUNCE
    MBH_RIGHT_WALL:
        CMP BALL_X,FIELD_RIGHT-BALL_SIZE ;¿pared derecha?
        JLE MBH_BRICKS                   ;si es menor o igual (con signo), salta a MBH_BRICKS
        MOV BALL_X,FIELD_RIGHT-BALL_SIZE ;se queda dentro del campo
    MBH_WALL_BOUNCE:
        NEG BALL_VELOCITY_X              ;invierte la velocidad horizontal
        MOV AX,SND_WALL                  ;sonido de la pared
        MOV CL,2                         ;CL = 2
        CALL PLAY_SOUND                  ;empieza el pitido
        RET                              ;regresa a quien la llamó

    MBH_BRICKS:
        CALL SET_HIT_FROM_BALL           ;prueba la pelota contra los ladrillos
        CALL CHECK_BRICK_COLLISION       ;CF = 1 -> se golpeó un ladrillo
        JNC MBH_DONE                     ;si no hay acarreo, salta a MBH_DONE
        MOV AX,BALL_OLD_X                ;vuelve a la posición libre
        MOV BALL_X,AX                    ;BALL_X = AX
        NEG BALL_VELOCITY_X              ;y rebota hacia el lado
    MBH_DONE:
        RET                              ;regresa a quien la llamó
    MOVE_BALL_HORIZONTALLY ENDP

;-----------------------------------------------------------------------------
; MOVE_BALL_VERTICALLY - movimiento en Y: pared de arriba, fondo (pelota
;   perdida), paleta y ladrillos
;-----------------------------------------------------------------------------
    MOVE_BALL_VERTICALLY PROC NEAR
        MOV AX,BALL_Y                    ;recuerda la posición anterior
        MOV BALL_OLD_Y,AX                ;BALL_OLD_Y = AX
        MOV AX,BALL_VELOCITY_Y           ;BALL_Y = BALL_Y + VY
        ADD BALL_Y,AX                    ;BALL_Y = BALL_Y + AX

        CMP BALL_Y,FIELD_TOP             ;¿pared de arriba?
        JGE MBV_BOTTOM                   ;si es mayor o igual (con signo), salta a MBV_BOTTOM
        MOV BALL_Y,FIELD_TOP             ;se queda dentro del campo
        NEG BALL_VELOCITY_Y              ;y baja
        MOV AX,SND_WALL                  ;sonido de la pared
        MOV CL,2                         ;CL = 2
        CALL PLAY_SOUND                  ;empieza el pitido
        RET                              ;regresa a quien la llamó

    MBV_BOTTOM:                          ;¿pasó el fondo de la pantalla?
        CMP BALL_Y,FIELD_BOTTOM-BALL_SIZE ;compara BALL_Y con FIELD_BOTTOM-BALL_SIZE
        JLE MBV_PADDLE                   ;si es menor o igual (con signo), salta a MBV_PADDLE
        MOV BALL_LOST,1                  ;esta pelota se perdió
        RET                              ;regresa a quien la llamó

    MBV_PADDLE:
        CALL CHECK_PADDLE_COLLISION      ;CF = 1 -> rebotó en la paleta
        JC MBV_DONE                      ;si hay acarreo, salta a MBV_DONE
        CALL SET_HIT_FROM_BALL           ;prueba la pelota contra los ladrillos
        CALL CHECK_BRICK_COLLISION       ;CF = 1 -> se golpeó un ladrillo
        JNC MBV_DONE                     ;si no hay acarreo, salta a MBV_DONE
        MOV AX,BALL_OLD_Y                ;vuelve a la posición libre
        MOV BALL_Y,AX                    ;BALL_Y = AX
        NEG BALL_VELOCITY_Y              ;y rebota verticalmente
    MBV_DONE:
        RET                              ;regresa a quien la llamó
    MOVE_BALL_VERTICALLY ENDP

;-----------------------------------------------------------------------------
; CHECK_PADDLE_COLLISION - hace rebotar en la paleta a la pelota que cae
;   SALIDA: CF = 1 si la pelota rebotó
;-----------------------------------------------------------------------------
    CHECK_PADDLE_COLLISION PROC NEAR     ;SALIDA: CF = 1 si la pelota rebotó
        CMP BALL_VELOCITY_Y,0            ;solo una pelota que cae la puede tocar
        JLE CPC_NO_HIT                   ;si es menor o igual (con signo), salta a CPC_NO_HIT

        ; maxx1 > minx2 && minx1 < maxx2 && maxy1 > miny2 && miny1 < maxy2
        MOV AX,BALL_Y                    ;parte de abajo de la pelota
        ADD AX,BALL_SIZE                 ;AX = AX + BALL_SIZE
        CMP AX,PADDLE_Y                  ;compara AX con PADDLE_Y
        JLE CPC_NO_HIT                   ;pelota encima de la paleta
        CMP BALL_Y,PADDLE_Y+PADDLE_HEIGHT ;compara BALL_Y con PADDLE_Y+PADDLE_HEIGHT
        JGE CPC_NO_HIT                   ;pelota debajo de la paleta
        MOV AX,BALL_X                    ;lado derecho de la pelota
        ADD AX,BALL_SIZE                 ;AX = AX + BALL_SIZE
        CMP AX,PADDLE_X                  ;compara AX con PADDLE_X
        JLE CPC_NO_HIT                   ;pelota a la izquierda de la paleta
        MOV AX,PADDLE_X                  ;lado derecho de la paleta
        ADD AX,PADDLE_WIDTH              ;AX = AX + PADDLE_WIDTH
        CMP BALL_X,AX                    ;compara BALL_X con AX
        JGE CPC_NO_HIT                   ;pelota a la derecha de la paleta

        MOV BALL_Y,PADDLE_Y-BALL_SIZE    ;pone la pelota encima de la paleta
        MOV AX,BALL_SPEED                ;la manda hacia arriba
        NEG AX                           ;AX = -AX
        MOV BALL_VELOCITY_Y,AX           ;BALL_VELOCITY_Y = AX
        CALL SET_BOUNCE_ANGLE            ;el punto del golpe decide el ángulo

        MOV AX,SND_PADDLE                ;sonido de la paleta
        MOV CL,2                         ;CL = 2
        CALL PLAY_SOUND                  ;empieza el pitido
        STC                              ;CF = 1: rebotó
        RET                              ;regresa a quien la llamó
    CPC_NO_HIT:
        CLC                              ;CF = 0: no rebotó
        RET                              ;regresa a quien la llamó
    CHECK_PADDLE_COLLISION ENDP

;-----------------------------------------------------------------------------
; SET_BOUNCE_ANGLE - la paleta tiene 6 zonas; la zona donde pega la pelota
;   da su nueva velocidad horizontal: -3 -2 -1 | 1 2 3 (bordes = ángulos cerrados)
;-----------------------------------------------------------------------------
    SET_BOUNCE_ANGLE PROC NEAR           ;VX según la zona de la paleta golpeada
        MOV AX,BALL_X                    ;AX = BALL_X
        ADD AX,BALL_HALF                 ;AX = centro de la pelota
        SUB AX,PADDLE_X                  ;AX = distancia al extremo izquierdo
        JNS SBA_NOT_NEGATIVE             ;si no es negativo, salta a SBA_NOT_NEGATIVE
        XOR AX,AX                        ;limita a 0
    SBA_NOT_NEGATIVE:
        CMP AX,PADDLE_WIDTH              ;¿pasó el extremo derecho?
        JB SBA_IN_RANGE                  ;si es menor, salta a SBA_IN_RANGE
        MOV AX,PADDLE_WIDTH              ;limita a ancho - 1
        DEC AX                           ;AX = AX - 1
    SBA_IN_RANGE:
        MOV BX,ZONE_COUNT                ;6 zonas
        MUL BX                           ;DX:AX = distancia * 6
        DIV PADDLE_WIDTH                 ;AX = zona 0..5 (sirve para ambos anchos)
        MOV BX,AX                        ;BX = zona
        MOV AL,PADDLE_ZONE_VX[BX]        ;-3 -2 -1 | 1 2 3
        CBW                              ;extiende el signo de AL a AX
        MOV BALL_VELOCITY_X,AX           ;nueva velocidad horizontal
        RET                              ;regresa a quien la llamó
    SET_BOUNCE_ANGLE ENDP

;-----------------------------------------------------------------------------
; LOSE_LIVES - cayó la última pelota, o un peligro tocó la paleta: AL vidas
;   menos. Con 0 vidas termina la partida; si no, se acaban los poderes y la
;   pelota vuelve a esperar sobre la paleta.
;   ENTRADA: AL = vidas a perder (1, o 2 por la serpiente)
;-----------------------------------------------------------------------------
    LOSE_LIVES PROC NEAR                 ;ENTRADA: AL = vidas a perder
        CALL SPEAKER_OFF                 ;silencio
        SUB LIVES,AL                     ;vidas menos
        JNC LL_SHOW                      ;(CF = 1 -> quedó bajo 0)
        MOV LIVES,0                      ;no quedan vidas
    LL_SHOW:
        MOV HUD_DIRTY,1                  ;muestra las vidas (y el mensaje)
        CALL DRAW_UI                     ;ahora mismo, antes de la melodía
        MOV SI,OFFSET MELODY_LOSE_LIFE   ;melodía triste (el juego espera)
        CALL PLAY_MELODY                 ;toca la melodía

        CMP LIVES,0                      ;¿quedan vidas?
        JNE LL_CONTINUE                  ;si no son iguales, salta a LL_CONTINUE
        CALL UPDATE_HIGH_SCORE           ;no quedan vidas: fin del juego
        MOV GAME_ACTIVE,0                ;el bucle principal muestra GAME OVER
        RET                              ;regresa a quien la llamó

    LL_CONTINUE:
        CALL CLEAR_POWER_UPS             ;los poderes se acaban con la vida
        MOV AX,PADDLE_NORMAL_W           ;paleta normal otra vez
        CALL SET_PADDLE_WIDTH            ;llama a SET_PADDLE_WIDTH
        MOV HAZARD_TIMER,0               ;los peligros vuelven a esperar
        CALL LEVEL_INDEX                 ;vuelve a la velocidad del nivel
        MOV AL,LEVEL_SPEEDS[BX]          ;(se acaba el efecto de la paloma)
        XOR AH,AH                        ;AH = 0
        MOV BALL_SPEED,AX                ;BALL_SPEED = AX
        CALL RESET_BALL_ON_PADDLE        ;pelota nueva sobre la paleta
        RET                              ;regresa a quien la llamó
    LOSE_LIVES ENDP

;-----------------------------------------------------------------------------
; SPLIT_BALLS - multibola: cada lugar libre recibe una pelota nueva en la
;   posición de una pelota en juego, una hacia arriba-izquierda y otra hacia arriba-derecha
;-----------------------------------------------------------------------------
    SPLIT_BALLS PROC NEAR                ;multibola: hasta 3 pelotas
        XOR BX,BX                        ;busca una pelota en juego (la de origen)
    SPB_FIND_SOURCE:
        CMP BALLS_ON[BX],0               ;¿esta está en juego?
        JNE SPB_SOURCE_FOUND             ;si no son iguales, salta a SPB_SOURCE_FOUND
        ADD BX,2                         ;prueba la siguiente
        CMP BX,MAX_BALLS*2               ;compara BX con MAX_BALLS*2
        JB SPB_FIND_SOURCE               ;si es menor, salta a SPB_FIND_SOURCE
        RET                              ;ninguna pelota en juego (no debería pasar)
    SPB_SOURCE_FOUND:
        MOV SI,BX                        ;SI = pelota de origen
        MOV DX,-3                        ;la primera pelota nueva va a la izquierda
        XOR BX,BX                        ;busca lugares libres
    SPB_NEXT_SLOT:
        CMP BALLS_ON[BX],0               ;¿este lugar está libre?
        JNE SPB_SKIP                     ;si no son iguales, salta a SPB_SKIP
        MOV BALLS_ON[BX],1               ;una pelota nueva en el mismo lugar
        MOV AX,BALLS_X[SI]               ;AX = BALLS_X[SI]
        MOV BALLS_X[BX],AX               ;BALLS_X[BX] = AX
        MOV AX,BALLS_Y[SI]               ;AX = BALLS_Y[SI]
        MOV BALLS_Y[BX],AX               ;BALLS_Y[BX] = AX
        MOV BALLS_VX[BX],DX              ;velocidad horizontal -3 o +3
        MOV AX,BALL_SPEED                ;subiendo
        NEG AX                           ;AX = -AX
        MOV BALLS_VY[BX],AX              ;BALLS_VY[BX] = AX
        NEG DX                           ;la siguiente va a la derecha
    SPB_SKIP:
        ADD BX,2                         ;siguiente lugar
        CMP BX,MAX_BALLS*2               ;compara BX con MAX_BALLS*2
        JB SPB_NEXT_SLOT                 ;si es menor, salta a SPB_NEXT_SLOT
        RET                              ;regresa a quien la llamó
    SPLIT_BALLS ENDP

;-----------------------------------------------------------------------------
; SLOW_DOWN_BALLS - paloma: la velocidad vertical de cada pelota baja en 1
;   (nunca menos de MIN_SPEED)
;-----------------------------------------------------------------------------
    SLOW_DOWN_BALLS PROC NEAR            ;paloma: un paso más lenta
        CMP BALL_SPEED,MIN_SPEED         ;¿ya está en el mínimo?
        JBE SDB_DONE                     ;si es menor o igual, salta a SDB_DONE
        DEC BALL_SPEED                   ;un paso más lenta
        XOR BX,BX                        ;para las 3 pelotas:
    SDB_NEXT_BALL:
        MOV AX,BALL_SPEED                ;mantiene la dirección, velocidad nueva
        CMP BALLS_VY[BX],0               ;¿bajando?
        JG SDB_SET                       ;si es mayor (con signo), salta a SDB_SET
        NEG AX                           ;subiendo: velocidad negativa
    SDB_SET:
        MOV BALLS_VY[BX],AX              ;BALLS_VY[BX] = AX
        ADD BX,2                         ;siguiente pelota
        CMP BX,MAX_BALLS*2               ;compara BX con MAX_BALLS*2
        JB SDB_NEXT_BALL                 ;si es menor, salta a SDB_NEXT_BALL
    SDB_DONE:
        RET                              ;regresa a quien la llamó
    SLOW_DOWN_BALLS ENDP

;=============================================================================
;  LADRILLOS
;  Los ladrillos forman una cuadrícula de 13 x 14 celdas. Una celda mide BRICK_STEP_X x
;  BRICK_STEP_Y píxeles, así la celda de un punto se encuentra con dos divisiones:
;      columna = (x - BRICKS_X) / 24        fila = (y - BRICKS_Y) / 7
;=============================================================================

;-----------------------------------------------------------------------------
; CHECK_BRICK_COLLISION - ¿el rectángulo HIT_X, HIT_Y, HIT_W, HIT_H
;   toca un ladrillo? Solo se prueban las celdas debajo (como máximo 2 x 2).
;   SALIDA: CF = 1 si se golpeó un ladrillo (DAMAGE_BRICK ya fue llamada)
;-----------------------------------------------------------------------------
    CHECK_BRICK_COLLISION PROC NEAR      ;ENTRADA: HIT_X, HIT_Y, HIT_W, HIT_H
        MOV AX,HIT_Y                     ;SALIDA: CF = 1 si se golpeó un ladrillo
        CMP AX,BRICKS_BOTTOM             ;¿el rectángulo está en la zona de ladrillos?
        JGE CBC_NONE                     ;debajo de ella
        ADD AX,HIT_H                     ;AX = AX + HIT_H
        CMP AX,BRICKS_Y                  ;compara AX con BRICKS_Y
        JG CBC_IN_AREA                   ;(no encima)
    CBC_NONE:
        CLC                              ;CF = 0: ningún ladrillo
        RET                              ;regresa a quien la llamó

    CBC_IN_AREA:                         ;filas y columnas que toca:
        MOV AX,HIT_Y                     ;primera fila = (y - BRICKS_Y) / 7
        SUB AX,BRICKS_Y                  ;AX = AX - BRICKS_Y
        JNS CBC_FIRST_ROW                ;si no es negativo, salta a CBC_FIRST_ROW
        XOR AX,AX                        ;(encima de la primera fila -> fila 0)
    CBC_FIRST_ROW:
        MOV CL,BRICK_STEP_Y              ;divide entre 7
        DIV CL                           ;AL = fila
        XOR AH,AH                        ;AX = fila
        MOV CBC_ROW,AX                   ;CBC_ROW = AX
        MOV AX,HIT_Y                     ;última fila = (y + h - 1 - BRICKS_Y) / 7
        ADD AX,HIT_H                     ;AX = AX + HIT_H
        DEC AX                           ;AX = AX - 1
        SUB AX,BRICKS_Y                  ;AX = AX - BRICKS_Y
        DIV CL                           ;AL = fila
        XOR AH,AH                        ;AH = 0
        CMP AX,BRICK_ROWS-1              ;no más allá de la última fila
        JBE CBC_LAST_ROW                 ;si es menor o igual, salta a CBC_LAST_ROW
        MOV AX,BRICK_ROWS-1              ;AX = BRICK_ROWS-1
    CBC_LAST_ROW:
        MOV CBC_ROW_END,AX               ;CBC_ROW_END = AX

        MOV AX,HIT_X                     ;primera columna = (x - BRICKS_X) / 24
        SUB AX,BRICKS_X                  ;AX = AX - BRICKS_X
        MOV CL,BRICK_STEP_X              ;divide entre 24
        DIV CL                           ;AL = columna
        XOR AH,AH                        ;AH = 0
        MOV CBC_COL_START,AX             ;CBC_COL_START = AX
        MOV AX,HIT_X                     ;última columna
        ADD AX,HIT_W                     ;AX = AX + HIT_W
        DEC AX                           ;AX = AX - 1
        SUB AX,BRICKS_X                  ;AX = AX - BRICKS_X
        DIV CL                           ;AL = columna
        XOR AH,AH                        ;AH = 0
        CMP AX,BRICK_COLS-1              ;no más allá de la última columna
        JBE CBC_LAST_COL                 ;si es menor o igual, salta a CBC_LAST_COL
        MOV AX,BRICK_COLS-1              ;AX = BRICK_COLS-1
    CBC_LAST_COL:
        MOV CBC_COL_END,AX               ;CBC_COL_END = AX

    CBC_NEXT_ROW:                        ;prueba esas celdas (2 x 2 como máximo)
        MOV AX,CBC_COL_START             ;primera columna de la fila
        MOV CBC_COL,AX                   ;CBC_COL = AX
    CBC_NEXT_COL:
        CALL CHECK_CELL                  ;¿se golpeó el ladrillo de esta celda?
        JC CBC_HIT                       ;sí -> listo (CF = 1)
        INC CBC_COL                      ;siguiente columna
        MOV AX,CBC_COL                   ;AX = CBC_COL
        CMP AX,CBC_COL_END               ;compara AX con CBC_COL_END
        JBE CBC_NEXT_COL                 ;si es menor o igual, salta a CBC_NEXT_COL
        INC CBC_ROW                      ;siguiente fila
        MOV AX,CBC_ROW                   ;AX = CBC_ROW
        CMP AX,CBC_ROW_END               ;compara AX con CBC_ROW_END
        JBE CBC_NEXT_ROW                 ;si es menor o igual, salta a CBC_NEXT_ROW
        CLC                              ;no se golpeó ningún ladrillo
    CBC_HIT:
        RET                              ;regresa a quien la llamó
    CHECK_BRICK_COLLISION ENDP

;-----------------------------------------------------------------------------
; CHECK_CELL - prueba el ladrillo de la celda (CBC_ROW, CBC_COL) contra el
;   rectángulo HIT, con la misma prueba de rectángulos de las paletas del Pong
;   SALIDA: CF = 1 si fue golpeado (y dañado)
;-----------------------------------------------------------------------------
    CHECK_CELL PROC NEAR                 ;celda (CBC_ROW, CBC_COL)
        MOV AX,CBC_ROW                   ;SALIDA: CF = 1 si su ladrillo fue golpeado
        MOV CL,BRICK_COLS                ;13 ladrillos por fila
        MUL CL                           ;AX = fila * 13
        ADD AX,CBC_COL                   ;AX = AX + CBC_COL
        MOV BX,AX                        ;BX = fila * 13 + columna
        CMP BRICK_HITS[BX],0             ;ahí no hay ladrillo
        JE CC_NO_HIT                     ;si son iguales, salta a CC_NO_HIT
        CALL BRICK_POSITION              ;x, y de este ladrillo

        ; maxx1 > minx2 && minx1 < maxx2 && maxy1 > miny2 && miny1 < maxy2
        MOV AX,HIT_X                     ;lado derecho del rectángulo
        ADD AX,HIT_W                     ;AX = AX + HIT_W
        CMP AX,BRICK_X_POS               ;compara AX con BRICK_X_POS
        JLE CC_NO_HIT                    ;a la izquierda del ladrillo
        MOV AX,BRICK_X_POS               ;lado derecho del ladrillo
        ADD AX,BRICK_WIDTH               ;AX = AX + BRICK_WIDTH
        CMP HIT_X,AX                     ;compara HIT_X con AX
        JGE CC_NO_HIT                    ;a la derecha del ladrillo
        MOV AX,HIT_Y                     ;parte de abajo del rectángulo
        ADD AX,HIT_H                     ;AX = AX + HIT_H
        CMP AX,BRICK_Y_POS               ;compara AX con BRICK_Y_POS
        JLE CC_NO_HIT                    ;encima del ladrillo
        MOV AX,BRICK_Y_POS               ;parte de abajo del ladrillo
        ADD AX,BRICK_HEIGHT              ;AX = AX + BRICK_HEIGHT
        CMP HIT_Y,AX                     ;compara HIT_Y con AX
        JGE CC_NO_HIT                    ;debajo del ladrillo (en la separación)

        CALL DAMAGE_BRICK                ;lo toca: un golpe al ladrillo
        STC                              ;CF = 1: golpe
        RET                              ;regresa a quien la llamó
    CC_NO_HIT:
        CLC                              ;CF = 0: sin golpe
        RET                              ;regresa a quien la llamó
    CHECK_CELL ENDP

;-----------------------------------------------------------------------------
; BRICK_POSITION - posición en pantalla de un ladrillo
;   ENTRADA: BX = número de ladrillo (fila * 13 + columna)
;   SALIDA: BRICK_X_POS, BRICK_Y_POS, BRICK_ROW
;-----------------------------------------------------------------------------
    BRICK_POSITION PROC NEAR             ;ENTRADA: BX = número
        PUSH AX                          ;SALIDA: BRICK_X_POS, BRICK_Y_POS, BRICK_ROW
        PUSH CX                          ;guarda CX
        PUSH DX                          ;guarda DX
        MOV AX,BX                        ;AX = BX
        MOV CL,BRICK_COLS                ;CL = BRICK_COLS
        DIV CL                           ;AL = fila, AH = columna
        MOV CL,AH                        ;CL = columna
        XOR AH,AH                        ;AX = fila
        MOV BRICK_ROW,AX                 ;BRICK_ROW = AX
        MOV DL,BRICK_STEP_Y              ;DL = BRICK_STEP_Y
        MUL DL                           ;AX = fila * 7
        ADD AX,BRICKS_Y                  ;+ y de la primera fila
        MOV BRICK_Y_POS,AX               ;BRICK_Y_POS = AX
        MOV AL,CL                        ;AL = columna
        MOV DL,BRICK_STEP_X              ;DL = BRICK_STEP_X
        MUL DL                           ;AX = columna * 24
        ADD AX,BRICKS_X                  ;+ x de la primera columna
        MOV BRICK_X_POS,AX               ;BRICK_X_POS = AX
        POP DX                           ;restaura DX
        POP CX                           ;restaura CX
        POP AX                           ;restaura AX
        RET                              ;regresa a quien la llamó
    BRICK_POSITION ENDP

;-----------------------------------------------------------------------------
; DAMAGE_BRICK - un golpe a un ladrillo
;   torre: solo un "clinc" | sigue en pie: grietas | destruido: se borra,
;   puntos, sonido y quizás un objeto. Romper la frente de Goliat termina el nivel 5.
;   ENTRADA: BX = número de ladrillo (BRICK_POSITION ya fue llamada)
;-----------------------------------------------------------------------------
    DAMAGE_BRICK PROC NEAR               ;ENTRADA: BX = número (posición ya calculada)
        CMP BRICK_HITS[BX],INDESTRUCTIBLE ;¿una torre?
        JNE DB_BREAKABLE                 ;si no son iguales, salta a DB_BREAKABLE
        MOV AX,SND_CLINK                 ;torre: solo un "clinc"
        MOV CL,2                         ;CL = 2
        CALL PLAY_SOUND                  ;empieza el pitido
        RET                              ;regresa a quien la llamó

    DB_BREAKABLE:
        CMP BRICK_KIND[BX],'H'           ;golpear a Goliat lo calma
        JNE DB_HIT                       ;si no son iguales, salta a DB_HIT
        MOV HAZARD_TIMER,0               ;(vuelve a esperar antes de una lanza)
    DB_HIT:
        DEC BRICK_HITS[BX]               ;un golpe menos para romperlo
        JZ DB_DESTROYED                  ;0 -> se rompe
        ADD SCORE,10                     ;sigue en pie: muestra las grietas
        MOV HUD_DIRTY,1                  ;HUD_DIRTY = 1
        CALL DRAW_BRICK                  ;lo redibuja con una grieta más
        MOV AX,SND_CRACK                 ;sonido de grieta
        MOV CL,2                         ;CL = 2
        CALL PLAY_SOUND                  ;empieza el pitido
        RET                              ;regresa a quien la llamó

    DB_DESTROYED:
        DEC BRICKS_LEFT                  ;un ladrillo menos
        MOV CX,BRICK_X_POS               ;lo borra de la pantalla
        MOV DX,BRICK_Y_POS               ;DX = BRICK_Y_POS
        MOV SI,BRICK_WIDTH               ;SI = BRICK_WIDTH
        MOV DI,BRICK_HEIGHT              ;DI = BRICK_HEIGHT
        MOV AL,COLOR_BLACK               ;AL = COLOR_BLACK
        CALL FILL_RECT                   ;rellena el rectángulo

        MOV AL,BRICK_KIND[BX]            ;puntos: 20 por cada golpe que necesitaba
        CALL FIND_KIND                   ;busca el tipo de ladrillo
        MOV AL,KIND_HITS                 ;AL = KIND_HITS
        MOV AH,20                        ;AH = 20
        MUL AH                           ;AX = golpes * 20
        CMP BRICK_KIND[BX],'H'           ;¿la frente de Goliat?
        JNE DB_ADD_POINTS                ;si no son iguales, salta a DB_ADD_POINTS
        MOV BRICKS_LEFT,0                ;frente destruida: ¡Goliat cae!
        MOV AX,WEAK_POINTS               ;y 1000 puntos
    DB_ADD_POINTS:
        ADD SCORE,AX                     ;SCORE = SCORE + AX
        MOV HUD_DIRTY,1                  ;HUD_DIRTY = 1

        MOV AX,BRICK_ROW                 ;las filas más altas suenan más agudo:
        MOV CL,50                        ;divisor = 663 + fila * 50
        MUL CL                           ;AX = AL * CL
        ADD AX,663                       ;AX = AX + 663
        MOV CL,2                         ;durante 2 cuadros
        CALL PLAY_SOUND                  ;empieza el pitido

        CALL TRY_SPAWN_ITEM              ;quizás suelta un poder aquí
        RET                              ;regresa a quien la llamó
    DAMAGE_BRICK ENDP

;-----------------------------------------------------------------------------
; DRAW_BRICK - dibuja un ladrillo con su estilo y sus grietas
;   ENTRADA: BX = número de ladrillo
;-----------------------------------------------------------------------------
    DRAW_BRICK PROC NEAR                 ;ENTRADA: BX = número
        PUSH BX                          ;guarda BX
        CALL BRICK_POSITION              ;dónde está
        MOV AL,BRICK_KIND[BX]            ;de qué tipo es
        CALL FIND_KIND                   ;busca el tipo de ladrillo
        MOV CX,BRICK_X_POS               ;rectángulo del ladrillo
        MOV DX,BRICK_Y_POS               ;DX = BRICK_Y_POS
        MOV SI,BRICK_WIDTH               ;SI = BRICK_WIDTH
        MOV DI,BRICK_HEIGHT              ;DI = BRICK_HEIGHT

        MOV AL,KIND_BASE                 ;1) el ladrillo entero
        CMP KIND_STYLE,STYLE_STONE       ;compara KIND_STYLE con STYLE_STONE
        JNE DBK_FILL                     ;si no son iguales, salta a DBK_FILL
        MOV AL,KIND_DETAIL               ;piedra: primero el color del borde
    DBK_FILL:
        CMP KIND_STYLE,STYLE_WEAK        ;¿la frente de Goliat?
        JNE DBK_FILL_NOW                 ;si no son iguales, salta a DBK_FILL_NOW
        CMP WEAK_PHASE,0                 ;frente: los colores se cambian para parpadear
        JE DBK_FILL_NOW                  ;si son iguales, salta a DBK_FILL_NOW
        MOV AL,KIND_DETAIL               ;AL = KIND_DETAIL
    DBK_FILL_NOW:
        CALL FILL_RECT                   ;rellena el rectángulo

        CALL DRAW_BRICK_DETAIL           ;2) tablones, piedra, sombra, joya
        POP BX                           ;restaura BX
        CALL DRAW_CRACKS                 ;3) grietas si fue golpeado
        RET                              ;regresa a quien la llamó
    DRAW_BRICK ENDP

;-----------------------------------------------------------------------------
; DRAW_BRICK_DETAIL - los detalles de cada estilo (sobre el ladrillo relleno)
;   ENTRADA: CX, DX = posición del ladrillo; FIND_KIND ya fue llamada
;-----------------------------------------------------------------------------
    DRAW_BRICK_DETAIL PROC NEAR          ;ENTRADA: CX,DX = posición, tipo cargado
        CMP KIND_STYLE,STYLE_PLANK       ;¿madera?
        JNE DBD_STONE                    ;si no son iguales, salta a DBD_STONE
        MOV AL,KIND_DETAIL               ;madera: una línea entre dos tablones
        ADD DX,3                         ;en la mitad del ladrillo
        MOV DI,1                         ;1 píxel de alto
        CALL FILL_RECT                   ;rellena el rectángulo
        SUB DX,3                         ;DX = DX - 3
        ADD CX,11                        ;y una unión
        MOV SI,1                         ;1 píxel de ancho
        MOV DI,3                         ;en el tablón de arriba
        CALL FILL_RECT                   ;rellena el rectángulo
        RET                              ;regresa a quien la llamó
    DBD_STONE:
        CMP KIND_STYLE,STYLE_STONE       ;¿piedra?
        JNE DBD_BEVEL                    ;si no son iguales, salta a DBD_BEVEL
        MOV AL,KIND_BASE                 ;piedra: el centro sobre el borde
        INC CX                           ;1 píxel hacia adentro
        INC DX                           ;DX = DX + 1
        MOV SI,BRICK_WIDTH-2             ;SI = BRICK_WIDTH-2
        MOV DI,BRICK_HEIGHT-2            ;DI = BRICK_HEIGHT-2
        CALL FILL_RECT                   ;rellena el rectángulo
        RET                              ;regresa a quien la llamó
    DBD_BEVEL:
        CMP KIND_STYLE,STYLE_BEVEL       ;¿torre?
        JNE DBD_WEAK                     ;si no son iguales, salta a DBD_WEAK
        MOV AL,KIND_DETAIL               ;torre: sombra abajo
        ADD DX,BRICK_HEIGHT-1            ;última línea del ladrillo
        MOV DI,1                         ;DI = 1
        CALL FILL_RECT                   ;rellena el rectángulo
        SUB DX,BRICK_HEIGHT-1            ;y a la derecha
        ADD CX,BRICK_WIDTH-1             ;última columna del ladrillo
        MOV SI,1                         ;SI = 1
        MOV DI,BRICK_HEIGHT              ;DI = BRICK_HEIGHT
        CALL FILL_RECT                   ;rellena el rectángulo
        RET                              ;regresa a quien la llamó
    DBD_WEAK:
        CMP KIND_STYLE,STYLE_WEAK        ;¿frente?
        JNE DBD_DONE                     ;si no son iguales, salta a DBD_DONE
        MOV AL,KIND_DETAIL               ;frente: una joya en el centro
        CMP WEAK_PHASE,0                 ;(el otro color cuando parpadea)
        JE DBD_JEWEL                     ;si son iguales, salta a DBD_JEWEL
        MOV AL,KIND_BASE                 ;AL = KIND_BASE
    DBD_JEWEL:
        ADD CX,9                         ;joya de 5 x 4 en el medio
        INC DX                           ;DX = DX + 1
        MOV SI,5                         ;SI = 5
        MOV DI,4                         ;DI = 4
        CALL FILL_RECT                   ;rellena el rectángulo
    DBD_DONE:
        RET                              ;regresa a quien la llamó
    DRAW_BRICK_DETAIL ENDP

;-----------------------------------------------------------------------------
; DRAW_CRACKS - un zigzag negro pequeño por cada golpe que recibió el ladrillo
;   ENTRADA: BX = número de ladrillo (BRICK_POSITION ya fue llamada)
;-----------------------------------------------------------------------------
    DRAW_CRACKS PROC NEAR                ;ENTRADA: BX = número (posición ya calculada)
        MOV AL,BRICK_KIND[BX]            ;grietas = golpes que necesita - golpes que faltan
        CALL FIND_KIND                   ;busca el tipo de ladrillo
        MOV AL,KIND_HITS                 ;AL = KIND_HITS
        SUB AL,BRICK_HITS[BX]            ;AL = AL - BRICK_HITS[BX]
        JZ DCR_DONE                      ;nunca golpeado (o irrompible)
        XOR AH,AH                        ;AH = 0
        MOV BP,AX                        ;BP = número de grietas
        MOV CX,BRICK_X_POS               ;empieza a la izquierda del ladrillo
        MOV DX,BRICK_Y_POS               ;DX = BRICK_Y_POS
        MOV SI,1                         ;rectángulos de 1 x 1 = píxeles
        MOV DI,1                         ;DI = 1
        MOV AL,COLOR_BLACK               ;AL = COLOR_BLACK
    DCR_NEXT:
        ADD CX,4                         ;una grieta en zigzag cada 5 píxeles
        INC DX                           ;DX = DX + 1
        CALL FILL_RECT                   ;píxel en (x, y+1)
        INC CX                           ;CX = CX + 1
        INC DX                           ;DX = DX + 1
        CALL FILL_RECT                   ;píxel en (x+1, y+2)
        DEC CX                           ;CX = CX - 1
        INC DX                           ;DX = DX + 1
        CALL FILL_RECT                   ;píxel en (x, y+3)
        INC CX                           ;CX = CX + 1
        INC DX                           ;DX = DX + 1
        CALL FILL_RECT                   ;píxel en (x+1, y+4)
        SUB DX,4                         ;vuelve a la parte de arriba del ladrillo
        DEC BP                           ;siguiente grieta
        JNZ DCR_NEXT                     ;si no es cero, salta a DCR_NEXT
    DCR_DONE:
        RET                              ;regresa a quien la llamó
    DRAW_CRACKS ENDP

;-----------------------------------------------------------------------------
; DRAW_ALL_BRICKS - dibuja el nivel desde la fila de abajo hasta la de arriba,
;   con una pausa corta y una nota más aguda por fila (el muro "crece")
;-----------------------------------------------------------------------------
    DRAW_ALL_BRICKS PROC NEAR            ;arma el nivel desde la fila de abajo
        MOV BP,BRICK_ROWS-1              ;BP = fila (13 -> 0)
    DAB_NEXT_ROW:
        MOV AX,BP                        ;cada fila nueva suena más aguda:
        MOV CL,50                        ;divisor = 663 + fila * 50
        MUL CL                           ;AX = AL * CL
        ADD AX,663                       ;AX = AX + 663
        CALL START_TONE                  ;empieza el tono
        MOV AX,BP                        ;BX = primer ladrillo de la fila
        MOV CL,BRICK_COLS                ;CL = BRICK_COLS
        MUL CL                           ;AX = fila * 13
        MOV BX,AX                        ;BX = AX
        MOV DI,BRICK_COLS                ;DI = ladrillos que faltan en esta fila
    DAB_NEXT_COL:
        CMP BRICK_HITS[BX],0             ;¿hay un ladrillo?
        JE DAB_SKIP                      ;si son iguales, salta a DAB_SKIP
        PUSH BP                          ;DRAW_BRICK cambia BP y DI
        PUSH DI                          ;guarda DI
        CALL DRAW_BRICK                  ;dibuja el ladrillo
        POP DI                           ;restaura DI
        POP BP                           ;restaura BP
    DAB_SKIP:
        INC BX                           ;siguiente ladrillo de la fila
        DEC DI                           ;DI = DI - 1
        JNZ DAB_NEXT_COL                 ;si no es cero, salta a DAB_NEXT_COL

        MOV CX,2                         ;pausa (2 tics) para que el jugador vea
        CALL DELAY_TICKS                 ;crecer el muro
        DEC BP                           ;la fila de arriba
        JNS DAB_NEXT_ROW                 ;hasta dibujar la fila 0
        CALL SPEAKER_OFF                 ;silencio
        RET                              ;regresa a quien la llamó
    DRAW_ALL_BRICKS ENDP

;-----------------------------------------------------------------------------
; CHECK_LEVEL_CLEARED - cuando no queda ningún ladrillo rompible: destello,
;   luego el nivel siguiente (con el telón) o la victoria después del nivel 5
;-----------------------------------------------------------------------------
    CHECK_LEVEL_CLEARED PROC NEAR        ;no quedan ladrillos -> nivel siguiente
        CMP GAME_ACTIVE,0                ;¿ya terminó la partida?
        JE LVL_DONE                      ;si son iguales, salta a LVL_DONE
        CMP BRICKS_LEFT,0                ;¿quedan ladrillos?
        JNE LVL_DONE                     ;si no son iguales, salta a LVL_DONE

        CALL STOP_MUSIC                  ;se acaba la música del nivel
        CALL FLASH_SCREEN                ;1) los colores destellan con una fanfarria
        CMP LEVEL,MAX_LEVEL              ;¿era el último nivel?
        JB LVL_NEXT                      ;si es menor, salta a LVL_NEXT
        MOV GAME_WON,1                   ;Goliat derrotado: el jugador gana
        CALL UPDATE_HIGH_SCORE           ;guarda el mejor puntaje
        MOV GAME_ACTIVE,0                ;el bucle principal muestra "YOU WIN!"
        RET                              ;regresa a quien la llamó
    LVL_NEXT:
        CALL CLOSE_CURTAIN               ;2) dos muros de ladrillos cierran la pantalla
        INC LEVEL                        ;nivel siguiente
        CALL INIT_LEVEL                  ;3) tarjeta del nivel  4) se arma el nivel nuevo
    LVL_DONE:
        RET                              ;regresa a quien la llamó
    CHECK_LEVEL_CLEARED ENDP

;=============================================================================
;  PODERES (OBJETOS, FLECHAS Y PELIGROS)
;=============================================================================

;-----------------------------------------------------------------------------
; TRY_SPAWN_ITEM - cuando se rompe un ladrillo, quizás empieza a caer un objeto
;   (1 de 4 en los niveles 1 y 2, 1 de 8 en los demás). El objeto es uno de
;   los 4 del nivel en LEVEL_ITEMS. Un objeto de vida (corona, pez, pan,
;   piedra) se cambia por el de LEVEL_FALLBACK cuando ya no se pueden dar vidas.
;-----------------------------------------------------------------------------
    TRY_SPAWN_ITEM PROC NEAR             ;después de destruir un ladrillo
        CMP ITEM_ACTIVE,0                ;solo un objeto a la vez
        JNE TSI_DONE                     ;si no son iguales, salta a TSI_DONE
        CALL LEVEL_INDEX                 ;BX = nivel - 1
        CALL RANDOM                      ;AH = byte al azar
        AND AH,LEVEL_DROP_MASK[BX]       ;1 de 4 o 1 de 8
        JNZ TSI_DONE                     ;esta vez no hay objeto

        CALL RANDOM                      ;¿cuál de los 4 objetos?
        MOV CL,AH                        ;CL = 0..3 (2 bits al azar)
        AND CL,03h                       ;CL = CL AND 03h
        XOR CH,CH                        ;CX = 0..3
        SHL BX,1                         ;BX = (nivel - 1) * 4
        SHL BX,1                         ;BX = BX * 2
        ADD BX,CX                        ;+ el elegido al azar
        MOV CL,LEVEL_ITEMS[BX]           ;CL = tipo del objeto
        CMP CL,ITEM_CROWN                ;¿da una vida? (tipos 8-11)
        JB TSI_PLACE                     ;no -> usarlo
        CMP LIFE_ITEMS_LEFT,0            ;¿todavía hay vidas disponibles aquí?
        JE TSI_FALLBACK                  ;si son iguales, salta a TSI_FALLBACK
        CMP LIVES,MAX_LIVES              ;¿hay lugar para una corona más?
        JB TSI_PLACE                     ;si es menor, salta a TSI_PLACE
    TSI_FALLBACK:
        CALL LEVEL_INDEX                 ;usa el otro objeto del nivel
        MOV CL,LEVEL_FALLBACK[BX]        ;CL = LEVEL_FALLBACK[BX]
    TSI_PLACE:
        MOV ITEM_TYPE,CL                 ;el objeto
        MOV AX,BRICK_X_POS               ;centrado bajo el ladrillo
        ADD AX,(BRICK_WIDTH-ITEM_W)/2    ;AX = AX + (BRICK_WIDTH-ITEM_W)/2
        MOV ITEM_X,AX                    ;ITEM_X = AX
        MOV AX,BRICK_Y_POS               ;AX = BRICK_Y_POS
        MOV ITEM_Y,AX                    ;ITEM_Y = AX
        MOV ITEM_ACTIVE,1                ;empieza a caer
    TSI_DONE:
        RET                              ;regresa a quien la llamó
    TRY_SPAWN_ITEM ENDP

;-----------------------------------------------------------------------------
; MOVE_ITEM - el objeto cae; si la paleta lo atrapa, se aplica
;-----------------------------------------------------------------------------
    MOVE_ITEM PROC NEAR                  ;el objeto cae; ¿lo atrapa la paleta?
        CMP ITEM_ACTIVE,0                ;no cae ningún objeto
        JE MI_DONE                       ;si son iguales, salta a MI_DONE
        ADD ITEM_Y,ITEM_SPEED            ;2 píxeles hacia abajo

        MOV AX,ITEM_Y                    ;la misma prueba de rectángulos que la pelota
        ADD AX,ITEM_H                    ;AX = AX + ITEM_H
        CMP AX,PADDLE_Y                  ;compara AX con PADDLE_Y
        JLE MI_CHECK_BOTTOM              ;encima de la paleta
        CMP ITEM_Y,PADDLE_Y+PADDLE_HEIGHT ;compara ITEM_Y con PADDLE_Y+PADDLE_HEIGHT
        JGE MI_CHECK_BOTTOM              ;debajo de la paleta
        MOV AX,ITEM_X                    ;AX = ITEM_X
        ADD AX,ITEM_W                    ;AX = AX + ITEM_W
        CMP AX,PADDLE_X                  ;compara AX con PADDLE_X
        JLE MI_CHECK_BOTTOM              ;a la izquierda de la paleta
        MOV AX,PADDLE_X                  ;AX = PADDLE_X
        ADD AX,PADDLE_WIDTH              ;AX = AX + PADDLE_WIDTH
        CMP ITEM_X,AX                    ;compara ITEM_X con AX
        JGE MI_CHECK_BOTTOM              ;a la derecha de la paleta
        MOV ITEM_ACTIVE,0                ;¡atrapado!
        CALL APPLY_ITEM                  ;usa el objeto
        RET                              ;regresa a quien la llamó

    MI_CHECK_BOTTOM:
        CMP ITEM_Y,FIELD_BOTTOM-ITEM_H   ;¿llegó al fondo de la pantalla?
        JLE MI_DONE                      ;si es menor o igual (con signo), salta a MI_DONE
        MOV ITEM_ACTIVE,0                ;se escapó: salió de la pantalla
    MI_DONE:
        RET                              ;regresa a quien la llamó
    MOVE_ITEM ENDP

;-----------------------------------------------------------------------------
; APPLY_ITEM - le da al jugador el objeto atrapado y muestra su nombre
;-----------------------------------------------------------------------------
    APPLY_ITEM PROC NEAR                 ;le da el poder al jugador
        ADD SCORE,ITEM_POINTS            ;50 puntos por cualquier objeto
        MOV AX,SND_ITEM                  ;pitido agudo
        MOV CL,4                         ;CL = 4
        CALL PLAY_SOUND                  ;empieza el pitido

        MOV BL,ITEM_TYPE                 ;su nombre en el marcador
        XOR BH,BH                        ;BH = 0
        DEC BX                           ;BX = (tipo - 1) * 2
        SHL BX,1                         ;BX = BX * 2
        MOV AX,ITEM_MESSAGES[BX]         ;AX -> texto de este objeto
        CALL SHOW_HUD_MESSAGE            ;mensaje en el marcador

        MOV AL,ITEM_TYPE                 ;¿qué hace?
        CMP AL,ITEM_CROWN                ;corona, pez, pan o piedra
        JAE AI_LIFE                      ;si es mayor o igual, salta a AI_LIFE
        CMP AL,ITEM_APPLE                ;manzana
        JE AI_WIDE                       ;si son iguales, salta a AI_WIDE
        CMP AL,ITEM_WOOD                 ;pedazo de madera
        JE AI_WIDE                       ;si son iguales, salta a AI_WIDE
        CMP AL,ITEM_DROP                 ;gota de agua
        JE AI_NARROW                     ;si son iguales, salta a AI_NARROW
        CMP AL,ITEM_GRAPES               ;uvas
        JE AI_POINTS                     ;si son iguales, salta a AI_POINTS
        CMP AL,ITEM_DOVE                 ;paloma
        JE AI_SLOW                       ;si son iguales, salta a AI_SLOW
        CMP AL,ITEM_TRUMPET              ;trompeta
        JE AI_TRUMPET                    ;si son iguales, salta a AI_TRUMPET
        CALL SPLIT_BALLS                 ;multibola: 3 pelotas
        RET                              ;regresa a quien la llamó
    AI_LIFE:
        DEC LIFE_ITEMS_LEFT              ;un objeto de vida menos en este nivel
        CMP LIVES,MAX_LIVES              ;vida extra (máximo 9)
        JAE AI_DONE                      ;si es mayor o igual, salta a AI_DONE
        INC LIVES                        ;LIVES = LIVES + 1
        RET                              ;regresa a quien la llamó
    AI_POINTS:
        ADD SCORE,GRAPES_POINTS          ;uvas: +100 puntos
        RET                              ;regresa a quien la llamó
    AI_SLOW:
        CALL SLOW_DOWN_BALLS             ;paloma: pelotas más lentas
        RET                              ;regresa a quien la llamó
    AI_TRUMPET:
        CALL SHAKE_WALLS                 ;trompeta: los muros tiemblan
        RET                              ;regresa a quien la llamó
    AI_WIDE:
        MOV AX,PADDLE_WIDE_W             ;manzana / madera: 64 píxeles
        JMP AI_SIZE                      ;salta a AI_SIZE
    AI_NARROW:
        MOV AX,PADDLE_NARROW_W           ;gota de agua: 24 píxeles
    AI_SIZE:
        MOV SIZE_TIMER,SIZE_DURATION     ;durante unos 15 segundos
        CALL SET_PADDLE_WIDTH            ;ancho nuevo, mismo centro
    AI_DONE:
        RET                              ;regresa a quien la llamó
    APPLY_ITEM ENDP

;-----------------------------------------------------------------------------
; SHAKE_WALLS - trompeta: los muros de Jericó tiemblan y cada ladrillo de
;   piedra recibe un golpe
;-----------------------------------------------------------------------------
    SHAKE_WALLS PROC NEAR                ;un golpe a cada piedra
        XOR BX,BX                        ;BX = número de ladrillo
    SW_NEXT_BRICK:
        CMP BRICK_KIND[BX],'S'           ;¿una piedra?
        JNE SW_SKIP                      ;si no son iguales, salta a SW_SKIP
        CMP BRICK_HITS[BX],0             ;¿sigue en pie?
        JE SW_SKIP                       ;si son iguales, salta a SW_SKIP
        PUSH BX                          ;(DAMAGE_BRICK puede cambiar BX)
        CALL BRICK_POSITION              ;x, y del ladrillo
        CALL DAMAGE_BRICK                ;un golpe
        POP BX                           ;restaura BX
    SW_SKIP:
        INC BX                           ;siguiente ladrillo
        CMP BX,BRICK_COUNT               ;compara BX con BRICK_COUNT
        JB SW_NEXT_BRICK                 ;si es menor, salta a SW_NEXT_BRICK
        MOV AX,SND_SHAKE                 ;retumbo grave
        MOV CL,6                         ;CL = 6
        CALL PLAY_SOUND                  ;empieza el pitido
        RET                              ;regresa a quien la llamó
    SHAKE_WALLS ENDP

;-----------------------------------------------------------------------------
; SHOW_HUD_MESSAGE - muestra un texto de 15 letras en el marcador por ~2 segundos
;   ENTRADA: AX = dirección del texto
;-----------------------------------------------------------------------------
    SHOW_HUD_MESSAGE PROC NEAR           ;ENTRADA: AX -> texto de 15 letras
        MOV HUD_MSG_PTR,AX               ;el texto
        MOV HUD_MSG_TIMER,HUD_MSG_DURATION ;cuánto dura
        MOV HUD_DIRTY,1                  ;redibuja el marcador
        RET                              ;regresa a quien la llamó
    SHOW_HUD_MESSAGE ENDP

;-----------------------------------------------------------------------------
; FIRE_ARROW - nivel 3: una flecha sale del centro de la paleta
;   (como máximo 2 flechas en pantalla)
;-----------------------------------------------------------------------------
    FIRE_ARROW PROC NEAR                 ;una flecha sube desde la paleta
        XOR BX,BX                        ;busca una flecha libre
    FA_FIND_SLOT:
        CMP ARROWS_ON[BX],0              ;¿esta está libre?
        JE FA_FREE_SLOT                  ;si son iguales, salta a FA_FREE_SLOT
        ADD BX,2                         ;prueba la siguiente
        CMP BX,MAX_ARROWS*2              ;compara BX con MAX_ARROWS*2
        JB FA_FIND_SLOT                  ;si es menor, salta a FA_FIND_SLOT
        RET                              ;ya hay 2 flechas en pantalla
    FA_FREE_SLOT:
        MOV ARROWS_ON[BX],1              ;sale la flecha
        MOV AX,PADDLE_WIDTH              ;x = centro de la paleta - 1
        SHR AX,1                         ;AX = AX / 2
        ADD AX,PADDLE_X                  ;AX = AX + PADDLE_X
        SUB AX,ARROW_W/2                 ;AX = AX - ARROW_W/2
        MOV ARROWS_X[BX],AX              ;ARROWS_X[BX] = AX
        MOV ARROWS_Y[BX],PADDLE_Y-ARROW_H-1 ;justo encima de la paleta
        MOV AX,SND_ARROW                 ;"tuiing"
        MOV CL,2                         ;CL = 2
        CALL PLAY_SOUND                  ;empieza el pitido
        RET                              ;regresa a quien la llamó
    FIRE_ARROW ENDP

;-----------------------------------------------------------------------------
; MOVE_ARROWS - crea la flecha pedida, sube las flechas y le da un golpe
;   al primer ladrillo que toca cada una
;-----------------------------------------------------------------------------
    MOVE_ARROWS PROC NEAR                ;las flechas suben y golpean los ladrillos
        CMP FIRE_REQUEST,0               ;ESPACIO / clic pidió una flecha
        JE MA_START                      ;si son iguales, salta a MA_START
        MOV FIRE_REQUEST,0               ;FIRE_REQUEST = 0
        CALL FIRE_ARROW                  ;llama a FIRE_ARROW
    MA_START:
        XOR BX,BX                        ;BX = número de flecha * 2
    MA_NEXT_ARROW:
        CMP ARROWS_ON[BX],0              ;¿esta flecha está volando?
        JE MA_SKIP                       ;si son iguales, salta a MA_SKIP
        SUB ARROWS_Y[BX],ARROW_SPEED     ;6 píxeles hacia arriba
        CMP ARROWS_Y[BX],FIELD_TOP       ;llegó a la pared de arriba
        JL MA_REMOVE                     ;si es menor (con signo), salta a MA_REMOVE
        MOV AX,ARROWS_X[BX]              ;¿golpeó un ladrillo?
        MOV HIT_X,AX                     ;HIT_X = AX
        MOV AX,ARROWS_Y[BX]              ;AX = ARROWS_Y[BX]
        MOV HIT_Y,AX                     ;HIT_Y = AX
        MOV HIT_W,ARROW_W                ;HIT_W = ARROW_W
        MOV HIT_H,ARROW_H                ;HIT_H = ARROW_H
        PUSH BX                          ;(CHECK_BRICK_COLLISION cambia BX)
        CALL CHECK_BRICK_COLLISION       ;¿toca un ladrillo?
        POP BX                           ;restaura BX
        JNC MA_SKIP                      ;ningún ladrillo: sigue volando
    MA_REMOVE:
        MOV ARROWS_ON[BX],0              ;la flecha desaparece
    MA_SKIP:
        ADD BX,2                         ;siguiente flecha
        CMP BX,MAX_ARROWS*2              ;compara BX con MAX_ARROWS*2
        JB MA_NEXT_ARROW                 ;si es menor, salta a MA_NEXT_ARROW
        RET                              ;regresa a quien la llamó
    MOVE_ARROWS ENDP

;-----------------------------------------------------------------------------
; UPDATE_HAZARDS - cosas que caen y quitan vidas: la serpiente (nivel 1, solo
;   una vez), las bombas (nivel 3) y las lanzas de Goliat (nivel 5, cuando el
;   jugador tarda mucho en golpear su frente). Un peligro a la vez.
;-----------------------------------------------------------------------------
    UPDATE_HAZARDS PROC NEAR             ;serpiente, bombas y lanzas
        CMP BALL_STUCK,0                 ;nada mientras la pelota espera
        JNE UH_DONE                      ;si no son iguales, salta a UH_DONE
        CMP HAZARD_ON,0                  ;¿ya está cayendo uno?
        JE UH_WAIT                       ;si son iguales, salta a UH_WAIT
        CALL MOVE_HAZARD                 ;lo mueve
        RET                              ;regresa a quien la llamó
    UH_WAIT:
        INC HAZARD_TIMER                 ;tiempo sin peligro
        MOV AL,LEVEL                     ;¿qué nivel?
        CMP AL,SNAKE_LEVEL               ;compara AL con SNAKE_LEVEL
        JE UH_SNAKE                      ;si son iguales, salta a UH_SNAKE
        CMP AL,BOMB_LEVEL                ;compara AL con BOMB_LEVEL
        JE UH_BOMB                       ;si son iguales, salta a UH_BOMB
        CMP AL,BOSS_LEVEL                ;compara AL con BOSS_LEVEL
        JE UH_SPEAR                      ;si son iguales, salta a UH_SPEAR
        RET                              ;no hay peligros en los niveles 2 y 4
    UH_SNAKE:
        CMP SNAKE_DONE,0                 ;la serpiente viene una sola vez
        JNE UH_DONE                      ;si no son iguales, salta a UH_DONE
        CMP HAZARD_TIMER,SNAKE_DELAY     ;~11 s después del lanzamiento
        JB UH_DONE                       ;si es menor, salta a UH_DONE
        MOV SNAKE_DONE,1                 ;SNAKE_DONE = 1
        CALL THROW_SNAKE                 ;llama a THROW_SNAKE
        RET                              ;regresa a quien la llamó
    UH_BOMB:
        CMP HAZARD_TIMER,BOMB_INTERVAL   ;una bomba cada ~5,5 s
        JB UH_DONE                       ;si es menor, salta a UH_DONE
        MOV HAZARD_TIMER,0               ;HAZARD_TIMER = 0
        CALL THROW_BOMB                  ;llama a THROW_BOMB
        RET                              ;regresa a quien la llamó
    UH_SPEAR:
        CMP HAZARD_TIMER,GOLIATH_PATIENCE ;"si tardas mucho..."
        JB UH_DONE                       ;si es menor, salta a UH_DONE
        MOV HAZARD_TIMER,GOLIATH_PATIENCE-GOLIATH_REPEAT ;la siguiente llega antes
        CALL THROW_SPEAR                 ;llama a THROW_SPEAR
    UH_DONE:
        RET                              ;regresa a quien la llamó
    UPDATE_HAZARDS ENDP

;-----------------------------------------------------------------------------
; THROW_SNAKE - la serpiente cae del árbol, encima de la paleta
;-----------------------------------------------------------------------------
    THROW_SNAKE PROC NEAR
        MOV CX,PADDLE_WIDTH              ;x = centro de la paleta - 4
        SHR CX,1                         ;CX = CX / 2
        ADD CX,PADDLE_X                  ;CX = CX + PADDLE_X
        SUB CX,4                         ;CX = CX - 4
        MOV DX,SNAKE_START_Y             ;desde el árbol
        MOV HAZARD_VX,1                  ;repta a la izquierda y a la derecha
        MOV AL,HAZARD_SNAKE              ;AL = HAZARD_SNAKE
        CALL START_HAZARD                ;llama a START_HAZARD
        RET                              ;regresa a quien la llamó
    THROW_SNAKE ENDP

;-----------------------------------------------------------------------------
; THROW_BOMB - una bomba cae desde una columna al azar del muro de Jericó
;-----------------------------------------------------------------------------
    THROW_BOMB PROC NEAR
        CALL RANDOM                      ;AH = byte al azar
        MOV AL,AH                        ;AX = 0..255
        XOR AH,AH                        ;AH = 0
        MOV CL,BRICK_COLS                ;CL = BRICK_COLS
        DIV CL                           ;AH = azar mod 13 = columna
        MOV AL,AH                        ;AL = AH
        MOV CL,BRICK_STEP_X              ;CL = BRICK_STEP_X
        MUL CL                           ;AX = columna * 24
        ADD AX,BRICKS_X+8                ;cerca del centro de la columna
        MOV CX,AX                        ;CX = AX
        MOV DX,BOMB_START_Y              ;justo debajo del muro
        MOV HAZARD_VX,0                  ;derecho hacia abajo
        MOV AL,HAZARD_BOMB               ;AL = HAZARD_BOMB
        CALL START_HAZARD                ;llama a START_HAZARD
        RET                              ;regresa a quien la llamó
    THROW_BOMB ENDP

;-----------------------------------------------------------------------------
; THROW_SPEAR - Goliat lanza una lanza desde una de sus manos, apuntando a la
;   paleta
;-----------------------------------------------------------------------------
    THROW_SPEAR PROC NEAR
        MOV CX,LEFT_HAND_X               ;mano izquierda...
        CALL RANDOM                      ;AX = número al azar
        TEST AH,40h                      ;(elección al azar)
        JZ TS_AIM                        ;si es cero, salta a TS_AIM
        MOV CX,RIGHT_HAND_X              ;...o mano derecha
    TS_AIM:
        MOV AX,PADDLE_WIDTH              ;VX = (centro de la paleta - x) / 32
        SHR AX,1                         ;AX = AX / 2
        ADD AX,PADDLE_X                  ;AX = centro de la paleta
        SUB AX,CX                        ;AX = distancia (con signo)
        PUSH CX                          ;guarda CX
        MOV CL,5                         ;CL = 5
        SAR AX,CL                        ;división con signo entre 32
        POP CX                           ;restaura CX
        MOV HAZARD_VX,AX                 ;HAZARD_VX = AX
        MOV DX,SPEAR_START_Y             ;sus manos
        MOV AL,HAZARD_SPEAR              ;AL = HAZARD_SPEAR
        CALL START_HAZARD                ;llama a START_HAZARD
        RET                              ;regresa a quien la llamó
    THROW_SPEAR ENDP

;-----------------------------------------------------------------------------
; START_HAZARD - empieza a caer un peligro; su dibujo, tamaño, velocidad, daño
;   y mensaje se copian de HAZARD_TABLE
;   ENTRADA: AL = tipo, CX = x, DX = y (HAZARD_VX ya puesto)
;-----------------------------------------------------------------------------
    START_HAZARD PROC NEAR
        MOV HAZARD_TYPE,AL               ;tipo y posición
        MOV HAZARD_X,CX                  ;HAZARD_X = CX
        MOV HAZARD_Y,DX                  ;HAZARD_Y = DX
        DEC AL                           ;SI -> su fila de HAZARD_TABLE
        MOV AH,HAZARD_ENTRY              ;AH = HAZARD_ENTRY
        MUL AH                           ;AX = (tipo - 1) * 12
        MOV SI,AX                        ;SI = AX
        ADD SI,OFFSET HAZARD_TABLE       ;SI = SI + OFFSET HAZARD_TABLE
        MOV AX,[SI]                      ;dibujo
        MOV HAZARD_SPRITE,AX             ;HAZARD_SPRITE = AX
        MOV AX,[SI+2]                    ;ancho
        MOV HAZARD_W,AX                  ;HAZARD_W = AX
        MOV AX,[SI+4]                    ;alto
        MOV HAZARD_H,AX                  ;HAZARD_H = AX
        MOV AX,[SI+6]                    ;velocidad vertical
        MOV HAZARD_VY,AX                 ;HAZARD_VY = AX
        MOV AX,[SI+8]                    ;vidas que quita
        MOV HAZARD_DAMAGE,AX             ;HAZARD_DAMAGE = AX
        MOV AX,[SI+10]                   ;mensaje del marcador
        MOV HAZARD_MSG,AX                ;HAZARD_MSG = AX
        MOV HAZARD_ON,1                  ;empieza a caer
        MOV AX,SND_THROW                 ;"fiuuu" grave
        MOV CL,3                         ;CL = 3
        CALL PLAY_SOUND                  ;empieza el pitido
        RET                              ;regresa a quien la llamó
    START_HAZARD ENDP

;-----------------------------------------------------------------------------
; MOVE_HAZARD - el peligro cae (la serpiente hace zigzag); si toca la
;   paleta el jugador pierde vidas
;-----------------------------------------------------------------------------
    MOVE_HAZARD PROC NEAR
        MOV AX,HAZARD_VY                 ;abajo
        ADD HAZARD_Y,AX                  ;HAZARD_Y = HAZARD_Y + AX
        CMP HAZARD_TYPE,HAZARD_SNAKE     ;la serpiente repta:
        JNE MH_SIDEWAYS                  ;si no son iguales, salta a MH_SIDEWAYS
        TEST FRAME_COUNT,7               ;cada 8 cuadros
        JNZ MH_SIDEWAYS                  ;si no es cero, salta a MH_SIDEWAYS
        NEG HAZARD_VX                    ;cambia de dirección
    MH_SIDEWAYS:
        MOV AX,HAZARD_VX                 ;hacia el lado
        ADD HAZARD_X,AX                  ;HAZARD_X = HAZARD_X + AX
        CMP HAZARD_X,FIELD_LEFT          ;se queda dentro del campo
        JGE MH_RIGHT                     ;si es mayor o igual (con signo), salta a MH_RIGHT
        MOV HAZARD_X,FIELD_LEFT          ;HAZARD_X = FIELD_LEFT
    MH_RIGHT:
        MOV AX,FIELD_RIGHT               ;mayor x = pared derecha - ancho
        SUB AX,HAZARD_W                  ;AX = AX - HAZARD_W
        CMP HAZARD_X,AX                  ;compara HAZARD_X con AX
        JLE MH_PADDLE                    ;si es menor o igual (con signo), salta a MH_PADDLE
        MOV HAZARD_X,AX                  ;HAZARD_X = AX
    MH_PADDLE:
        ; maxx1 > minx2 && minx1 < maxx2 && maxy1 > miny2 && miny1 < maxy2
        MOV AX,HAZARD_Y                  ;parte de abajo del peligro
        ADD AX,HAZARD_H                  ;AX = AX + HAZARD_H
        CMP AX,PADDLE_Y                  ;compara AX con PADDLE_Y
        JLE MH_BOTTOM                    ;encima de la paleta
        CMP HAZARD_Y,PADDLE_Y+PADDLE_HEIGHT ;compara HAZARD_Y con PADDLE_Y+PADDLE_HEIGHT
        JGE MH_BOTTOM                    ;debajo de la paleta
        MOV AX,HAZARD_X                  ;lado derecho del peligro
        ADD AX,HAZARD_W                  ;AX = AX + HAZARD_W
        CMP AX,PADDLE_X                  ;compara AX con PADDLE_X
        JLE MH_BOTTOM                    ;a la izquierda de la paleta
        MOV AX,PADDLE_X                  ;lado derecho de la paleta
        ADD AX,PADDLE_WIDTH              ;AX = AX + PADDLE_WIDTH
        CMP HAZARD_X,AX                  ;compara HAZARD_X con AX
        JGE MH_BOTTOM                    ;a la derecha de la paleta
        CALL HAZARD_HIT                  ;¡tocó la paleta!
        RET                              ;regresa a quien la llamó
    MH_BOTTOM:
        MOV AX,FIELD_BOTTOM              ;¿llegó al fondo de la pantalla?
        SUB AX,HAZARD_H                  ;AX = AX - HAZARD_H
        CMP HAZARD_Y,AX                  ;compara HAZARD_Y con AX
        JLE MH_DONE                      ;si es menor o igual (con signo), salta a MH_DONE
        MOV HAZARD_ON,0                  ;esquivado
    MH_DONE:
        RET                              ;regresa a quien la llamó
    MOVE_HAZARD ENDP

;-----------------------------------------------------------------------------
; HAZARD_HIT - el peligro tocó la paleta: mensaje, sonido, vidas menos
;-----------------------------------------------------------------------------
    HAZARD_HIT PROC NEAR
        MOV HAZARD_ON,0                  ;el peligro desaparece
        MOV AX,HAZARD_MSG                ;"SNAKE! -2 LIVES", ...
        CALL SHOW_HUD_MESSAGE            ;mensaje en el marcador
        MOV AX,SND_HURT                  ;sonido muy grave
        CALL START_TONE                  ;empieza el tono
        MOV CX,4                         ;durante 4 tics
        CALL DELAY_TICKS                 ;espera CX tics
        MOV AX,HAZARD_DAMAGE             ;AL = vidas que quita
        CALL LOSE_LIVES                  ;llama a LOSE_LIVES
        RET                              ;regresa a quien la llamó
    HAZARD_HIT ENDP

;-----------------------------------------------------------------------------
; UPDATE_TIMERS - una vez por cuadro: tamaño de la paleta, mensaje del
;   marcador y el parpadeo de la frente de Goliat
;-----------------------------------------------------------------------------
    UPDATE_TIMERS PROC NEAR              ;una vez por cuadro
        INC FRAME_COUNT                  ;contador de cuadros
        CMP SIZE_TIMER,0                 ;paleta más larga / más corta
        JE UT_HUD                        ;si son iguales, salta a UT_HUD
        DEC SIZE_TIMER                   ;SIZE_TIMER = SIZE_TIMER - 1
        JNZ UT_HUD                       ;si no es cero, salta a UT_HUD
        MOV AX,PADDLE_NORMAL_W           ;se acabó el tiempo: paleta normal otra vez
        CALL SET_PADDLE_WIDTH            ;llama a SET_PADDLE_WIDTH
    UT_HUD:
        CMP HUD_MSG_TIMER,0              ;mensaje del marcador
        JE UT_BLINK                      ;si son iguales, salta a UT_BLINK
        DEC HUD_MSG_TIMER                ;HUD_MSG_TIMER = HUD_MSG_TIMER - 1
        JNZ UT_BLINK                     ;si no es cero, salta a UT_BLINK
        MOV HUD_DIRTY,1                  ;se acabó el mensaje: muestra el nivel otra vez
    UT_BLINK:
        CALL BLINK_WEAK_POINT            ;frente de Goliat
        RET                              ;regresa a quien la llamó
    UPDATE_TIMERS ENDP

;-----------------------------------------------------------------------------
; BLINK_WEAK_POINT - cada 8 cuadros la frente de Goliat cambia sus colores
;-----------------------------------------------------------------------------
    BLINK_WEAK_POINT PROC NEAR           ;la frente de Goliat brilla
        CMP WEAK_INDEX,0FFFFh            ;no hay frente en este nivel
        JE BWP_DONE                      ;si son iguales, salta a BWP_DONE
        TEST FRAME_COUNT,7               ;cada 8 cuadros
        JNZ BWP_DONE                     ;si no es cero, salta a BWP_DONE
        MOV BX,WEAK_INDEX                ;BX = su ladrillo
        CMP BRICK_HITS[BX],0             ;ya está destruida
        JE BWP_DONE                      ;si son iguales, salta a BWP_DONE
        XOR WEAK_PHASE,1                 ;cambia los colores
        CALL DRAW_BRICK                  ;y la redibuja
    BWP_DONE:
        RET                              ;regresa a quien la llamó
    BLINK_WEAK_POINT ENDP

;=============================================================================
;  DIBUJO DEL JUEGO
;  Solo se redibujan los objetos que se mueven (no se borra toda la pantalla,
;  así no hay parpadeo). Objeto, flechas y peligros se dibujan en modo XOR:
;  dibujarlos una segunda vez en el mismo lugar los quita y devuelve lo que
;  había debajo, aunque pasen sobre ladrillos.
;=============================================================================

;-----------------------------------------------------------------------------
; ERASE_OBJECTS - quita todo lo que se mueve (inicio del cuadro)
;-----------------------------------------------------------------------------
    ERASE_OBJECTS PROC NEAR
        CALL DRAW_XOR_OBJECTS            ;XOR otra vez = borrar

        XOR BX,BX                        ;pelotas: cuadrado negro
    EO_NEXT_BALL:
        CMP BALLS_ON[BX],0               ;¿esta pelota está en juego?
        JE EO_SKIP                       ;si son iguales, salta a EO_SKIP
        MOV CX,BALLS_X[BX]               ;cuadrado negro de 4 x 4 sobre la pelota
        MOV DX,BALLS_Y[BX]               ;DX = BALLS_Y[BX]
        MOV SI,BALL_SIZE                 ;SI = BALL_SIZE
        MOV DI,BALL_SIZE                 ;DI = BALL_SIZE
        MOV AL,COLOR_BLACK               ;AL = COLOR_BLACK
        CALL FILL_RECT                   ;rellena el rectángulo
        MOV AX,DX                        ;sobre la paleta: repintarla después
        ADD AX,BALL_SIZE                 ;(la parte de abajo de la pelota bajo la parte
        CMP AX,PADDLE_Y                  ;de arriba de la paleta)
        JLE EO_SKIP                      ;si es menor o igual (con signo), salta a EO_SKIP
        MOV PADDLE_DIRTY,1               ;PADDLE_DIRTY = 1
    EO_SKIP:
        ADD BX,2                         ;siguiente pelota
        CMP BX,MAX_BALLS*2               ;compara BX con MAX_BALLS*2
        JB EO_NEXT_BALL                  ;si es menor, salta a EO_NEXT_BALL
        RET                              ;regresa a quien la llamó
    ERASE_OBJECTS ENDP

;-----------------------------------------------------------------------------
; DRAW_OBJECTS - dibuja todo lo que se mueve (final del cuadro)
;-----------------------------------------------------------------------------
    DRAW_OBJECTS PROC NEAR
        CALL DRAW_PADDLE                 ;la paleta (solo si cambió)
        XOR BX,BX                        ;las pelotas
    DO_NEXT_BALL:
        CMP BALLS_ON[BX],0               ;¿esta pelota está en juego?
        JE DO_SKIP                       ;si son iguales, salta a DO_SKIP
        MOV CX,BALLS_X[BX]               ;posición
        MOV DX,BALLS_Y[BX]               ;DX = BALLS_Y[BX]
        MOV AL,COLOR_BALL                ;color de la pelota en este nivel
        CALL DRAW_BALL                   ;dibuja la pelota
    DO_SKIP:
        ADD BX,2                         ;siguiente pelota
        CMP BX,MAX_BALLS*2               ;compara BX con MAX_BALLS*2
        JB DO_NEXT_BALL                  ;si es menor, salta a DO_NEXT_BALL
        CALL DRAW_XOR_OBJECTS            ;objeto, flechas y peligro encima
        RET                              ;regresa a quien la llamó
    DRAW_OBJECTS ENDP

;-----------------------------------------------------------------------------
; DRAW_XOR_OBJECTS - el objeto que cae, las flechas y el peligro en modo XOR.
;   La misma llamada los dibuja (al final de un cuadro) y los borra (al
;   inicio del siguiente).
;-----------------------------------------------------------------------------
    DRAW_XOR_OBJECTS PROC NEAR           ;la misma llamada dibuja y borra
        MOV SPR_MODE,SPRITE_XOR          ;dibujo en XOR
        MOV SPR_MIRROR,0                 ;sin espejo

        CMP ITEM_ACTIVE,0                ;objeto que cae
        JE DXO_ARROWS                    ;si son iguales, salta a DXO_ARROWS
        MOV AL,ITEM_TYPE                 ;SI -> dibujo de este objeto:
        DEC AL                           ;ITEM_SPRITES + (tipo - 1) * 56
        MOV AH,ITEM_SIZE                 ;AH = ITEM_SIZE
        MUL AH                           ;AX = AL * AH
        MOV SI,AX                        ;SI = AX
        ADD SI,OFFSET ITEM_SPRITES       ;SI = SI + OFFSET ITEM_SPRITES
        MOV SPR_W,ITEM_W                 ;8 x 7
        MOV SPR_H,ITEM_H                 ;SPR_H = ITEM_H
        MOV CX,ITEM_X                    ;posición
        MOV DX,ITEM_Y                    ;DX = ITEM_Y
        CALL DRAW_SPRITE                 ;dibuja el sprite

    DXO_ARROWS:
        MOV SPR_W,ARROW_W                ;flechas (3 x 7)
        MOV SPR_H,ARROW_H                ;SPR_H = ARROW_H
        MOV SI,OFFSET ARROW_SPRITE       ;SI = OFFSET ARROW_SPRITE
        XOR BX,BX                        ;BX = número de flecha * 2
    DXO_NEXT_ARROW:
        CMP ARROWS_ON[BX],0              ;¿esta flecha está volando?
        JE DXO_SKIP_ARROW                ;si son iguales, salta a DXO_SKIP_ARROW
        MOV CX,ARROWS_X[BX]              ;posición
        MOV DX,ARROWS_Y[BX]              ;DX = ARROWS_Y[BX]
        CALL DRAW_SPRITE                 ;dibuja el sprite
    DXO_SKIP_ARROW:
        ADD BX,2                         ;siguiente flecha
        CMP BX,MAX_ARROWS*2              ;compara BX con MAX_ARROWS*2
        JB DXO_NEXT_ARROW                ;si es menor, salta a DXO_NEXT_ARROW

        CMP HAZARD_ON,0                  ;serpiente, bomba o lanza
        JE DXO_DONE                      ;si son iguales, salta a DXO_DONE
        MOV AX,HAZARD_W                  ;su tamaño y su dibujo
        MOV SPR_W,AX                     ;SPR_W = AX
        MOV AX,HAZARD_H                  ;AX = HAZARD_H
        MOV SPR_H,AX                     ;SPR_H = AX
        MOV SI,HAZARD_SPRITE             ;SI = HAZARD_SPRITE
        MOV CX,HAZARD_X                  ;posición
        MOV DX,HAZARD_Y                  ;DX = HAZARD_Y
        CALL DRAW_SPRITE                 ;dibuja el sprite
    DXO_DONE:
        RET                              ;regresa a quien la llamó
    DRAW_XOR_OBJECTS ENDP

;-----------------------------------------------------------------------------
; DRAW_BALL - una pelota de 4x4 con esquinas redondeadas (2 rectángulos)
;   ENTRADA: CX, DX = posición, AL = color
;-----------------------------------------------------------------------------
    DRAW_BALL PROC NEAR                  ;ENTRADA: CX,DX = posición, AL = color
        PUSH CX                          ;pelota 4x4 con esquinas redondeadas
        PUSH DX                          ;guarda DX
        INC CX                           ;2 x 4 en el medio
        MOV SI,BALL_SIZE-2               ;SI = BALL_SIZE-2
        MOV DI,BALL_SIZE                 ;DI = BALL_SIZE
        CALL FILL_RECT                   ;parte vertical
        DEC CX                           ;4 x 2 en el medio
        INC DX                           ;DX = DX + 1
        MOV SI,BALL_SIZE                 ;SI = BALL_SIZE
        MOV DI,BALL_SIZE-2               ;DI = BALL_SIZE-2
        CALL FILL_RECT                   ;parte horizontal
        POP DX                           ;restaura DX
        POP CX                           ;restaura CX
        RET                              ;regresa a quien la llamó
    DRAW_BALL ENDP

;-----------------------------------------------------------------------------
; DRAW_PADDLE - redibuja la paleta cuando se movió o cambió de tamaño: primero
;   borra solo la franja que dejó atrás y luego dibuja el pergamino
;-----------------------------------------------------------------------------
    DRAW_PADDLE PROC NEAR                ;redibuja solo cuando algo cambió
        CMP PADDLE_DIRTY,0               ;¿cambió algo?
        JNE DP_REDRAW                    ;si no son iguales, salta a DP_REDRAW
        RET                              ;regresa a quien la llamó
    DP_REDRAW:
        MOV PADDLE_DIRTY,0               ;quedará al día

        ; 1) borra la parte de la paleta vieja que la nueva no cubre
        MOV BX,PADDLE_DRAWN_W            ;BX = ancho viejo
        CMP BX,PADDLE_WIDTH              ;compara BX con PADDLE_WIDTH
        JNE DP_ERASE_ALL                 ;cambió el tamaño -> borrarla toda
        MOV AX,PADDLE_X                  ;AX = PADDLE_X
        SUB AX,PADDLE_DRAWN_X            ;AX = desplazamiento
        JZ DP_DRAW                       ;no se movió
        JS DP_MOVED_LEFT                 ;negativo -> se movió a la izquierda
        CMP AX,BX                        ;se movió a la derecha:
        JGE DP_ERASE_ALL                 ;(más que su ancho: borrar todo)
        MOV CX,PADDLE_DRAWN_X            ;borra [x vieja, x vieja + d)
        MOV SI,AX                        ;SI = AX
        JMP DP_ERASE                     ;salta a DP_ERASE
    DP_MOVED_LEFT:
        NEG AX                           ;AX = |d|
        CMP AX,BX                        ;(más que su ancho: borrar todo)
        JGE DP_ERASE_ALL                 ;si es mayor o igual (con signo), salta a DP_ERASE_ALL
        MOV CX,PADDLE_X                  ;borra [x nueva + w, x nueva + w + |d|)
        ADD CX,BX                        ;CX = CX + BX
        MOV SI,AX                        ;SI = AX
        JMP DP_ERASE                     ;salta a DP_ERASE
    DP_ERASE_ALL:
        MOV CX,PADDLE_DRAWN_X            ;toda la paleta vieja
        MOV SI,PADDLE_DRAWN_W            ;SI = PADDLE_DRAWN_W
    DP_ERASE:
        MOV DX,PADDLE_Y                  ;rectángulo negro
        MOV DI,PADDLE_HEIGHT             ;DI = PADDLE_HEIGHT
        MOV AL,COLOR_BLACK               ;AL = COLOR_BLACK
        CALL FILL_RECT                   ;rellena el rectángulo

    DP_DRAW:
        CALL DRAW_SCROLL                 ;2) la dibuja
        MOV AX,PADDLE_X                  ;recuerda lo que hay en pantalla
        MOV PADDLE_DRAWN_X,AX            ;PADDLE_DRAWN_X = AX
        MOV AX,PADDLE_WIDTH              ;AX = PADDLE_WIDTH
        MOV PADDLE_DRAWN_W,AX            ;PADDLE_DRAWN_W = AX
        RET                              ;regresa a quien la llamó
    DRAW_PADDLE ENDP

;-----------------------------------------------------------------------------
; DRAW_SCROLL - la paleta parece un pergamino: dos puntas enrolladas, el
;   pergamino y una línea de "texto"
;-----------------------------------------------------------------------------
    DRAW_SCROLL PROC NEAR                ;la paleta es un pergamino
        MOV DX,PADDLE_Y                  ;rollo izquierdo: 4 x 5
        MOV DI,PADDLE_HEIGHT             ;DI = PADDLE_HEIGHT
        MOV CX,PADDLE_X                  ;CX = PADDLE_X
        MOV SI,PADDLE_CAP                ;SI = PADDLE_CAP
        MOV AL,COLOR_ROLL                ;AL = COLOR_ROLL
        CALL FILL_RECT                   ;rollo izquierdo

        ADD CX,PADDLE_CAP                ;pergamino entre los rollos
        MOV SI,PADDLE_WIDTH              ;SI = PADDLE_WIDTH
        SUB SI,2*PADDLE_CAP              ;ancho - 8
        MOV AL,COLOR_BODY                ;color del pergamino
        CALL FILL_RECT                   ;pergamino

        PUSH CX                          ;una línea de "texto" encima
        PUSH SI                          ;guarda SI
        ADD CX,2                         ;2 píxeles desde cada extremo
        SUB SI,4                         ;SI = SI - 4
        ADD DX,2                         ;en la línea del medio
        MOV DI,1                         ;1 píxel de alto
        MOV AL,COLOR_LINE                ;AL = COLOR_LINE
        CALL FILL_RECT                   ;rellena el rectángulo
        POP SI                           ;restaura SI
        POP CX                           ;restaura CX

        ADD CX,SI                        ;rollo derecho
        MOV DX,PADDLE_Y                  ;DX = PADDLE_Y
        MOV DI,PADDLE_HEIGHT             ;DI = PADDLE_HEIGHT
        MOV SI,PADDLE_CAP                ;SI = PADDLE_CAP
        MOV AL,COLOR_ROLL                ;AL = COLOR_ROLL
        CALL FILL_RECT                   ;rellena el rectángulo
        RET                              ;regresa a quien la llamó
    DRAW_SCROLL ENDP

;-----------------------------------------------------------------------------
; DRAW_WALLS - las paredes de arriba, izquierda y derecha del campo
;-----------------------------------------------------------------------------
    DRAW_WALLS PROC NEAR                 ;paredes de arriba, izquierda y derecha
        MOV AL,COLOR_WALL                ;color de las paredes en este nivel
        MOV CX,0                         ;arriba: 320 x 2 en y = 10
        MOV DX,WALL_TOP_Y                ;DX = WALL_TOP_Y
        MOV SI,320                       ;SI = 320
        MOV DI,FIELD_TOP-WALL_TOP_Y      ;DI = FIELD_TOP-WALL_TOP_Y
        CALL FILL_RECT                   ;arriba
        MOV SI,FIELD_LEFT                ;izquierda: 4 x 190
        MOV DI,FIELD_BOTTOM-WALL_TOP_Y   ;DI = FIELD_BOTTOM-WALL_TOP_Y
        CALL FILL_RECT                   ;izquierda
        MOV CX,FIELD_RIGHT               ;derecha: 4 x 190 en x = 316
        MOV SI,320-FIELD_RIGHT           ;SI = 320-FIELD_RIGHT
        CALL FILL_RECT                   ;derecha
        RET                              ;regresa a quien la llamó
    DRAW_WALLS ENDP

;-----------------------------------------------------------------------------
; DRAW_UI - el marcador (primera fila de texto): puntaje, nivel o mensaje, vidas
;-----------------------------------------------------------------------------
    DRAW_UI PROC NEAR                    ;marcador en la primera fila de texto
        CMP HUD_DIRTY,0                  ;¿cambió algo?
        JNE DU_DRAW                      ;si no son iguales, salta a DU_DRAW
        RET                              ;regresa a quien la llamó
    DU_DRAW:
        MOV HUD_DIRTY,0                  ;quedará al día

        MOV BL,COLOR_LABEL               ;puntaje
        MOV DH,HUD_ROW                   ;DH = HUD_ROW
        MOV DL,1                         ;DL = 1
        MOV SI,OFFSET TEXT_SCORE         ;"SCORE"
        CALL PRINT_STRING                ;escribe el texto
        MOV BL,COLOR_VALUE               ;BL = COLOR_VALUE
        MOV DL,7                         ;DL = 7
        MOV AX,SCORE                     ;5 dígitos
        CALL PRINT_NUMBER                ;escribe el número

        MOV AL,LEVEL                     ;centro: nivel o un mensaje
        ADD AL,'0'                       ;número de nivel -> carácter
        MOV [TEXT_HUD_LEVEL+10],AL       ;"    LEVEL n    "
        MOV SI,OFFSET TEXT_HUD_LEVEL     ;SI = OFFSET TEXT_HUD_LEVEL
        MOV BL,COLOR_LABEL               ;BL = COLOR_LABEL
        CMP HUD_MSG_TIMER,0              ;¿hay un mensaje activo?
        JE DU_CENTER                     ;si son iguales, salta a DU_CENTER
        MOV SI,HUD_MSG_PTR               ;sí: muestra el mensaje
        MOV BL,COLOR_VALUE               ;BL = COLOR_VALUE
    DU_CENTER:
        MOV DL,HUD_MSG_COL               ;DL = HUD_MSG_COL
        CALL PRINT_STRING                ;escribe el texto

        CALL DRAW_LIVES                  ;coronas
        RET                              ;regresa a quien la llamó
    DRAW_UI ENDP

;-----------------------------------------------------------------------------
; DRAW_LIVES - una corona por vida en la esquina de arriba a la derecha
;-----------------------------------------------------------------------------
    DRAW_LIVES PROC NEAR                 ;una corona por vida
        MOV CX,LIVES_X                   ;borra las coronas viejas
        MOV DX,0                         ;DX = 0
        MOV SI,320-LIVES_X               ;SI = 320-LIVES_X
        MOV DI,8                         ;DI = 8
        MOV AL,COLOR_BLACK               ;AL = COLOR_BLACK
        CALL FILL_RECT                   ;rellena el rectángulo
        MOV SPR_W,7                      ;dibujo de la corona: 7 x 5
        MOV SPR_H,5                      ;SPR_H = 5
        MOV SPR_MODE,SPRITE_TRANSPARENT  ;SPR_MODE = SPRITE_TRANSPARENT
        MOV SPR_MIRROR,0                 ;SPR_MIRROR = 0
        MOV SI,OFFSET LIFE_SPRITE        ;SI = OFFSET LIFE_SPRITE
        MOV DX,1                         ;y de las coronas
        MOV BL,LIVES                     ;BX = coronas a dibujar
        XOR BH,BH                        ;BH = 0
    DL_NEXT_CROWN:
        CMP BX,0                         ;¿ya están todas?
        JE DL_DONE                       ;si son iguales, salta a DL_DONE
        CALL DRAW_SPRITE                 ;una corona en CX
        ADD CX,9                         ;la siguiente corona 9 píxeles a la derecha
        DEC BX                           ;BX = BX - 1
        JMP DL_NEXT_CROWN                ;salta a DL_NEXT_CROWN
    DL_DONE:
        RET                              ;regresa a quien la llamó
    DRAW_LIVES ENDP

;=============================================================================
;  EFECTOS DE CAMBIO DE NIVEL
;=============================================================================

;-----------------------------------------------------------------------------
; FLASH_SCREEN - los 4 juegos de colores CGA cambian 4 veces con una fanfarria
;   (solo cambia la paleta: no se redibuja ningún píxel). Unos 1,8 segundos.
;-----------------------------------------------------------------------------
    FLASH_SCREEN PROC NEAR               ;recorre los 4 juegos de colores CGA 4 veces
        MOV DI,4                         ;DI = vueltas
    FS_NEXT_ROUND:
        XOR BX,BX                        ;BX = paso 0..3
    FS_NEXT_STEP:
        PUSH BX                          ;guarda BX
        SHL BX,1                         ;2 bytes por fila en ambas tablas
        MOV AX,FLASH_NOTES[BX]           ;fanfarria: Do Mi Sol Do
        CALL START_TONE                  ;empieza el tono
        MOV CX,WORD PTR FLASH_COLORS[BX] ;CL = fondo, CH = paleta
        CALL SET_PALETTE                 ;pone los colores CGA
        MOV CX,2                         ;espera 2 tics (110 ms)
        CALL DELAY_TICKS                 ;espera CX tics
        POP BX                           ;restaura BX
        INC BX                           ;siguiente paso
        CMP BX,4                         ;compara BX con 4
        JB FS_NEXT_STEP                  ;si es menor, salta a FS_NEXT_STEP
        DEC DI                           ;siguiente vuelta
        JNZ FS_NEXT_ROUND                ;si no es cero, salta a FS_NEXT_ROUND
        CALL SPEAKER_OFF                 ;silencio
        CALL SET_LEVEL_PALETTE           ;vuelve a los colores de este nivel
        RET                              ;regresa a quien la llamó
    FLASH_SCREEN ENDP

;-----------------------------------------------------------------------------
; CLOSE_CURTAIN - franjas de ladrillos cierran la pantalla desde arriba y
;   desde abajo hasta juntarse en el medio
;-----------------------------------------------------------------------------
    CLOSE_CURTAIN PROC NEAR              ;franjas de ladrillos desde arriba y abajo
        XOR DX,DX                        ;DX = y de la franja de arriba
        MOV BX,190                       ;BX = y de la franja de abajo
        MOV AL,1                         ;AL = color de las franjas
    CC_NEXT_STEP:
        CALL DRAW_CURTAIN_BAND           ;franja de arriba
        XCHG DX,BX                       ;(DX = y de la franja de abajo)
        CALL DRAW_CURTAIN_BAND           ;franja de abajo
        XCHG DX,BX                       ;(de vuelta)

        PUSH AX                          ;guarda AX
        MOV AX,SND_CURTAIN               ;"pum"
        CALL START_TONE                  ;empieza el tono
        MOV CX,1                         ;durante 1 tic
        CALL DELAY_TICKS                 ;espera CX tics
        CALL SPEAKER_OFF                 ;silencio
        MOV CX,2                         ;y 2 tics de silencio
        CALL DELAY_TICKS                 ;espera CX tics
        POP AX                           ;restaura AX

        INC AL                           ;siguiente color: 1 -> 2 -> 3 -> 1
        CMP AL,3                         ;compara AL con 3
        JBE CC_COLOR_OK                  ;si es menor o igual, salta a CC_COLOR_OK
        MOV AL,1                         ;AL = 1
    CC_COLOR_OK:
        ADD DX,10                        ;las franjas se mueven al centro
        SUB BX,10                        ;BX = BX - 10
        CMP DX,BX                        ;compara DX con BX
        JB CC_NEXT_STEP                  ;hasta que se juntan
        MOV CX,12                        ;el telón cerrado se queda ~0,7 s
        CALL DELAY_TICKS                 ;espera CX tics
        RET                              ;regresa a quien la llamó
    CLOSE_CURTAIN ENDP

;-----------------------------------------------------------------------------
; DRAW_CURTAIN_BAND - una franja de 10 píxeles de alto cubierta de ladrillos
;   ENTRADA: DX = y, AL = color
;-----------------------------------------------------------------------------
    DRAW_CURTAIN_BAND PROC NEAR          ;ENTRADA: DX = y, AL = color
        PUSH AX                          ;guarda AX
        MOV CX,0                         ;franja negra de 320 x 10
        MOV SI,320                       ;SI = 320
        MOV DI,10                        ;DI = 10
        MOV AL,COLOR_BLACK               ;AL = COLOR_BLACK
        CALL FILL_RECT                   ;limpia toda la franja
        POP AX                           ;restaura AX
        MOV CX,BRICKS_X                  ;y la cubre de ladrillos
        MOV SI,BRICK_WIDTH               ;23 x 8 cada uno
        MOV DI,8                         ;DI = 8
    DCB_NEXT:
        CALL FILL_RECT                   ;un ladrillo
        ADD CX,BRICK_STEP_X              ;el siguiente
        CMP CX,BRICKS_END_X              ;compara CX con BRICKS_END_X
        JB DCB_NEXT                      ;si es menor, salta a DCB_NEXT
        RET                              ;regresa a quien la llamó
    DRAW_CURTAIN_BAND ENDP

;-----------------------------------------------------------------------------
; SHOW_LEVEL_CARD - la tarjeta de un nivel nuevo, con los colores brillantes de
;   su paleta: filas de ladrillos, un ícono a cada lado (árboles en el nivel 1),
;   el gran "LEVEL n" en perspectiva, el nombre entre dos líneas, el subtítulo
;   en letras itálicas grandes, "GET READY!" en un marco (parpadea 6 veces con
;   un pitido) y dos consejos con sus íconos. Unos 5 segundos.
;-----------------------------------------------------------------------------
    SHOW_LEVEL_CARD PROC NEAR            ;pantalla "LEVEL n" con los colores nuevos
        CALL CLEAR_SCREEN                ;pantalla vacía
        CALL LEVEL_INDEX                 ;colores brillantes del nivel
        MOV CL,LEVEL_BACKGROUND[BX]      ;(su fondo + BRIGHT)
        OR CL,BRIGHT                     ;CL = CL OR BRIGHT
        MOV CH,LEVEL_PALETTE[BX]         ;su paleta
        CALL SET_PALETTE                 ;pone los colores CGA
        MOV DECO_BOTTOM_COLOR,COLOR_RED  ;filas de ladrillos (rojas abajo)
        CALL DRAW_MENU_DECORATION        ;filas de ladrillos
        MOV DECO_BOTTOM_COLOR,COLOR_YELLOW ;DECO_BOTTOM_COLOR = COLOR_YELLOW

        CALL LEVEL_INDEX                 ;los dos íconos del nivel
        SHL BX,1                         ;BX = (nivel - 1) * 4
        SHL BX,1                         ;BX = BX * 2
        MOV SI,CARD_ICONS[BX]            ;ícono izquierdo, en espejo
        MOV CX,4                         ;CX = 4
        MOV DX,30                        ;DX = 30
        MOV SPR_MIRROR,1                 ;SPR_MIRROR = 1
        CALL DRAW_ICON_2X                ;llama a DRAW_ICON_2X
        MOV SI,CARD_ICONS[BX+2]          ;ícono derecho
        MOV CX,320-4-ICON_W*2            ;CX = 320-4-ICON_W*2
        MOV SPR_MIRROR,0                 ;SPR_MIRROR = 0
        CALL DRAW_ICON_2X                ;llama a DRAW_ICON_2X

        MOV AL,LEVEL                     ;gran "LEVEL n" en perspectiva
        ADD AL,'0'                       ;número -> carácter
        MOV [TEXT_CARD_LEVEL+6],AL       ;[TEXT_CARD_LEVEL+6] = AL
        MOV SI,OFFSET LOGO_LEVEL         ;SI = OFFSET LOGO_LEVEL
        CALL DRAW_LOGO                   ;llama a DRAW_LOGO

        CALL LEVEL_INDEX                 ;"- nombre -" en rojo
        SHL BX,1                         ;BX = BX * 2
        MOV SI,LEVEL_NAMES[BX]           ;SI = LEVEL_NAMES[BX]
        MOV DH,11                        ;DH = 11
        MOV BL,COLOR_RED                 ;BL = COLOR_RED
        CALL DRAW_TITLE_WITH_LINES       ;llama a DRAW_TITLE_WITH_LINES
        CALL LEVEL_INDEX                 ;subtítulo en letras itálicas grandes
        SHL BX,1                         ;BX = BX * 2
        MOV SI,LEVEL_SUBTITLES[BX]       ;SI = LEVEL_SUBTITLES[BX]
        MOV DX,100                       ;DX = 100
        CALL DRAW_ITALIC_TEXT            ;llama a DRAW_ITALIC_TEXT

        CALL LEVEL_INDEX                 ;los dos consejos del nivel
        MOV AX,CARD_TIP_SIZE*2           ;SI -> sus 2 líneas en CARD_TIPS
        MUL BX                           ;DX:AX = AX * BX
        MOV SI,AX                        ;SI = AX
        ADD SI,OFFSET CARD_TIPS          ;SI = SI + OFFSET CARD_TIPS
        MOV DH,19                        ;primer consejo en la fila 19
        CALL DRAW_TIP_LINE               ;llama a DRAW_TIP_LINE
        ADD SI,CARD_TIP_SIZE             ;segundo consejo en la fila 21
        MOV DH,21                        ;DH = 21
        CALL DRAW_TIP_LINE               ;llama a DRAW_TIP_LINE

        MOV AL,COLOR_RED                 ;marco rojo de "GET READY!"
        MOV CX,116                       ;(x = 116..203, y = 125..138)
        MOV DX,125                       ;DX = 125
        MOV SI,88                        ;SI = 88
        MOV DI,14                        ;DI = 14
        CALL DRAW_FRAME                  ;llama a DRAW_FRAME
        MOV SPR_W,3                      ;flechas rojas a ambos lados
        MOV SPR_H,5                      ;SPR_H = 5
        MOV SPR_MODE,SPRITE_TRANSPARENT  ;SPR_MODE = SPRITE_TRANSPARENT
        MOV SI,OFFSET RED_POINTER_SPRITE ;SI = OFFSET RED_POINTER_SPRITE
        MOV SPR_MIRROR,0                 ;la izquierda apunta a la derecha
        MOV CX,108                       ;CX = 108
        MOV DX,129                       ;DX = 129
        CALL DRAW_SPRITE                 ;dibuja el sprite
        MOV SPR_MIRROR,1                 ;la derecha apunta a la izquierda
        MOV CX,209                       ;CX = 209
        CALL DRAW_SPRITE                 ;dibuja el sprite

        MOV DI,6                         ;"GET READY!" parpadea 6 veces
        MOV DH,16                        ;fila 16, columna 15
        MOV DL,15                        ;DL = 15
    SLC_BLINK:
        MOV BL,COLOR_YELLOW              ;BL = COLOR_YELLOW
        MOV SI,OFFSET TEXT_CARD_READY    ;SI = OFFSET TEXT_CARD_READY
        CALL PRINT_STRING                ;lo muestra con un pitido
        MOV AX,SND_READY                 ;AX = SND_READY
        CALL START_TONE                  ;empieza el tono
        MOV CX,1                         ;pitido: 1 tic
        CALL DELAY_TICKS                 ;espera CX tics
        CALL SPEAKER_OFF                 ;silencio
        MOV CX,7                         ;visible: 7 tics más
        CALL DELAY_TICKS                 ;espera CX tics
        MOV SI,OFFSET TEXT_CARD_CLEAR    ;lo oculta
        CALL PRINT_STRING                ;escribe el texto
        MOV CX,3                         ;oculto: 3 tics
        CALL DELAY_TICKS                 ;espera CX tics
        DEC DI                           ;siguiente parpadeo
        JNZ SLC_BLINK                    ;si no es cero, salta a SLC_BLINK
        MOV BL,COLOR_YELLOW              ;al final queda visible
        MOV SI,OFFSET TEXT_CARD_READY    ;SI = OFFSET TEXT_CARD_READY
        CALL PRINT_STRING                ;escribe el texto
        RET                              ;regresa a quien la llamó
    SHOW_LEVEL_CARD ENDP

;-----------------------------------------------------------------------------
; DRAW_ICON_2X - dibuja un ícono de 14 x 22 al doble de tamaño: cada letra del
;   ícono se vuelve un bloque de 2 x 2 ('.' = nada, '1'..'3' = color)
;   ENTRADA: SI -> ícono, CX, DX = posición, SPR_MIRROR = 1 -> en espejo
;-----------------------------------------------------------------------------
    DRAW_ICON_2X PROC NEAR               ;ENTRADA: SI -> ícono, CX,DX = posición
        PUSH AX                          ;guarda AX
        PUSH BX                          ;guarda BX
        PUSH CX                          ;guarda CX
        PUSH DX                          ;guarda DX
        PUSH SI                          ;guarda SI
        PUSH DI                          ;guarda DI
        PUSH BP                          ;guarda BP
        MOV BX,SI                        ;BX -> siguiente letra del ícono
        MOV ICON_X,CX                    ;ICON_X = CX
        MOV ICON_ROWS_LEFT,ICON_H        ;22 filas
        MOV SI,2                         ;bloques de 2 x 2 píxeles
        MOV DI,2                         ;DI = 2
    DI2_NEXT_ROW:
        MOV CX,ICON_X                    ;inicio de la fila: extremo izquierdo...
        CMP SPR_MIRROR,0                 ;compara SPR_MIRROR con 0
        JE DI2_ROW_START                 ;si son iguales, salta a DI2_ROW_START
        ADD CX,(ICON_W-1)*2              ;...o derecho si va en espejo
    DI2_ROW_START:
        MOV BP,ICON_W                    ;14 letras por fila
    DI2_NEXT_BLOCK:
        MOV AL,[BX]                      ;'.', '1', '2' o '3'
        INC BX                           ;BX = BX + 1
        CMP AL,'.'                       ;vacío: nada que dibujar
        JE DI2_SKIP                      ;si son iguales, salta a DI2_SKIP
        SUB AL,'0'                       ;letra -> color 1..3
        CALL FILL_RECT                   ;un bloque de 2 x 2
    DI2_SKIP:
        ADD CX,2                         ;siguiente bloque: a la derecha...
        CMP SPR_MIRROR,0                 ;compara SPR_MIRROR con 0
        JE DI2_STEP_DONE                 ;si son iguales, salta a DI2_STEP_DONE
        SUB CX,4                         ;...o a la izquierda si va en espejo
    DI2_STEP_DONE:
        DEC BP                           ;BP = BP - 1
        JNZ DI2_NEXT_BLOCK               ;si no es cero, salta a DI2_NEXT_BLOCK
        ADD DX,2                         ;siguiente fila
        DEC ICON_ROWS_LEFT               ;ICON_ROWS_LEFT = ICON_ROWS_LEFT - 1
        JNZ DI2_NEXT_ROW                 ;si no es cero, salta a DI2_NEXT_ROW
        POP BP                           ;restaura BP
        POP DI                           ;restaura DI
        POP SI                           ;restaura SI
        POP DX                           ;restaura DX
        POP CX                           ;restaura CX
        POP BX                           ;restaura BX
        POP AX                           ;restaura AX
        RET                              ;regresa a quien la llamó
    DRAW_ICON_2X ENDP

;-----------------------------------------------------------------------------
; TEXT_LENGTH - cuenta las letras de un texto
;   ENTRADA: SI -> texto que termina en '$'      SALIDA: CX = número de letras
;-----------------------------------------------------------------------------
    TEXT_LENGTH PROC NEAR                ;ENTRADA: SI -> texto   SALIDA: CX = largo
        PUSH SI                          ;guarda SI
        XOR CX,CX                        ;todavía ninguna letra
    TL_COUNT:
        CMP BYTE PTR [SI],'$'            ;¿fin del texto?
        JE TL_DONE                       ;si son iguales, salta a TL_DONE
        INC CX                           ;una letra más
        INC SI                           ;SI = SI + 1
        JMP TL_COUNT                     ;salta a TL_COUNT
    TL_DONE:
        POP SI                           ;restaura SI
        RET                              ;regresa a quien la llamó
    TEXT_LENGTH ENDP

;-----------------------------------------------------------------------------
; DRAW_TITLE_WITH_LINES - un texto centrado en una fila, con una línea amarilla
;   (28 x 2 píxeles) a cada lado: "---- TEXTO ----"
;   ENTRADA: SI -> texto, DH = fila, BL = color del texto
;-----------------------------------------------------------------------------
    DRAW_TITLE_WITH_LINES PROC NEAR      ;ENTRADA: SI -> texto, DH = fila, BL = color
        PUSH AX                          ;guarda AX
        PUSH BX                          ;guarda BX
        PUSH CX                          ;guarda CX
        PUSH DX                          ;guarda DX
        PUSH SI                          ;guarda SI
        PUSH DI                          ;guarda DI
        CALL PRINT_CENTERED              ;el texto
        CALL TEXT_LENGTH                 ;CX = largo
        MOV AL,DH                        ;y de las líneas = fila * 8 + 3
        XOR AH,AH                        ;(en la mitad de las letras)
        MOV BX,8                         ;BX = 8
        MUL BX                           ;DX:AX = AX * BX
        ADD AX,3                         ;AX = AX + 3
        MOV DX,AX                        ;DX = AX
        MOV AX,40                        ;x del texto = (40 - largo) / 2
        SUB AX,CX                        ;* 8 (como PRINT_CENTERED)
        SHR AX,1                         ;AX = AX / 2
        MOV BX,8                         ;BX = 8
        PUSH DX                          ;guarda DX
        MUL BX                           ;DX:AX = AX * BX
        POP DX                           ;restaura DX
        MOV BX,AX                        ;BX = x del texto
        SHL CX,1                         ;CX = largo * 8 (ancho del texto)
        SHL CX,1                         ;CX = CX * 2
        SHL CX,1                         ;CX = CX * 2
        ADD CX,BX                        ;línea derecha: 8 píxeles después del texto
        ADD CX,8                         ;CX = CX + 8
        MOV SI,28                        ;28 x 2 píxeles
        MOV DI,2                         ;DI = 2
        MOV AL,COLOR_YELLOW              ;AL = COLOR_YELLOW
        CALL FILL_RECT                   ;rellena el rectángulo
        MOV CX,BX                        ;línea izquierda: 8 píxeles antes
        SUB CX,8+28                      ;CX = CX - 8+28
        CALL FILL_RECT                   ;rellena el rectángulo
        POP DI                           ;restaura DI
        POP SI                           ;restaura SI
        POP DX                           ;restaura DX
        POP CX                           ;restaura CX
        POP BX                           ;restaura BX
        POP AX                           ;restaura AX
        RET                              ;regresa a quien la llamó
    DRAW_TITLE_WITH_LINES ENDP

;-----------------------------------------------------------------------------
; LOAD_BIOS_FONT - copia las letras de la fuente 8x8 del BIOS (del
;   espacio a '_') a FONT_COPY. INT 10h AX=1130h da su dirección en
;   EGA/VGA (y DOSBox); un BIOS CGA ignora esa llamada y tiene la fuente
;   en F000:FA6E.
;-----------------------------------------------------------------------------
    LOAD_BIOS_FONT PROC NEAR
        PUSH AX                          ;guarda AX
        PUSH BX                          ;guarda BX
        PUSH CX                          ;guarda CX
        PUSH DX                          ;guarda DX
        PUSH SI                          ;guarda SI
        PUSH DI                          ;guarda DI
        PUSH BP                          ;guarda BP
        PUSH ES                          ;guarda ES
        MOV CX,FONT_SEG                  ;por defecto: F000:FA6E (CGA)
        MOV ES,CX                        ;ES = CX
        MOV BP,FONT_OFF                  ;BP = FONT_OFF
        MOV AX,1130h                     ;pide la información de la fuente
        MOV BH,03h                       ;BH = 3 -> la fuente 8x8
        INT 10h                          ;ES:BP -> la fuente
        MOV AX,ES                        ;AX:SI -> primer carácter que queremos
        MOV SI,BP                        ;SI = BP
        ADD SI,FONT_FIRST*8              ;SI = SI + FONT_FIRST*8
        PUSH DS                          ;ES = nuestro segmento de datos
        POP ES                           ;restaura ES
        MOV DI,OFFSET FONT_COPY          ;ES:DI -> FONT_COPY
        MOV CX,FONT_CHARS*8              ;64 caracteres x 8 bytes
        PUSH DS                          ;guarda DS
        MOV DS,AX                        ;DS:SI -> la fuente del BIOS
        CLD                              ;copia hacia adelante
        REP MOVSB                        ;copia CX bytes
        POP DS                           ;nuestro segmento de datos otra vez
        POP ES                           ;restaura ES
        POP BP                           ;restaura BP
        POP DI                           ;restaura DI
        POP SI                           ;restaura SI
        POP DX                           ;restaura DX
        POP CX                           ;restaura CX
        POP BX                           ;restaura BX
        POP AX                           ;restaura AX
        RET                              ;regresa a quien la llamó
    LOAD_BIOS_FONT ENDP

;-----------------------------------------------------------------------------
; DRAW_ITALIC_TEXT - un texto en letras itálicas grandes (la fuente del BIOS a
;   12 x 16 píxeles), centrado, en color 3 con una sombra en color 2
;   ENTRADA: SI -> texto, DX = primera línea
;-----------------------------------------------------------------------------
    DRAW_ITALIC_TEXT PROC NEAR           ;ENTRADA: SI -> texto, DX = y
        PUSH AX                          ;guarda AX
        PUSH BX                          ;guarda BX
        PUSH CX                          ;guarda CX
        PUSH DX                          ;guarda DX
        CALL LOAD_BIOS_FONT              ;letras del BIOS
        CALL TEXT_LENGTH                 ;centrado: x = 160 - largo * 6
        MOV AX,CX                        ;AX = CX
        MOV BX,ITALIC_W/2                ;BX = ITALIC_W/2
        PUSH DX                          ;guarda DX
        MUL BX                           ;DX:AX = AX * BX
        POP DX                           ;restaura DX
        MOV BX,160                       ;BX = 160
        SUB BX,AX                        ;BX = BX - AX
        MOV ITALIC_X0,BX                 ;ITALIC_X0 = BX
        MOV ITALIC_Y,DX                  ;ITALIC_Y = DX
        DEC ITALIC_X0                    ;la sombra: 1 a la izquierda, 1 abajo
        INC ITALIC_Y                     ;ITALIC_Y = ITALIC_Y + 1
        MOV ITALIC_COLOR,COLOR_RED       ;ITALIC_COLOR = COLOR_RED
        CALL DRAW_ITALIC_PASS            ;llama a DRAW_ITALIC_PASS
        INC ITALIC_X0                    ;las letras, encima
        DEC ITALIC_Y                     ;ITALIC_Y = ITALIC_Y - 1
        MOV ITALIC_COLOR,COLOR_YELLOW    ;ITALIC_COLOR = COLOR_YELLOW
        CALL DRAW_ITALIC_PASS            ;llama a DRAW_ITALIC_PASS
        POP DX                           ;restaura DX
        POP CX                           ;restaura CX
        POP BX                           ;restaura BX
        POP AX                           ;restaura AX
        RET                              ;regresa a quien la llamó
    DRAW_ITALIC_TEXT ENDP

;-----------------------------------------------------------------------------
; DRAW_ITALIC_PASS - dibuja el texto itálico una vez, línea por línea: cada fila
;   de una letra mide 2 líneas, cada columna 1 o 2 píxeles de ancho
;   (ITALIC_COL_X / ITALIC_COL_W), y las líneas de arriba se corren a la
;   derecha (hasta 3 píxeles), así las letras se inclinan hacia adelante
;   ENTRADA: SI -> texto, ITALIC_X0, ITALIC_Y, ITALIC_COLOR
;-----------------------------------------------------------------------------
    DRAW_ITALIC_PASS PROC NEAR           ;ENTRADA: SI -> texto
        PUSH SI                          ;guarda SI
        MOV ITALIC_LINE,0                ;primera línea
    DIP_NEXT_LINE:
        MOV AX,ITALIC_LINES-1            ;corrimiento = (15 - línea) / 4
        SUB AX,ITALIC_LINE               ;AX = AX - ITALIC_LINE
        SHR AX,1                         ;AX = AX / 2
        SHR AX,1                         ;AX = AX / 2
        ADD AX,ITALIC_X0                 ;AX = AX + ITALIC_X0
        MOV ITALIC_CHAR_X,AX             ;x de la primera letra
        MOV ITALIC_PTR,SI                ;primera letra
    DIP_NEXT_CHAR:
        MOV BX,ITALIC_PTR                ;siguiente letra
        MOV AL,[BX]                      ;AL = [BX]
        CMP AL,'$'                       ;¿fin del texto?
        JE DIP_LINE_DONE                 ;si son iguales, salta a DIP_LINE_DONE
        SUB AL,FONT_FIRST                ;BX -> su letra en FONT_COPY:
        XOR AH,AH                        ;(carácter - 32) * 8
        MOV CL,3                         ;CL = 3
        SHL AX,CL                        ;AX = AX * 2
        MOV BX,ITALIC_LINE               ;+ fila (línea / 2)
        SHR BX,1                         ;BX = BX / 2
        ADD BX,AX                        ;BX = BX + AX
        MOV AL,FONT_COPY[BX]             ;bits de esta fila (bit 7 = izquierda)
        MOV ITALIC_BITS,AL               ;ITALIC_BITS = AL
        XOR BX,BX                        ;BX = columna 0..7
    DIP_NEXT_COL:
        TEST ITALIC_BITS,80h             ;¿esta columna está encendida?
        JZ DIP_SKIP                      ;si es cero, salta a DIP_SKIP
        MOV AL,ITALIC_COL_X[BX]          ;x = x de la letra + inicio de la columna
        XOR AH,AH                        ;AH = 0
        ADD AX,ITALIC_CHAR_X             ;AX = AX + ITALIC_CHAR_X
        MOV CX,AX                        ;CX = AX
        MOV AL,ITALIC_COL_W[BX]          ;ancho de la columna (1 o 2)
        XOR AH,AH                        ;AH = 0
        PUSH SI                          ;guarda SI
        MOV SI,AX                        ;SI = AX
        MOV DX,ITALIC_Y                  ;y = primera línea + línea
        ADD DX,ITALIC_LINE               ;DX = DX + ITALIC_LINE
        MOV DI,1                         ;1 línea de alto
        MOV AL,ITALIC_COLOR              ;AL = ITALIC_COLOR
        CALL FILL_RECT                   ;rellena el rectángulo
        POP SI                           ;restaura SI
    DIP_SKIP:
        SHL ITALIC_BITS,1                ;siguiente columna
        INC BX                           ;BX = BX + 1
        CMP BX,8                         ;compara BX con 8
        JB DIP_NEXT_COL                  ;si es menor, salta a DIP_NEXT_COL
        ADD ITALIC_CHAR_X,ITALIC_W       ;siguiente letra, 12 píxeles más allá
        INC ITALIC_PTR                   ;ITALIC_PTR = ITALIC_PTR + 1
        JMP DIP_NEXT_CHAR                ;salta a DIP_NEXT_CHAR
    DIP_LINE_DONE:
        INC ITALIC_LINE                  ;siguiente línea
        CMP ITALIC_LINE,ITALIC_LINES     ;¿ya van las 16 líneas?
        JAE DIP_DONE                     ;si es mayor o igual, salta a DIP_DONE
        JMP DIP_NEXT_LINE                ;(demasiado lejos para un salto condicional)
    DIP_DONE:
        POP SI                           ;restaura SI
        RET                              ;regresa a quien la llamó
    DRAW_ITALIC_PASS ENDP

;-----------------------------------------------------------------------------
; DRAW_TIP_LINE - un consejo de la tarjeta de nivel: un ícono y un texto en dos
;   colores ("APPLE:" en rojo, " WIDE" en verde), centrado en una fila
;   ENTRADA: SI -> su fila en CARD_TIPS, DH = fila
;-----------------------------------------------------------------------------
    DRAW_TIP_LINE PROC NEAR              ;ENTRADA: SI -> consejo, DH = fila
        PUSH AX                          ;guarda AX
        PUSH BX                          ;guarda BX
        PUSH CX                          ;guarda CX
        PUSH DX                          ;guarda DX
        PUSH SI                          ;guarda SI
        PUSH DI                          ;guarda DI
        MOV DI,SI                        ;DI -> el consejo
        MOV SI,[DI+6]                    ;largo de ambos textos
        CALL TEXT_LENGTH                 ;llama a TEXT_LENGTH
        MOV BX,CX                        ;BX = CX
        MOV SI,[DI+10]                   ;SI = [DI+10]
        CALL TEXT_LENGTH                 ;llama a TEXT_LENGTH
        ADD BX,CX                        ;BX = largo total
        MOV DL,40                        ;columna = (40 - largo) / 2 + 1
        SUB DL,BL                        ;(una columna más para el ícono)
        SHR DL,1                         ;DL = DL / 2
        INC DL                           ;DL = DL + 1
        MOV AL,DL                        ;x del texto = columna * 8
        XOR AH,AH                        ;AH = 0
        MOV CL,3                         ;CL = 3
        SHL AX,CL                        ;AX = AX * 2
        MOV TIP_X,AX                     ;TIP_X = AX

        PUSH DX                          ;el ícono, 6 píxeles antes del texto
        MOV AX,[DI+2]                    ;ancho
        MOV SPR_W,AX                     ;SPR_W = AX
        MOV CX,TIP_X                     ;CX = TIP_X
        SUB CX,6                         ;CX = CX - 6
        SUB CX,AX                        ;CX = CX - AX
        MOV AX,[DI+4]                    ;alto
        MOV SPR_H,AX                     ;SPR_H = AX
        MOV BX,8                         ;centrado en la fila:
        SUB BX,AX                        ;y = fila * 8 + (8 - alto) / 2
        SAR BX,1                         ;BX con signo = BX / 2^1
        MOV AL,DH                        ;AL = DH
        XOR AH,AH                        ;AH = 0
        SHL AX,1                         ;AX = AX * 2
        SHL AX,1                         ;AX = AX * 2
        SHL AX,1                         ;AX = AX * 2
        ADD AX,BX                        ;AX = AX + BX
        MOV DX,AX                        ;DX = AX
        MOV SPR_MODE,SPRITE_TRANSPARENT  ;SPR_MODE = SPRITE_TRANSPARENT
        MOV SPR_MIRROR,0                 ;SPR_MIRROR = 0
        MOV SI,[DI]                      ;el ícono
        CALL DRAW_SPRITE                 ;dibuja el sprite
        POP DX                           ;restaura DX

        MOV SI,[DI+6]                    ;primer texto, primer color
        MOV BL,[DI+8]                    ;BL = [DI+8]
        CALL PRINT_STRING                ;escribe el texto
        CALL TEXT_LENGTH                 ;segundo texto justo después
        ADD DL,CL                        ;DL = DL + CL
        MOV SI,[DI+10]                   ;SI = [DI+10]
        MOV BL,[DI+12]                   ;BL = [DI+12]
        CALL PRINT_STRING                ;escribe el texto
        POP DI                           ;restaura DI
        POP SI                           ;restaura SI
        POP DX                           ;restaura DX
        POP CX                           ;restaura CX
        POP BX                           ;restaura BX
        POP AX                           ;restaura AX
        RET                              ;regresa a quien la llamó
    DRAW_TIP_LINE ENDP

;=============================================================================
;  PANTALLA DE TÍTULO Y MENÚS (paleta CGA 0: 1 verde, 2 rojo, 3 café)
;=============================================================================

;-----------------------------------------------------------------------------
; SHOW_SPLASH_SCREEN - pantalla de título con la paleta CGA 0 brillante (verde
;   claro, rojo claro, amarillo): filas de ladrillos, el gran ARKANOID en
;   perspectiva, "- 8086 ASSEMBLY EDITION -" y "> PRESS ANY KEY <". Luego
;   suena la música del título mientras una pelota rebota por la pantalla,
;   hasta que se presiona una tecla.
;-----------------------------------------------------------------------------
    SHOW_SPLASH_SCREEN PROC NEAR         ;logo grande + pelota que rebota
        CALL CLEAR_SCREEN                ;modo 04h
        MOV CL,BRIGHT                    ;fondo negro, paleta 0 brillante:
        MOV CH,00h                       ;verde claro, rojo claro, amarillo
        CALL SET_PALETTE                 ;pone los colores CGA
        CALL DRAW_MENU_DECORATION        ;filas de ladrillos
        MOV SI,OFFSET LOGO_TITLE         ;ARKANOID en perspectiva
        CALL DRAW_LOGO                   ;llama a DRAW_LOGO

        MOV SI,OFFSET TEXT_SUB_8086      ;"8086" en rojo...
        MOV DH,12                        ;(fila 12, columna 10)
        MOV DL,10                        ;DL = 10
        MOV BL,COLOR_RED                 ;BL = COLOR_RED
        CALL PRINT_STRING                ;escribe el texto
        MOV SI,OFFSET TEXT_SUB_EDITION   ;..."ASSEMBLY EDITION" en verde
        MOV DL,15                        ;DL = 15
        MOV BL,COLOR_GREEN               ;BL = COLOR_GREEN
        CALL PRINT_STRING                ;escribe el texto
        MOV AL,COLOR_YELLOW              ;una línea amarilla a cada lado
        MOV SI,28                        ;(28 x 2 píxeles, en la mitad de
        MOV DI,2                         ; la fila de texto: y = 99)
        MOV DX,99                        ;DX = 99
        MOV CX,44                        ;izquierda: x = 44..71
        CALL FILL_RECT                   ;rellena el rectángulo
        MOV CX,256                       ;derecha: x = 256..283
        CALL FILL_RECT                   ;rellena el rectángulo

        MOV SPR_W,3                      ;los triángulos amarillos a
        MOV SPR_H,5                      ;ambos lados de "PRESS ANY KEY"
        MOV SPR_MODE,SPRITE_TRANSPARENT  ;SPR_MODE = SPRITE_TRANSPARENT
        MOV SI,OFFSET POINTER_SPRITE     ;SI = OFFSET POINTER_SPRITE
        MOV SPR_MIRROR,0                 ;la izquierda apunta a la derecha
        MOV CX,97                        ;CX = 97
        MOV DX,145                       ;DX = 145
        CALL DRAW_SPRITE                 ;dibuja el sprite
        MOV SPR_MIRROR,1                 ;la derecha apunta a la izquierda
        MOV CX,212                       ;CX = 212
        CALL DRAW_SPRITE                 ;dibuja el sprite
        MOV SI,OFFSET MUSIC_TITLE        ;música del título (suena mientras
        CALL START_MUSIC                 ;rebota la pelota, y en el menú)

        MOV BALL_X,150                   ;una pelota rebota encima de todo
        MOV BALL_Y,140                   ;(XOR: nunca daña el logo)
        MOV BALL_VELOCITY_X,4            ;BALL_VELOCITY_X = 4
        MOV BALL_VELOCITY_Y,-3           ;BALL_VELOCITY_Y = -3
        MOV MENU_TICKS,0                 ;MENU_TICKS = 0
        CALL DRAW_SPLASH_BALL            ;la dibuja la primera vez
        CALL FLUSH_KEYBOARD              ;olvida las teclas viejas
    SS_LOOP:
        CALL WAIT_NEXT_TICK              ;un paso cada 55 ms
        CALL MUSIC_TICK                  ;siguiente paso de la música
        INC MENU_TICKS                   ;MENU_TICKS = MENU_TICKS + 1
        CALL DRAW_SPLASH_BALL            ;borra (XOR)
        CALL BLINK_PRESS_KEY             ;"PRESS ANY KEY" encendido / apagado
        CALL MOVE_SPLASH_BALL            ;posición nueva
        CALL DRAW_SPLASH_BALL            ;dibuja (XOR)
        MOV AH,01h                       ;¿alguna tecla?
        INT 16h                          ;servicio 16h del BIOS
        JZ SS_LOOP                       ;no -> sigue animando
        MOV AH,00h                       ;sí -> la lee
        INT 16h                          ;(la música sigue en el menú)
        RET                              ;regresa a quien la llamó
    SHOW_SPLASH_SCREEN ENDP

;-----------------------------------------------------------------------------
; DRAW_LOGO - una palabra grande en perspectiva (ARKANOID, DON'T BE, AFRAID o
;   LEVEL n). Las letras negritas de LOGO_FONT (6 x 7) se dibujan línea por línea:
;   cada fila de la fuente mide LOGO_ROW_H líneas, y cada línea es un poco
;   más ancha que la de arriba, así la palabra parece parada en el piso
;   frente a ti. El primer tercio de las líneas es color 3 (amarillo), el
;   segundo color 2 (rojo) y el último color 1 (verde) con franjas negras.
;   Primero se dibuja una sombra en color 2, un poco a la izquierda y abajo.
;   Una palabra animada aparece línea por línea con un tono que sube.
;   ENTRADA: SI -> tabla de la palabra (LOGO_TITLE, LOGO_DONT_BE, ...)
;-----------------------------------------------------------------------------
    DRAW_LOGO PROC NEAR                  ;ENTRADA: SI -> tabla de la palabra
        MOV AX,[SI]                      ;copia la tabla de la palabra
        MOV LOGO_TEXT_PTR,AX             ;LOGO_TEXT_PTR = AX
        MOV AX,[SI+2]                    ;primera línea
        MOV LOGO_TOP,AX                  ;LOGO_TOP = AX
        MOV AX,[SI+4]                    ;líneas por fila de la fuente
        MOV LOGO_ROW_H,AX                ;LOGO_ROW_H = AX
        MOV AX,[SI+6]                    ;ancho de una columna en la línea 0
        MOV LOGO_W16_FIRST,AX            ;LOGO_W16_FIRST = AX
        MOV AX,[SI+8]                    ;crecimiento
        MOV LOGO_GROW,AX                 ;LOGO_GROW = AX
        MOV AX,[SI+10]                   ;¿animada?
        MOV LOGO_ANIMATE,AX              ;LOGO_ANIMATE = AX
        MOV AX,[SI+12]                   ;sombra
        MOV LOGO_SHADOW_X,AX             ;LOGO_SHADOW_X = AX
        MOV AX,[SI+14]                   ;AX = [SI+14]
        MOV LOGO_SHADOW_Y,AX             ;LOGO_SHADOW_Y = AX

        MOV AX,LOGO_ROW_H                ;líneas = 7 * líneas por fila
        MOV BX,7                         ;BX = 7
        MUL BX                           ;DX:AX = AX * BX
        MOV LOGO_LINES,AX                ;LOGO_LINES = AX
        MOV BL,3                         ;las tres franjas de color:
        DIV BL                           ;AL = líneas / 3
        XOR AH,AH                        ;AH = 0
        MOV LOGO_YELLOW_END,AX           ;primer tercio: amarillo
        SHL AX,1                         ;AX = AX * 2
        MOV LOGO_RED_END,AX              ;segundo tercio: rojo

        MOV SI,LOGO_TEXT_PTR             ;busca la letra de la fuente de cada carácter
        XOR DI,DI                        ;DI = letra * 2
    DLG_FIND:
        MOV AL,[SI]                      ;AL = letra
        CMP AL,'$'                       ;¿fin de la palabra?
        JE DLG_FOUND_ALL                 ;si son iguales, salta a DLG_FOUND_ALL
        CALL FIND_LOGO_GLYPH             ;BX -> sus 7 filas
        MOV LOGO_GLYPHS[DI],BX           ;LOGO_GLYPHS[DI] = BX
        INC SI                           ;siguiente letra
        ADD DI,2                         ;DI = DI + 2
        CMP DI,LOGO_MAX_LETTERS*2        ;(8 letras como máximo)
        JB DLG_FIND                      ;si es menor, salta a DLG_FIND
    DLG_FOUND_ALL:
        SHR DI,1                         ;número de letras
        MOV LOGO_LETTERS,DI              ;LOGO_LETTERS = DI
        MOV AX,DI                        ;columnas de la fuente = letras * 7 - 1
        MOV BX,7                         ;(6 columnas + 1 columna vacía
        MUL BX                           ; entre letras)
        DEC AX                           ;AX = AX - 1
        MOV LOGO_COLS,AX                 ;LOGO_COLS = AX

        MOV LOGO_LINE,0                  ;la dibuja línea por línea
    DLG_NEXT_LINE:
        CMP LOGO_ANIMATE,0               ;animada: tono que sube
        JE DLG_DRAW                      ;si son iguales, salta a DLG_DRAW
        MOV AX,LOGO_LINE                 ;divisor = 4000 - línea * 60
        MOV BX,LOGO_TONE_STEP            ;BX = LOGO_TONE_STEP
        MUL BX                           ;DX:AX = AX * BX
        MOV BX,LOGO_TONE_FIRST           ;BX = LOGO_TONE_FIRST
        SUB BX,AX                        ;BX = BX - AX
        MOV AX,BX                        ;AX = BX
        CALL START_TONE                  ;empieza el tono
    DLG_DRAW:
        MOV LOGO_COLOR,COLOR_RED         ;la sombra de esta línea
        MOV CX,LOGO_SHADOW_X             ;CX = LOGO_SHADOW_X
        MOV DX,LOGO_SHADOW_Y             ;DX = LOGO_SHADOW_Y
        CALL DRAW_LOGO_LINE              ;llama a DRAW_LOGO_LINE
        CALL SET_LOGO_COLOR              ;la línea misma, sobre la sombra
        XOR CX,CX                        ;(sin corrimiento)
        XOR DX,DX                        ;DX = 0
        CALL DRAW_LOGO_LINE              ;llama a DRAW_LOGO_LINE

        CMP LOGO_ANIMATE,0               ;animada: una espera corta cada
        JE DLG_NO_WAIT                   ;2 líneas (crece en ~1 segundo)
        TEST LOGO_LINE,1                 ;prueba el bit 1 de LOGO_LINE
        JZ DLG_NO_WAIT                   ;si es cero, salta a DLG_NO_WAIT
        MOV CX,1                         ;CX = 1
        CALL DELAY_TICKS                 ;espera CX tics
    DLG_NO_WAIT:
        INC LOGO_LINE                    ;siguiente línea
        MOV AX,LOGO_LINE                 ;AX = LOGO_LINE
        CMP AX,LOGO_LINES                ;compara AX con LOGO_LINES
        JB DLG_NEXT_LINE                 ;si es menor, salta a DLG_NEXT_LINE
        CMP LOGO_ANIMATE,0               ;fin del tono
        JE DLG_DONE                      ;si son iguales, salta a DLG_DONE
        CALL SPEAKER_OFF                 ;silencio
    DLG_DONE:
        RET                              ;regresa a quien la llamó
    DRAW_LOGO ENDP

;-----------------------------------------------------------------------------
; SET_LOGO_COLOR - color de la línea actual del logo: amarillo arriba, rojo
;   en el medio y verde abajo, donde una de cada tres líneas es negra
;   (franjas; solo en las palabras grandes)
;-----------------------------------------------------------------------------
    SET_LOGO_COLOR PROC NEAR
        MOV AX,LOGO_LINE                 ;AX = línea
        MOV LOGO_COLOR,COLOR_YELLOW      ;parte de arriba
        CMP AX,LOGO_YELLOW_END           ;compara AX con LOGO_YELLOW_END
        JB SLC_DONE                      ;si es menor, salta a SLC_DONE
        MOV LOGO_COLOR,COLOR_RED         ;parte del medio
        CMP AX,LOGO_RED_END              ;compara AX con LOGO_RED_END
        JB SLC_DONE                      ;si es menor, salta a SLC_DONE
        MOV LOGO_COLOR,COLOR_GREEN       ;parte de abajo, con franjas:
        CMP LOGO_ROW_H,4                 ;(no en las palabras pequeñas:
        JB SLC_DONE                      ; perderían demasiadas líneas)
        SUB AX,LOGO_RED_END              ;AX = línea dentro de la parte verde
        MOV BL,3                         ;AH = AX mod 3
        DIV BL                           ;AL = AX / BL, AH = residuo
        CMP AH,2                         ;una de cada tres líneas...
        JNE SLC_DONE                     ;si no son iguales, salta a SLC_DONE
        MOV LOGO_COLOR,COLOR_BLACK       ;...es negra
    SLC_DONE:
        RET                              ;regresa a quien la llamó
    SET_LOGO_COLOR ENDP

;-----------------------------------------------------------------------------
; DRAW_LOGO_LINE - una línea del logo: por cada columna de la fuente encendida
;   en esta fila se dibuja un pedazo de línea horizontal. El ancho de una
;   columna es LOGO_W16 / 16 píxeles (crece línea por línea) y la palabra se
;   centra en la pantalla.
;   ENTRADA: CX = corrimiento en x, DX = corrimiento en y, LOGO_LINE, LOGO_COLOR
;-----------------------------------------------------------------------------
    DRAW_LOGO_LINE PROC NEAR             ;ENTRADA: CX = corrimiento x, DX = corrimiento y
        MOV AX,LOGO_LINE                 ;y = arriba + línea + corrimiento
        ADD AX,LOGO_TOP                  ;AX = AX + LOGO_TOP
        ADD AX,DX                        ;AX = AX + DX
        MOV LOGO_Y,AX                    ;LOGO_Y = AX
        MOV AX,LOGO_LINE                 ;ancho de una columna de la fuente:
        PUSH CX                          ;W16 = primera + línea / 2^crecimiento
        MOV CX,LOGO_GROW                 ;(en 1/16 de píxel)
        SHR AX,CL                        ;AX = AX / 2
        POP CX                           ;restaura CX
        ADD AX,LOGO_W16_FIRST            ;AX = AX + LOGO_W16_FIRST
        MOV LOGO_W16,AX                  ;LOGO_W16 = AX
        MUL LOGO_COLS                    ;la mitad del ancho de la palabra:
        PUSH CX                          ;AX = columnas * W16 / 16 / 2
        MOV CL,5                         ;CL = 5
        SHR AX,CL                        ;AX = AX / 2
        POP CX                           ;restaura CX
        MOV BX,160                       ;extremo izquierdo = 160 - mitad + corrimiento x
        SUB BX,AX                        ;(centrada en la pantalla)
        ADD BX,CX                        ;BX = BX + CX
        MOV LOGO_X0,BX                   ;LOGO_X0 = BX
        MOV AX,LOGO_LINE                 ;fila de la fuente = línea / líneas
        MOV BX,LOGO_ROW_H                ;por fila
        DIV BL                           ;AL = fila (0..6)
        XOR AH,AH                        ;AH = 0
        MOV LOGO_FONT_ROW,AX             ;LOGO_FONT_ROW = AX
        MOV LOGO_ACC,0                   ;empieza en el extremo izquierdo de la palabra

        XOR DI,DI                        ;DI = letra * 2
    DLL_NEXT_LETTER:
        MOV BX,LOGO_GLYPHS[DI]           ;bits de esta fila de la letra
        ADD BX,LOGO_FONT_ROW             ;BX = BX + LOGO_FONT_ROW
        MOV AL,[BX]                      ;AL = [BX]
        MOV LOGO_BITS,AL                 ;(bit 5 = columna izquierda)
        MOV BP,LOGO_GLYPH_W              ;6 columnas por letra
    DLL_NEXT_COL:
        MOV AX,LOGO_ACC                  ;inicio de la columna = ACC / 16
        MOV CL,4                         ;CL = 4
        SHR AX,CL                        ;AX = AX / 2
        MOV CX,AX                        ;CX = inicio
        MOV AX,LOGO_W16                  ;fin = (ACC + W16) / 16
        ADD LOGO_ACC,AX                  ;LOGO_ACC = LOGO_ACC + AX
        MOV AX,LOGO_ACC                  ;AX = LOGO_ACC
        PUSH CX                          ;guarda CX
        MOV CL,4                         ;CL = 4
        SHR AX,CL                        ;AX = fin
        POP CX                           ;restaura CX
        TEST LOGO_BITS,20h               ;¿esta columna de la letra está encendida?
        JZ DLL_SKIP                      ;si es cero, salta a DLL_SKIP
        MOV SI,AX                        ;ancho = fin - inicio
        SUB SI,CX                        ;SI = SI - CX
        JZ DLL_SKIP                      ;si es cero, salta a DLL_SKIP
        ADD CX,LOGO_X0                   ;x en la pantalla
        MOV DX,LOGO_Y                    ;y en la pantalla
        MOV AL,LOGO_COLOR                ;AL = LOGO_COLOR
        PUSH DI                          ;guarda DI
        MOV DI,1                         ;1 línea de alto
        CALL FILL_RECT                   ;un pedazo de la línea
        POP DI                           ;restaura DI
    DLL_SKIP:
        SHL LOGO_BITS,1                  ;siguiente columna de la letra
        DEC BP                           ;BP = BP - 1
        JNZ DLL_NEXT_COL                 ;si no es cero, salta a DLL_NEXT_COL
        MOV AX,LOGO_W16                  ;una columna vacía entre letras
        ADD LOGO_ACC,AX                  ;LOGO_ACC = LOGO_ACC + AX
        ADD DI,2                         ;siguiente letra
        MOV AX,LOGO_LETTERS              ;AX = LOGO_LETTERS
        SHL AX,1                         ;AX = AX * 2
        CMP DI,AX                        ;compara DI con AX
        JB DLL_NEXT_LETTER               ;si es menor, salta a DLL_NEXT_LETTER
        RET                              ;regresa a quien la llamó
    DRAW_LOGO_LINE ENDP

;-----------------------------------------------------------------------------
; FIND_LOGO_GLYPH - busca un carácter en la fuente negrita del logo
;   ENTRADA: AL = carácter     SALIDA: BX -> sus 7 filas (LOGO_BLANK si falta)
;-----------------------------------------------------------------------------
    FIND_LOGO_GLYPH PROC NEAR            ;ENTRADA: AL = carácter
        MOV BX,OFFSET LOGO_FONT          ;primera letra
    FG_NEXT:
        CMP BYTE PTR [BX],0              ;¿fin de la fuente?
        JE FG_MISSING                    ;si son iguales, salta a FG_MISSING
        CMP [BX],AL                      ;¿es nuestro carácter?
        JE FG_FOUND                      ;si son iguales, salta a FG_FOUND
        ADD BX,8                         ;siguiente letra (8 bytes)
        JMP FG_NEXT                      ;salta a FG_NEXT
    FG_FOUND:
        INC BX                           ;BX -> las 7 filas
        RET                              ;regresa a quien la llamó
    FG_MISSING:
        MOV BX,OFFSET LOGO_BLANK         ;no está en la fuente: letra vacía
        RET                              ;regresa a quien la llamó
    FIND_LOGO_GLYPH ENDP

;-----------------------------------------------------------------------------
; BLINK_PRESS_KEY - "PRESS ANY KEY" se muestra 8 tics y se oculta 8 tics
;-----------------------------------------------------------------------------
    BLINK_PRESS_KEY PROC NEAR            ;"PRESS ANY KEY" encendido y apagado
        TEST MENU_TICKS,7                ;solo cada 8 tics
        JNZ BPK_DONE                     ;si no es cero, salta a BPK_DONE
        MOV SI,OFFSET TEXT_PRESS_KEY     ;muestra el texto...
        TEST MENU_TICKS,8                ;prueba el bit 8 de MENU_TICKS
        JZ BPK_SHOW                      ;si es cero, salta a BPK_SHOW
        MOV SI,OFFSET TEXT_PRESS_CLEAR   ;...o espacios
    BPK_SHOW:
        MOV DH,18                        ;fila 18, columna 13
        MOV DL,13                        ;DL = 13
        MOV BL,COLOR_RED                 ;BL = COLOR_RED
        CALL PRINT_STRING                ;escribe el texto
    BPK_DONE:
        RET                              ;regresa a quien la llamó
    BLINK_PRESS_KEY ENDP

;-----------------------------------------------------------------------------
; MOVE_SPLASH_BALL - la pelota del título rebota en los 4 bordes de la pantalla
;-----------------------------------------------------------------------------
    MOVE_SPLASH_BALL PROC NEAR           ;rebota en los bordes de la pantalla
        MOV AX,BALL_VELOCITY_X           ;x = x + vx
        ADD BALL_X,AX                    ;BALL_X = BALL_X + AX
        CMP BALL_X,0                     ;¿borde izquierdo?
        JL MSB_FLIP_X                    ;si es menor (con signo), salta a MSB_FLIP_X
        CMP BALL_X,320-BALL_SIZE         ;¿borde derecho?
        JLE MSB_MOVE_Y                   ;si es menor o igual (con signo), salta a MSB_MOVE_Y
    MSB_FLIP_X:
        NEG BALL_VELOCITY_X              ;rebote: invierte vx
        MOV AX,BALL_VELOCITY_X           ;y vuelve dentro de la pantalla
        ADD BALL_X,AX                    ;BALL_X = BALL_X + AX
        ADD BALL_X,AX                    ;BALL_X = BALL_X + AX
    MSB_MOVE_Y:
        MOV AX,BALL_VELOCITY_Y           ;y = y + vy
        ADD BALL_Y,AX                    ;BALL_Y = BALL_Y + AX
        CMP BALL_Y,0                     ;¿borde de arriba?
        JL MSB_FLIP_Y                    ;si es menor (con signo), salta a MSB_FLIP_Y
        CMP BALL_Y,200-BALL_SIZE         ;¿borde de abajo?
        JLE MSB_DONE                     ;si es menor o igual (con signo), salta a MSB_DONE
    MSB_FLIP_Y:
        NEG BALL_VELOCITY_Y              ;rebote: invierte vy
        MOV AX,BALL_VELOCITY_Y           ;y vuelve dentro de la pantalla
        ADD BALL_Y,AX                    ;BALL_Y = BALL_Y + AX
        ADD BALL_Y,AX                    ;BALL_Y = BALL_Y + AX
    MSB_DONE:
        RET                              ;regresa a quien la llamó
    MOVE_SPLASH_BALL ENDP

;-----------------------------------------------------------------------------
; DRAW_SPLASH_BALL - pelota redonda en modo XOR (la dibuja o la borra)
;-----------------------------------------------------------------------------
    DRAW_SPLASH_BALL PROC NEAR           ;pelota redonda en modo XOR
        MOV AL,COLOR_BROWN OR XOR_PIXEL  ;3 rectángulos que no se enciman
        MOV CX,BALL_X                    ;(un píxel dibujado dos veces en XOR
        INC CX                           ;desaparecería)
        MOV DX,BALL_Y                    ;DX = BALL_Y
        MOV SI,BALL_SIZE-2               ;arriba: 2 x 1
        MOV DI,1                         ;DI = 1
        CALL FILL_RECT                   ;rellena el rectángulo
        DEC CX                           ;medio: 4 x 2
        INC DX                           ;DX = DX + 1
        MOV SI,BALL_SIZE                 ;SI = BALL_SIZE
        MOV DI,BALL_SIZE-2               ;DI = BALL_SIZE-2
        CALL FILL_RECT                   ;rellena el rectángulo
        INC CX                           ;abajo: 2 x 1
        ADD DX,BALL_SIZE-2               ;DX = DX + BALL_SIZE-2
        MOV SI,BALL_SIZE-2               ;SI = BALL_SIZE-2
        MOV DI,1                         ;DI = 1
        CALL FILL_RECT                   ;rellena el rectángulo
        RET                              ;regresa a quien la llamó
    DRAW_SPLASH_BALL ENDP

;-----------------------------------------------------------------------------
; DRAW_MAIN_MENU - título, "DON'T BE AFRAID", opciones, récord y el gato
;   que persigue a un ratón. Espera S (jugar) o E / ESC (salir).
;-----------------------------------------------------------------------------
    DRAW_MAIN_MENU PROC NEAR
        CMP MUSIC_START,OFFSET MUSIC_TITLE ;¿ya suena la música del título?
        JE MM_MUSIC_ON                   ;(viene de la pantalla de título)
        MOV SI,OFFSET MUSIC_TITLE        ;no: la empieza
        CALL START_MUSIC                 ;llama a START_MUSIC
    MM_MUSIC_ON:
        CALL CLEAR_SCREEN                ;modo 04h
        MOV CL,BRIGHT                    ;fondo negro, paleta 0 brillante:
        MOV CH,00h                       ;verde claro, rojo claro, amarillo
        CALL SET_PALETTE                 ;pone los colores CGA
        CALL DRAW_STARS                  ;estrellas en el fondo

        MOV SI,OFFSET TEXT_MENU_TITLE    ;"---- A R K A N O I D ----"
        MOV DH,1                         ;DH = 1
        MOV BL,COLOR_RED                 ;BL = COLOR_RED
        CALL DRAW_TITLE_WITH_LINES       ;llama a DRAW_TITLE_WITH_LINES
        MOV SI,OFFSET LOGO_DONT_BE       ;DON'T BE (pequeño, en perspectiva)
        CALL DRAW_LOGO                   ;llama a DRAW_LOGO
        MOV SI,OFFSET LOGO_AFRAID        ;AFRAID (grande, en perspectiva)
        CALL DRAW_LOGO                   ;llama a DRAW_LOGO
        MOV DI,OFFSET MENU_LAYOUT        ;opciones y controles
        CALL DRAW_MENU_LAYOUT            ;llama a DRAW_MENU_LAYOUT
        CALL DRAW_GRID_FLOOR             ;piso en perspectiva
        CALL DRAW_CAT                    ;el gato
        CALL DRAW_RAT                    ;y el ratón que persigue

        CALL FLUSH_KEYBOARD              ;olvida las teclas viejas
        MOV MENU_TICKS,0                 ;MENU_TICKS = 0
    MM_LOOP:
        CALL WAIT_NEXT_TICK              ;un paso cada 55 ms
        CALL MUSIC_TICK                  ;siguiente paso de la música
        INC MENU_TICKS                   ;MENU_TICKS = MENU_TICKS + 1
        CALL MOVE_RAT                    ;el ratón escapa (o salta)
        CALL MOVE_CAT                    ;el gato lo persigue
        CALL TWINKLE_STARS               ;parpadea una estrella
    MM_CHECK_KEY:
        MOV AH,01h                       ;¿alguna tecla?
        INT 16h                          ;servicio 16h del BIOS
        JZ MM_LOOP                       ;no -> sigue animando
        MOV AH,00h                       ;sí -> la lee
        INT 16h                          ;servicio 16h del BIOS
        CMP AL,KEY_ESC                   ;ESC = salir
        JE MM_EXIT                       ;si son iguales, salta a MM_EXIT
        OR AL,20h                        ;'S' o 's', 'E' o 'e'
        CMP AL,'s'                       ;compara AL con 's'
        JE MM_START                      ;si son iguales, salta a MM_START
        CMP AL,'e'                       ;compara AL con 'e'
        JE MM_EXIT                       ;si son iguales, salta a MM_EXIT
        JMP MM_LOOP                      ;otras teclas: se ignoran

    MM_START:
        CALL STOP_MUSIC                  ;se acaba la música del menú
        MOV SI,OFFSET MELODY_START       ;melodía corta
        CALL PLAY_MELODY                 ;toca la melodía
        CALL START_NEW_GAME              ;nivel 1
        MOV CURRENT_SCENE,SCENE_GAME     ;ahora juega el bucle principal
        MOV GAME_ACTIVE,1                ;GAME_ACTIVE = 1
        RET                              ;regresa a quien la llamó

    MM_EXIT:
        CALL STOP_MUSIC                  ;silencio
        MOV EXITING_GAME,1               ;el bucle principal termina el programa
        RET                              ;regresa a quien la llamó
    DRAW_MAIN_MENU ENDP

;-----------------------------------------------------------------------------
; DRAW_MENU_LAYOUT - dibuja opciones y controles desde una tabla (MENU_LAYOUT,
;   END_LAYOUT): textos, teclas en recuadros amarillos y flechitas rojas
;   ENTRADA: DI -> la tabla
;-----------------------------------------------------------------------------
    DRAW_MENU_LAYOUT PROC NEAR           ;ENTRADA: DI -> primer elemento
    DML_NEXT:
        MOV AX,[DI]                      ;tipo de elemento
        CMP AX,0FFFFh                    ;¿fin de la tabla?
        JE DML_DONE                      ;si son iguales, salta a DML_DONE
        MOV DL,[DI+2]                    ;columna
        MOV DH,[DI+4]                    ;fila
        MOV BL,[DI+6]                    ;color
        MOV SI,[DI+8]                    ;texto
        CMP AX,MENU_KEY                  ;¿una tecla?
        JE DML_KEY                       ;si son iguales, salta a DML_KEY
        CMP AX,MENU_ARROW                ;¿una flecha?
        JE DML_ARROW                     ;si son iguales, salta a DML_ARROW
        CALL PRINT_STRING                ;un texto
        JMP DML_ITEM_DONE                ;salta a DML_ITEM_DONE
    DML_KEY:
        CALL DRAW_KEY_BOX                ;una tecla en un recuadro amarillo
        JMP DML_ITEM_DONE                ;salta a DML_ITEM_DONE
    DML_ARROW:
        MOV AL,DL                        ;x = columna * 8 + 3
        XOR AH,AH                        ;AH = 0
        MOV CL,3                         ;CL = 3
        SHL AX,CL                        ;AX = AX * 2
        ADD AX,3                         ;AX = AX + 3
        MOV CX,AX                        ;CX = AX
        MOV AL,DH                        ;y = fila * 8 + 1
        XOR AH,AH                        ;AH = 0
        SHL AX,1                         ;AX = AX * 2
        SHL AX,1                         ;AX = AX * 2
        SHL AX,1                         ;AX = AX * 2
        INC AX                           ;AX = AX + 1
        MOV DX,AX                        ;DX = AX
        MOV SPR_W,3                      ;3 x 5, apuntando a la derecha
        MOV SPR_H,5                      ;SPR_H = 5
        MOV SPR_MODE,SPRITE_TRANSPARENT  ;SPR_MODE = SPRITE_TRANSPARENT
        MOV SPR_MIRROR,0                 ;SPR_MIRROR = 0
        MOV SI,OFFSET RED_POINTER_SPRITE ;SI = OFFSET RED_POINTER_SPRITE
        CALL DRAW_SPRITE                 ;dibuja el sprite
    DML_ITEM_DONE:
        ADD DI,MENU_ITEM_SIZE            ;siguiente elemento
        JMP DML_NEXT                     ;salta a DML_NEXT
    DML_DONE:
        RET                              ;regresa a quien la llamó
    DRAW_MENU_LAYOUT ENDP

;-----------------------------------------------------------------------------
; DRAW_KEY_BOX - el nombre de una tecla en negro sobre un recuadro amarillo,
;   con sombra roja. Las letras se escriben en modo XOR con color 3: amarillo
;   XOR amarillo = negro.
;   ENTRADA: SI -> texto, DL = columna, DH = fila
;-----------------------------------------------------------------------------
    DRAW_KEY_BOX PROC NEAR               ;ENTRADA: SI -> texto, DL,DH = posición
        PUSH AX                          ;guarda AX
        PUSH BX                          ;guarda BX
        PUSH CX                          ;guarda CX
        PUSH DX                          ;guarda DX
        PUSH SI                          ;guarda SI
        PUSH DI                          ;guarda DI
        CALL TEXT_LENGTH                 ;ancho = largo * 8 + 3
        SHL CX,1                         ;CX = CX * 2
        SHL CX,1                         ;CX = CX * 2
        SHL CX,1                         ;CX = CX * 2
        ADD CX,3                         ;CX = CX + 3
        PUSH SI                          ;guarda SI
        MOV SI,CX                        ;SI = ancho
        MOV AL,DL                        ;x = columna * 8 - 2
        XOR AH,AH                        ;AH = 0
        MOV CL,3                         ;CL = 3
        SHL AX,CL                        ;AX = AX * 2
        SUB AX,2                         ;AX = AX - 2
        MOV CX,AX                        ;CX = AX
        MOV AL,DH                        ;y = fila * 8 - 2
        XOR AH,AH                        ;AH = 0
        PUSH CX                          ;guarda CX
        MOV CL,3                         ;CL = 3
        SHL AX,CL                        ;AX = AX * 2
        POP CX                           ;restaura CX
        SUB AX,2                         ;AX = AX - 2
        PUSH DX                          ;guarda DX
        MOV DX,AX                        ;DX = AX
        MOV DI,11                        ;11 líneas de alto
        INC CX                           ;sombra roja: 1 a la derecha, 1 abajo
        INC DX                           ;DX = DX + 1
        MOV AL,COLOR_RED                 ;AL = COLOR_RED
        CALL FILL_RECT                   ;rellena el rectángulo
        DEC CX                           ;el recuadro amarillo
        DEC DX                           ;DX = DX - 1
        MOV AL,COLOR_YELLOW              ;AL = COLOR_YELLOW
        CALL FILL_RECT                   ;rellena el rectángulo
        POP DX                           ;restaura DX
        POP SI                           ;restaura SI
        MOV BL,80h+COLOR_YELLOW          ;las letras: XOR -> negro
        CALL PRINT_STRING                ;escribe el texto
        POP DI                           ;restaura DI
        POP SI                           ;restaura SI
        POP DX                           ;restaura DX
        POP CX                           ;restaura CX
        POP BX                           ;restaura BX
        POP AX                           ;restaura AX
        RET                              ;regresa a quien la llamó
    DRAW_KEY_BOX ENDP

;-----------------------------------------------------------------------------
; DRAW_STARS - las estrellas del menú (tabla STARS: x, y, color)
;-----------------------------------------------------------------------------
    DRAW_STARS PROC NEAR
        MOV BX,OFFSET STARS              ;BX -> primera estrella
        MOV BP,STAR_COUNT                ;BP = STAR_COUNT
        MOV SI,1                         ;1 píxel
        MOV DI,1                         ;DI = 1
    DS_NEXT_STAR:
        MOV CX,[BX]                      ;x
        MOV DX,[BX+2]                    ;y
        MOV AL,[BX+4]                    ;color
        CALL FILL_RECT                   ;rellena el rectángulo
        ADD BX,6                         ;siguiente estrella
        DEC BP                           ;BP = BP - 1
        JNZ DS_NEXT_STAR                 ;si no es cero, salta a DS_NEXT_STAR
        RET                              ;regresa a quien la llamó
    DRAW_STARS ENDP

;-----------------------------------------------------------------------------
; TWINKLE_STARS - una vez por tic: una estrella se apaga (XOR) y vuelve la
;   que se apagó hace 3 tics, así las estrellas parpadean una por una
;-----------------------------------------------------------------------------
    TWINKLE_STARS PROC NEAR
        MOV AX,MENU_TICKS                ;estrella = tics mod 44
        CALL TOGGLE_STAR                 ;llama a TOGGLE_STAR
        CMP MENU_TICKS,3                 ;la estrella de hace 3 tics
        JB TS_DONE                       ;(ninguna al principio)
        MOV AX,MENU_TICKS                ;AX = MENU_TICKS
        SUB AX,3                         ;AX = AX - 3
        CALL TOGGLE_STAR                 ;llama a TOGGLE_STAR
    TS_DONE:
        RET                              ;regresa a quien la llamó
    TWINKLE_STARS ENDP

;-----------------------------------------------------------------------------
; TOGGLE_STAR - apaga una estrella o la vuelve a encender (XOR con su color)
;   ENTRADA: AX = número (cualquiera; se toma mod STAR_COUNT)
;-----------------------------------------------------------------------------
    TOGGLE_STAR PROC NEAR                ;ENTRADA: AX = número de estrella
        XOR DX,DX                        ;DX = AX mod 44
        MOV BX,STAR_COUNT                ;BX = STAR_COUNT
        DIV BX                           ;AX = DX:AX / BX, DX = residuo
        MOV AX,DX                        ;BX -> la estrella (6 bytes cada una)
        MOV BX,6                         ;BX = 6
        MUL BX                           ;DX:AX = AX * BX
        MOV BX,AX                        ;BX = AX
        ADD BX,OFFSET STARS              ;BX = BX + OFFSET STARS
        MOV CX,[BX]                      ;x
        MOV DX,[BX+2]                    ;y
        MOV AL,[BX+4]                    ;color, en modo XOR
        OR AL,XOR_PIXEL                  ;AL = AL OR XOR_PIXEL
        MOV SI,1                         ;SI = 1
        MOV DI,1                         ;DI = 1
        CALL FILL_RECT                   ;rellena el rectángulo
        RET                              ;regresa a quien la llamó
    TOGGLE_STAR ENDP

;-----------------------------------------------------------------------------
; DRAW_GRID_FLOOR - el piso del menú, en perspectiva: un horizonte amarillo,
;   líneas horizontales rojas que se juntan a lo lejos, y líneas rojas que
;   salen de un punto encima del horizonte y se abren hacia abajo:
;   x = 160 + k * 7 * (y - 167) / (177 - 167), con k = -22..22
;-----------------------------------------------------------------------------
    DRAW_GRID_FLOOR PROC NEAR
        MOV AL,COLOR_YELLOW              ;el horizonte
        XOR CX,CX                        ;CX = 0
        MOV DX,HORIZON_Y                 ;DX = HORIZON_Y
        MOV SI,320                       ;SI = 320
        MOV DI,1                         ;DI = 1
        CALL FILL_RECT                   ;rellena el rectángulo
        MOV AL,COLOR_RED                 ;líneas horizontales
        MOV BX,OFFSET GRID_ROWS          ;BX = OFFSET GRID_ROWS
    DGF_NEXT_ROW:
        MOV DL,[BX]                      ;y de la línea
        XOR DH,DH                        ;DH = 0
        CMP DX,0                         ;¿fin de la tabla?
        JE DGF_RADIAL                    ;si son iguales, salta a DGF_RADIAL
        CALL FILL_RECT                   ;todo el ancho
        INC BX                           ;BX = BX + 1
        JMP DGF_NEXT_ROW                 ;salta a DGF_NEXT_ROW

    DGF_RADIAL:
        MOV GRID_K,-GRID_LINES           ;líneas que se abren
    DGF_NEXT_LINE:
        MOV GRID_Y,HORIZON_Y+1           ;desde el horizonte hacia abajo
    DGF_NEXT_Y:
        MOV AX,GRID_K                    ;AX = k * 7
        MOV BX,GRID_STEP                 ;BX = GRID_STEP
        IMUL BX                          ;(multiplicación con signo)
        MOV BX,GRID_Y                    ;DX:AX = k * 7 * (y - 167)
        SUB BX,GRID_VP_Y                 ;BX = BX - GRID_VP_Y
        IMUL BX                          ;(multiplicación con signo)
        MOV BX,HORIZON_Y-GRID_VP_Y       ;AX = ... / 10
        IDIV BX                          ;(división con signo)
        ADD AX,160                       ;x = 160 + AX
        CMP AX,0                         ;¿fuera de la pantalla?
        JL DGF_SKIP                      ;si es menor (con signo), salta a DGF_SKIP
        CMP AX,319                       ;compara AX con 319
        JG DGF_SKIP                      ;si es mayor (con signo), salta a DGF_SKIP
        MOV CX,AX                        ;un píxel de la línea
        MOV DX,GRID_Y                    ;DX = GRID_Y
        MOV SI,1                         ;SI = 1
        MOV DI,1                         ;DI = 1
        MOV AL,COLOR_RED                 ;AL = COLOR_RED
        CALL FILL_RECT                   ;rellena el rectángulo
    DGF_SKIP:
        INC GRID_Y                       ;siguiente y
        CMP GRID_Y,200                   ;compara GRID_Y con 200
        JB DGF_NEXT_Y                    ;si es menor, salta a DGF_NEXT_Y
        INC GRID_K                       ;siguiente línea
        CMP GRID_K,GRID_LINES            ;compara GRID_K con GRID_LINES
        JLE DGF_NEXT_LINE                ;si es menor o igual (con signo), salta a DGF_NEXT_LINE
        RET                              ;regresa a quien la llamó
    DRAW_GRID_FLOOR ENDP

;-----------------------------------------------------------------------------
; MOVE_CAT - el gato persigue al ratón: siempre mira al ratón y camina
;   2 píxeles por tic hacia él. Mientras el ratón salta sobre él, el gato se
;   detiene (y se da la vuelta cuando el ratón pasa sobre su cabeza). Solo se
;   borra la franja que deja atrás.
;-----------------------------------------------------------------------------
    MOVE_CAT PROC NEAR                   ;el gato persigue al ratón
        MOV CAT_DIR,2                    ;mira al ratón: derecha...
        MOV AX,RAT_X                     ;(centro del ratón - centro del
        SUB AX,CAT_X                     ; gato = RAT_X - CAT_X - 2)
        CMP AX,(CAT_W-RAT_W)/2           ;¿el ratón está a la derecha?
        JG MC_LOOKING                    ;si es mayor (con signo), salta a MC_LOOKING
        MOV CAT_DIR,-2                   ;...o izquierda
    MC_LOOKING:
        MOV AX,CAT_X                     ;AX = x nueva
        MOV BX,AX                        ;BX = x vieja
        CMP RAT_JUMP,0                   ;el ratón está saltando: el gato
        JNE MC_MOVED                     ;se detiene y mira hacia arriba
        ADD AX,CAT_DIR                   ;2 píxeles hacia el ratón
        CMP AX,CAT_MIN_X                 ;¿extremo izquierdo?
        JL MC_STAY                       ;si es menor (con signo), salta a MC_STAY
        CMP AX,CAT_MAX_X                 ;¿extremo derecho?
        JLE MC_MOVED                     ;si es menor o igual (con signo), salta a MC_MOVED
    MC_STAY:
        MOV AX,BX                        ;fin del piso: se queda ahí
    MC_MOVED:
        MOV CAT_X,AX                     ;posición nueva
        MOV SI,AX                        ;borra la franja que dejó atrás
        SUB SI,BX                        ;SI = x nueva - x vieja
        JZ MC_SAME_FRAME                 ;no se movió: mismas patas
        JS MC_WENT_LEFT                  ;si es negativo, salta a MC_WENT_LEFT
        MOV CX,BX                        ;fue a la derecha: [x vieja, x nueva)
        JMP MC_ERASE                     ;salta a MC_ERASE
    MC_WENT_LEFT:
        NEG SI                           ;fue a la izquierda: [x nueva + 16, x vieja + 16)
        MOV CX,AX                        ;CX = AX
        ADD CX,CAT_W                     ;CX = CX + CAT_W
    MC_ERASE:
        MOV DX,CAT_Y                     ;franja negra
        MOV DI,CAT_H                     ;DI = CAT_H
        MOV AL,COLOR_BLACK               ;AL = COLOR_BLACK
        CALL FILL_RECT                   ;rellena el rectángulo
        TEST MENU_TICKS,1                ;caminando: cambia las patas cada 2 tics
        JNZ MC_SAME_FRAME                ;si no es cero, salta a MC_SAME_FRAME
        XOR CAT_FRAME,1                  ;CAT_FRAME = CAT_FRAME XOR 1
    MC_SAME_FRAME:
        CALL DRAW_CAT                    ;lo dibuja en la posición nueva
        RET                              ;regresa a quien la llamó
    MOVE_CAT ENDP

;-----------------------------------------------------------------------------
; MOVE_RAT - el ratón huye del gato, 2 píxeles por tic. Al final del piso
;   se da la vuelta, y cuando el gato está cerca delante de él, salta
;   sobre el gato (13 tics, 4 píxeles hacia adelante por tic, la altura
;   sale de RAT_JUMP_DY). El salto es tan alto que nunca toca al gato.
;-----------------------------------------------------------------------------
    MOVE_RAT PROC NEAR                   ;huye, o salta sobre el gato
        MOV AX,RAT_X                     ;recuerda dónde estaba
        MOV RAT_OLD_X,AX                 ;(para borrar lo que deja atrás)
        MOV AX,RAT_Y                     ;AX = RAT_Y
        MOV RAT_OLD_Y,AX                 ;RAT_OLD_Y = AX
        CMP RAT_JUMP,0                   ;¿está saltando?
        JE MR_RUN                        ;si son iguales, salta a MR_RUN

        MOV AX,RAT_JUMP_DX               ;saltando: 4 píxeles hacia adelante
        CMP RAT_DIR,0                    ;(en la dirección en que corre)
        JG MR_JUMP_FORWARD               ;si es mayor (con signo), salta a MR_JUMP_FORWARD
        NEG AX                           ;AX = -AX
    MR_JUMP_FORWARD:
        ADD RAT_X,AX                     ;RAT_X = RAT_X + AX
        MOV BX,RAT_JUMP                  ;BX = (paso - 1) * 2
        DEC BX                           ;BX = BX - 1
        SHL BX,1                         ;BX = BX * 2
        MOV AX,RAT_JUMP_DY[BX]           ;arriba o abajo
        ADD RAT_Y,AX                     ;RAT_Y = RAT_Y + AX
        INC RAT_JUMP                     ;siguiente paso del salto
        CMP RAT_JUMP,RAT_JUMP_STEPS      ;¿era el último?
        JBE MR_DRAW                      ;si es menor o igual, salta a MR_DRAW
        MOV RAT_JUMP,0                   ;aterrizó: vuelve a correr
        JMP MR_DRAW                      ;salta a MR_DRAW

    MR_RUN:
        MOV AX,RAT_X                     ;corriendo: 2 píxeles
        ADD AX,RAT_DIR                   ;AX = AX + RAT_DIR
        CMP AX,RAT_MIN_X                 ;¿extremo izquierdo?
        JG MR_CHECK_RIGHT                ;si es mayor (con signo), salta a MR_CHECK_RIGHT
        MOV AX,RAT_MIN_X                 ;sí: se da la vuelta (hacia la derecha)
        MOV RAT_DIR,RAT_SPEED            ;RAT_DIR = RAT_SPEED
        JMP MR_RAN                       ;salta a MR_RAN
    MR_CHECK_RIGHT:
        CMP AX,RAT_MAX_X                 ;¿extremo derecho?
        JL MR_RAN                        ;si es menor (con signo), salta a MR_RAN
        MOV AX,RAT_MAX_X                 ;sí: se da la vuelta (hacia la izquierda)
        MOV RAT_DIR,-RAT_SPEED           ;RAT_DIR = -RAT_SPEED
    MR_RAN:
        MOV RAT_X,AX                     ;posición nueva

        CMP RAT_DIR,0                    ;¿el gato está justo delante de él?
        JL MR_FACING_LEFT                ;si es menor (con signo), salta a MR_FACING_LEFT
        MOV BX,CAT_X                     ;mirando a la derecha:
        SUB BX,AX                        ;distancia = x del gato - (x del ratón + 12)
        JL MR_DRAW                       ;(el gato está detrás)
        SUB BX,RAT_W                     ;BX = BX - RAT_W
        JMP MR_CHECK_GAP                 ;salta a MR_CHECK_GAP
    MR_FACING_LEFT:
        MOV BX,AX                        ;mirando a la izquierda:
        SUB BX,CAT_X                     ;distancia = x del ratón - (x del gato + 16)
        JL MR_DRAW                       ;(el gato está detrás)
        SUB BX,CAT_W                     ;BX = BX - CAT_W
    MR_CHECK_GAP:
        CMP BX,RAT_JUMP_GAP              ;¿suficientemente cerca?
        JG MR_DRAW                       ;si es mayor (con signo), salta a MR_DRAW
        MOV RAT_JUMP,1                   ;¡salta sobre el gato!

    MR_DRAW:
        CALL ERASE_RAT_TRAIL             ;borra lo que dejó atrás
        CALL DRAW_RAT                    ;lo dibuja en la posición nueva
        RET                              ;regresa a quien la llamó
    MOVE_RAT ENDP

;-----------------------------------------------------------------------------
; ERASE_RAT_TRAIL - borra la parte del ratón viejo que el nuevo no
;   cubre: una franja vertical (se movió al lado) y una franja horizontal
;   (se movió arriba o abajo). Lo demás lo cubre DRAW_RAT, así no
;   parpadea.
;-----------------------------------------------------------------------------
    ERASE_RAT_TRAIL PROC NEAR
        MOV AL,COLOR_BLACK               ;borrar = pintar de negro
        MOV SI,RAT_X                     ;SI = x nueva - x vieja
        SUB SI,RAT_OLD_X                 ;SI = SI - RAT_OLD_X
        JZ ERT_UP_DOWN                   ;no se movió hacia los lados
        JS ERT_WENT_LEFT                 ;si es negativo, salta a ERT_WENT_LEFT
        MOV CX,RAT_OLD_X                 ;fue a la derecha: columnas [x vieja, x nueva)
        JMP ERT_SIDE                     ;salta a ERT_SIDE
    ERT_WENT_LEFT:
        NEG SI                           ;fue a la izquierda:
        MOV CX,RAT_X                     ;columnas [x nueva + 12, x vieja + 12)
        ADD CX,RAT_W                     ;CX = CX + RAT_W
    ERT_SIDE:
        MOV DX,RAT_OLD_Y                 ;todas las filas del ratón viejo
        MOV DI,RAT_H                     ;DI = RAT_H
        CALL FILL_RECT                   ;rellena el rectángulo

    ERT_UP_DOWN:
        MOV DI,RAT_Y                     ;DI = y nueva - y vieja
        SUB DI,RAT_OLD_Y                 ;DI = DI - RAT_OLD_Y
        JZ ERT_DONE                      ;no se movió arriba ni abajo
        JS ERT_WENT_UP                   ;si es negativo, salta a ERT_WENT_UP
        MOV DX,RAT_OLD_Y                 ;bajó: filas [y vieja, y nueva)
        JMP ERT_ROWS                     ;salta a ERT_ROWS
    ERT_WENT_UP:
        NEG DI                           ;subió:
        MOV DX,RAT_Y                     ;filas [y nueva + 7, y vieja + 7)
        ADD DX,RAT_H                     ;DX = DX + RAT_H
    ERT_ROWS:
        MOV CX,RAT_OLD_X                 ;todas las columnas del ratón viejo
        MOV SI,RAT_W                     ;SI = RAT_W
        CALL FILL_RECT                   ;rellena el rectángulo
    ERT_DONE:
        RET                              ;regresa a quien la llamó
    ERASE_RAT_TRAIL ENDP

;-----------------------------------------------------------------------------
; DRAW_RAT - dibuja el ratón (patas del paso 1 o 2), en espejo según hacia dónde corre
;   a la izquierda
;-----------------------------------------------------------------------------
    DRAW_RAT PROC NEAR
        MOV SI,OFFSET RAT_FRAME_1        ;sus patas se mueven al mismo tiempo
        CMP CAT_FRAME,0                  ;que las patas del gato
        JNE DR_FRAME_OK                  ;si no son iguales, salta a DR_FRAME_OK
        MOV SI,OFFSET RAT_FRAME_2        ;SI = OFFSET RAT_FRAME_2
    DR_FRAME_OK:
        MOV SPR_W,RAT_W                  ;12 x 7
        MOV SPR_H,RAT_H                  ;SPR_H = RAT_H
        MOV SPR_MODE,SPRITE_OPAQUE       ;el '.' se pinta negro
        MOV SPR_MIRROR,0                 ;mirando a la derecha...
        CMP RAT_DIR,0                    ;compara RAT_DIR con 0
        JG DR_DRAW                       ;si es mayor (con signo), salta a DR_DRAW
        MOV SPR_MIRROR,1                 ;...o a la izquierda (en espejo)
    DR_DRAW:
        MOV CX,RAT_X                     ;posición
        MOV DX,RAT_Y                     ;DX = RAT_Y
        CALL DRAW_SPRITE                 ;dibuja el sprite
        RET                              ;regresa a quien la llamó
    DRAW_RAT ENDP

;-----------------------------------------------------------------------------
; DRAW_CAT - dibuja el gato (cuadro 1 o 2), en espejo cuando camina a la izquierda
;-----------------------------------------------------------------------------
    DRAW_CAT PROC NEAR
        MOV SI,OFFSET CAT_FRAME_1        ;patas del paso 1...
        CMP CAT_FRAME,0                  ;compara CAT_FRAME con 0
        JE DC_FRAME_OK                   ;si son iguales, salta a DC_FRAME_OK
        MOV SI,OFFSET CAT_FRAME_2        ;...o del paso 2
    DC_FRAME_OK:
        MOV SPR_W,CAT_W                  ;16 x 12
        MOV SPR_H,CAT_H                  ;SPR_H = CAT_H
        MOV SPR_MODE,SPRITE_OPAQUE       ;el '.' se pinta negro (borra el viejo)
        MOV SPR_MIRROR,0                 ;SPR_MIRROR = 0
        CMP CAT_DIR,0                    ;camina a la izquierda: dibujo en espejo
        JG DC_DRAW                       ;si es mayor (con signo), salta a DC_DRAW
        MOV SPR_MIRROR,1                 ;SPR_MIRROR = 1
    DC_DRAW:
        MOV CX,CAT_X                     ;posición
        MOV DX,CAT_Y                     ;DX = CAT_Y
        CALL DRAW_SPRITE                 ;dibuja el sprite
        RET                              ;regresa a quien la llamó
    DRAW_CAT ENDP

;-----------------------------------------------------------------------------
; DRAW_GAME_OVER_MENU - la pantalla final, con la paleta CGA 0 brillante:
;   filas de ladrillos, "GAME OVER" o "YOU WIN!" en perspectiva, el puntaje
;   final y el récord en un marco doble, las opciones y el piso del menú.
;   Después de una victoria, explotan fuegos artificiales a ambos lados.
;   Espera R (jugar otra vez) o E / ESC (menú principal).
;-----------------------------------------------------------------------------
    DRAW_GAME_OVER_MENU PROC NEAR        ;puntaje final, récord, opciones
        CALL STOP_MUSIC                  ;se acaba la música del nivel
        CALL CLEAR_SCREEN                ;modo 04h
        MOV CL,BRIGHT                    ;fondo negro, paleta 0 brillante
        MOV CH,00h                       ;CH = 00h
        CALL SET_PALETTE                 ;pone los colores CGA
        MOV DECO_BOTTOM_COLOR,0          ;filas de ladrillos (solo arriba)
        CALL DRAW_MENU_DECORATION        ;filas de ladrillos
        MOV DECO_BOTTOM_COLOR,COLOR_YELLOW ;DECO_BOTTOM_COLOR = COLOR_YELLOW
        CALL DRAW_SPARKS                 ;chispitas en el fondo

        MOV SI,OFFSET LOGO_GAME_OVER     ;"GAME OVER"...
        CMP GAME_WON,0                   ;compara GAME_WON con 0
        JE GO_TITLE                      ;si son iguales, salta a GO_TITLE
        MOV SI,OFFSET LOGO_YOU_WIN       ;...o "YOU WIN!"
    GO_TITLE:
        CALL DRAW_LOGO                   ;en perspectiva
        CALL DRAW_SCORE_BOX              ;puntaje final y récord
        MOV DI,OFFSET END_LAYOUT         ;R: jugar otra vez, E: menú principal
        CALL DRAW_MENU_LAYOUT            ;llama a DRAW_MENU_LAYOUT
        CMP NEW_RECORD,0                 ;¿récord nuevo?
        JE GO_FLOOR                      ;si son iguales, salta a GO_FLOOR
        MOV BL,COLOR_RED                 ;BL = COLOR_RED
        MOV DH,21                        ;DH = 21
        MOV SI,OFFSET TEXT_NEW_RECORD    ;"NEW HIGH SCORE!"
        CALL PRINT_CENTERED              ;escribe el texto centrado
    GO_FLOOR:
        CALL DRAW_GRID_FLOOR             ;piso en perspectiva

        MOV SI,OFFSET MELODY_GAME_OVER   ;música triste o música de victoria
        CMP GAME_WON,0                   ;compara GAME_WON con 0
        JE GO_PLAY_TUNE                  ;si son iguales, salta a GO_PLAY_TUNE
        MOV SI,OFFSET MELODY_WIN         ;SI = OFFSET MELODY_WIN
    GO_PLAY_TUNE:
        CALL PLAY_MELODY                 ;toca la melodía
        CALL FLUSH_KEYBOARD              ;ignora las teclas presionadas durante la música
        CALL RESET_FIREWORKS             ;los fuegos empiezan uno por uno
        MOV MENU_TICKS,0                 ;MENU_TICKS = 0

    GO_WAIT_KEY:
        CALL WAIT_NEXT_TICK              ;un paso cada 55 ms
        INC MENU_TICKS                   ;MENU_TICKS = MENU_TICKS + 1
        CMP GAME_WON,0                   ;victoria: fuegos artificiales
        JE GO_CHECK_KEY                  ;si son iguales, salta a GO_CHECK_KEY
        CALL UPDATE_FIREWORKS            ;llama a UPDATE_FIREWORKS
    GO_CHECK_KEY:
        MOV AH,01h                       ;¿alguna tecla?
        INT 16h                          ;servicio 16h del BIOS
        JZ GO_WAIT_KEY                   ;no -> sigue animando
        MOV AH,00h                       ;sí -> la lee
        INT 16h                          ;servicio 16h del BIOS
        CMP AL,KEY_ESC                   ;ESC = menú principal
        JE GO_MENU                       ;si son iguales, salta a GO_MENU
        OR AL,20h                        ;'R' o 'r', 'E' o 'e'
        CMP AL,'r'                       ;compara AL con 'r'
        JE GO_RESTART                    ;si son iguales, salta a GO_RESTART
        CMP AL,'e'                       ;compara AL con 'e'
        JE GO_MENU                       ;si son iguales, salta a GO_MENU
        JMP GO_WAIT_KEY                  ;otras teclas: se ignoran

    GO_RESTART:
        CALL START_NEW_GAME              ;una partida nueva desde el nivel 1
        MOV GAME_ACTIVE,1                ;GAME_ACTIVE = 1
        RET                              ;regresa a quien la llamó

    GO_MENU:
        MOV CURRENT_SCENE,SCENE_MENU     ;el bucle principal muestra el menú
        RET                              ;regresa a quien la llamó
    DRAW_GAME_OVER_MENU ENDP

;-----------------------------------------------------------------------------
; DRAW_SCORE_BOX - puntaje final y récord dentro de un marco doble (rojo
;   afuera, amarillo adentro) con cuadritos amarillos en las esquinas
;-----------------------------------------------------------------------------
    DRAW_SCORE_BOX PROC NEAR
        MOV AL,COLOR_RED                 ;marco de afuera: x 80..239, y 88..127
        MOV CX,80                        ;CX = 80
        MOV DX,88                        ;DX = 88
        MOV SI,160                       ;SI = 160
        MOV DI,40                        ;DI = 40
        CALL DRAW_FRAME                  ;llama a DRAW_FRAME
        MOV AL,COLOR_YELLOW              ;marco de adentro: 2 píxeles hacia adentro
        MOV CX,82                        ;CX = 82
        MOV DX,90                        ;DX = 90
        MOV SI,156                       ;SI = 156
        MOV DI,36                        ;DI = 36
        CALL DRAW_FRAME                  ;llama a DRAW_FRAME
        MOV SI,3                         ;cuadritos amarillos (3 x 3) en las
        MOV DI,3                         ;esquinas del marco de afuera
        MOV CX,79                        ;CX = 79
        MOV DX,87                        ;DX = 87
        CALL FILL_RECT                   ;arriba a la izquierda
        MOV CX,238                       ;CX = 238
        CALL FILL_RECT                   ;arriba a la derecha
        MOV DX,126                       ;DX = 126
        CALL FILL_RECT                   ;abajo a la derecha
        MOV CX,79                        ;CX = 79
        CALL FILL_RECT                   ;abajo a la izquierda

        MOV BL,COLOR_GREEN               ;etiquetas en verde
        MOV DH,12                        ;DH = 12
        MOV DL,11                        ;DL = 11
        MOV SI,OFFSET TEXT_FINAL_SCORE   ;"FINAL SCORE"
        CALL PRINT_STRING                ;escribe el texto
        MOV DH,14                        ;DH = 14
        MOV SI,OFFSET TEXT_HIGH_SCORE    ;"HIGH SCORE"
        CALL PRINT_STRING                ;escribe el texto
        MOV BL,COLOR_YELLOW              ;números en amarillo
        MOV DH,12                        ;DH = 12
        MOV DL,24                        ;DL = 24
        MOV AX,SCORE                     ;AX = SCORE
        CALL PRINT_NUMBER                ;escribe el número
        MOV DH,14                        ;DH = 14
        MOV AX,HIGH_SCORE                ;AX = HIGH_SCORE
        CALL PRINT_NUMBER                ;escribe el número
        RET                              ;regresa a quien la llamó
    DRAW_SCORE_BOX ENDP

;-----------------------------------------------------------------------------
; DRAW_FRAME - el borde de un rectángulo, de 1 píxel de grosor
;   ENTRADA: CX = x, DX = y, SI = ancho, DI = alto, AL = color
;-----------------------------------------------------------------------------
    DRAW_FRAME PROC NEAR                 ;ENTRADA: CX,DX = esquina, SI,DI = tamaño
        PUSH CX                          ;guarda CX
        PUSH DX                          ;guarda DX
        PUSH SI                          ;guarda SI
        PUSH DI                          ;guarda DI
        PUSH BX                          ;guarda BX
        MOV BX,DI                        ;BX = alto
        MOV DI,1                         ;línea de arriba
        CALL FILL_RECT                   ;rellena el rectángulo
        PUSH DX                          ;línea de abajo
        ADD DX,BX                        ;DX = DX + BX
        DEC DX                           ;DX = DX - 1
        CALL FILL_RECT                   ;rellena el rectángulo
        POP DX                           ;restaura DX
        MOV DI,BX                        ;línea izquierda
        PUSH SI                          ;guarda SI
        MOV SI,1                         ;SI = 1
        CALL FILL_RECT                   ;rellena el rectángulo
        POP SI                           ;línea derecha
        ADD CX,SI                        ;CX = CX + SI
        DEC CX                           ;CX = CX - 1
        MOV SI,1                         ;SI = 1
        CALL FILL_RECT                   ;rellena el rectángulo
        POP BX                           ;restaura BX
        POP DI                           ;restaura DI
        POP SI                           ;restaura SI
        POP DX                           ;restaura DX
        POP CX                           ;restaura CX
        RET                              ;regresa a quien la llamó
    DRAW_FRAME ENDP

;-----------------------------------------------------------------------------
; DRAW_SPARKS - las chispas fijas de la pantalla final (tabla SPARKS)
;-----------------------------------------------------------------------------
    DRAW_SPARKS PROC NEAR
        MOV BX,OFFSET SPARKS             ;BX -> primera chispa
        MOV BP,SPARK_COUNT               ;BP = SPARK_COUNT
        MOV SI,1                         ;1 píxel
        MOV DI,1                         ;DI = 1
    DSP_NEXT:
        MOV CX,[BX]                      ;x
        MOV DX,[BX+2]                    ;y
        MOV AL,[BX+4]                    ;color
        CALL FILL_RECT                   ;rellena el rectángulo
        ADD BX,6                         ;siguiente chispa
        DEC BP                           ;BP = BP - 1
        JNZ DSP_NEXT                     ;si no es cero, salta a DSP_NEXT
        RET                              ;regresa a quien la llamó
    DRAW_SPARKS ENDP

;-----------------------------------------------------------------------------
; RESET_FIREWORKS - todos los fuegos apagados (última fase); cada uno empieza
;   en su propio tic, así explotan uno después del otro
;-----------------------------------------------------------------------------
    RESET_FIREWORKS PROC NEAR
        MOV BX,OFFSET FIREWORKS          ;BX -> primer fuego
        MOV CX,FW_COUNT                  ;CX = FW_COUNT
    RF_NEXT:
        MOV WORD PTR [BX+4],FW_PHASES-1  ;apagado: nada en la pantalla
        ADD BX,FW_SIZE                   ;siguiente fuego
        LOOP RF_NEXT                     ;CX = CX - 1, repite hasta 0
        RET                              ;regresa a quien la llamó
    RESET_FIREWORKS ENDP

;-----------------------------------------------------------------------------
; UPDATE_FIREWORKS - cada 2 tics cada fuego pasa a su siguiente fase:
;   se dibuja un anillo de chispas más grande y se borra el anillo de hace
;   3 fases, así se ven 3 anillos a la vez, como rayos de chispas (ambos en
;   modo XOR, así nunca se daña la pantalla de abajo)
;-----------------------------------------------------------------------------
    UPDATE_FIREWORKS PROC NEAR
        TEST MENU_TICKS,1                ;solo cada 2 tics
        JNZ UF_DONE                      ;si no es cero, salta a UF_DONE
        MOV BX,OFFSET FIREWORKS          ;BX -> primer fuego
        MOV FW_LEFT,FW_COUNT             ;FW_LEFT = FW_COUNT
    UF_NEXT:
        MOV AX,MENU_TICKS                ;¿ya empezó este?
        CMP AX,[BX+6]                    ;compara AX con [BX+6]
        JB UF_SKIP                       ;si es menor, salta a UF_SKIP
        MOV AX,[BX+4]                    ;siguiente fase (0 después de la última)
        INC AX                           ;AX = AX + 1
        CMP AX,FW_PHASES                 ;compara AX con FW_PHASES
        JB UF_PHASE_OK                   ;si es menor, salta a UF_PHASE_OK
        XOR AX,AX                        ;AX = 0
    UF_PHASE_OK:
        MOV [BX+4],AX                    ;[BX+4] = AX
        CALL DRAW_FIREWORK_RING          ;dibuja el anillo nuevo
        SUB AX,FW_TRAIL                  ;borra el anillo de hace 3 fases
        JB UF_SKIP                       ;(todavía ninguno)
        CALL DRAW_FIREWORK_RING          ;llama a DRAW_FIREWORK_RING
    UF_SKIP:
        ADD BX,FW_SIZE                   ;siguiente fuego
        DEC FW_LEFT                      ;FW_LEFT = FW_LEFT - 1
        JNZ UF_NEXT                      ;si no es cero, salta a UF_NEXT
    UF_DONE:
        RET                              ;regresa a quien la llamó
    UPDATE_FIREWORKS ENDP

;-----------------------------------------------------------------------------
; DRAW_FIREWORK_RING - un anillo de 16 chispas alrededor de un fuego (modo XOR:
;   llamarla dos veces lo borra). Radio = 2 + 2 * fase; el color cambia
;   con la fase (verde, rojo, amarillo). Las fases 7 a 10 no dibujan nada.
;   ENTRADA: BX -> fuego, AX = fase
;-----------------------------------------------------------------------------
    DRAW_FIREWORK_RING PROC NEAR         ;ENTRADA: BX -> fuego, AX = fase
        PUSH AX                          ;guarda AX
        PUSH BX                          ;guarda BX
        PUSH CX                          ;guarda CX
        PUSH DX                          ;guarda DX
        PUSH SI                          ;guarda SI
        PUSH DI                          ;guarda DI
        PUSH BP                          ;guarda BP
        CMP AX,FW_RINGS                  ;fase oscura: nada que dibujar
        JAE DFR_DONE                     ;si es mayor o igual, salta a DFR_DONE
        MOV BP,AX                        ;BP = radio = 2 + 2 * fase
        SHL BP,1                         ;BP = BP * 2
        ADD BP,2                         ;BP = BP + 2
        PUSH BX                          ;color = 1 + fase mod 3
        MOV BL,3                         ;BL = 3
        DIV BL                           ;AL = AX / BL, AH = residuo
        POP BX                           ;restaura BX
        MOV FW_COLOR,AH                  ;FW_COLOR = AH
        ADD FW_COLOR,1+XOR_PIXEL         ;(en modo XOR)
        MOV DI,OFFSET FW_DIRS            ;DI -> primera dirección
        MOV FW_SPARKS_LEFT,FW_DIRS_COUNT ;FW_SPARKS_LEFT = FW_DIRS_COUNT
    DFR_NEXT_SPARK:
        MOV AL,[DI]                      ;x = centro + dx * radio / 8
        CBW                              ;AX = AL con su signo
        IMUL BP                          ;(con signo: dx puede ser negativo)
        MOV CL,3                         ;CL = 3
        SAR AX,CL                        ;AX con signo = AX / 2^CL
        ADD AX,[BX]                      ;AX = AX + [BX]
        MOV FW_SPARK_X,AX                ;FW_SPARK_X = AX
        MOV AL,[DI+1]                    ;y = centro + dy * radio / 8
        CBW                              ;AX = AL con su signo
        IMUL BP                          ;(con signo: dy puede ser negativo)
        MOV CL,3                         ;CL = 3
        SAR AX,CL                        ;AX con signo = AX / 2^CL
        ADD AX,[BX+2]                    ;AX = AX + [BX+2]
        MOV DX,AX                        ;DX = AX
        MOV CX,FW_SPARK_X                ;CX = FW_SPARK_X
        PUSH DI                          ;guarda DI
        MOV SI,1                         ;una chispa (1 píxel)
        MOV DI,1                         ;DI = 1
        MOV AL,FW_COLOR                  ;AL = FW_COLOR
        CALL FILL_RECT                   ;rellena el rectángulo
        POP DI                           ;restaura DI
        ADD DI,2                         ;siguiente dirección
        DEC FW_SPARKS_LEFT               ;FW_SPARKS_LEFT = FW_SPARKS_LEFT - 1
        JNZ DFR_NEXT_SPARK               ;si no es cero, salta a DFR_NEXT_SPARK
    DFR_DONE:
        POP BP                           ;restaura BP
        POP DI                           ;restaura DI
        POP SI                           ;restaura SI
        POP DX                           ;restaura DX
        POP CX                           ;restaura CX
        POP BX                           ;restaura BX
        POP AX                           ;restaura AX
        RET                              ;regresa a quien la llamó
    DRAW_FIREWORK_RING ENDP

;-----------------------------------------------------------------------------
; DRAW_MENU_DECORATION - 3 filas de ladrillos arriba (colores 3, 2 y 1; la
;   del medio corrida medio ladrillo, como un muro de verdad) y 1 abajo
;   (color DECO_BOTTOM_COLOR; 0 = ninguna)
;-----------------------------------------------------------------------------
    DRAW_MENU_DECORATION PROC NEAR       ;filas de ladrillos arriba y abajo
        MOV AL,3                         ;color 3 en y = 4
        MOV DX,4                         ;DX = 4
        CALL DRAW_BRICK_ROW              ;una fila de ladrillos
        MOV AL,2                         ;color 2 en y = 12, corrida
        MOV DX,12                        ;DX = 12
        CALL DRAW_BRICK_ROW_SHIFTED      ;llama a DRAW_BRICK_ROW_SHIFTED
        MOV AL,1                         ;color 1 en y = 20
        MOV DX,20                        ;DX = 20
        CALL DRAW_BRICK_ROW              ;una fila de ladrillos
        MOV AL,DECO_BOTTOM_COLOR         ;color 3 (o 2) en y = 190
        CMP AL,0                         ;(0 = sin fila abajo)
        JE DMD_DONE                      ;si son iguales, salta a DMD_DONE
        MOV DX,190                       ;DX = 190
        CALL DRAW_BRICK_ROW              ;una fila de ladrillos
    DMD_DONE:
        RET                              ;regresa a quien la llamó
    DRAW_MENU_DECORATION ENDP

;-----------------------------------------------------------------------------
; DRAW_BRICK_ROW_SHIFTED - una fila de ladrillos corrida medio ladrillo: un
;   medio ladrillo en cada extremo y 12 ladrillos enteros entre ellos
;   ENTRADA: DX = y, AL = color
;-----------------------------------------------------------------------------
    DRAW_BRICK_ROW_SHIFTED PROC NEAR     ;ENTRADA: DX = y, AL = color
        MOV DI,BRICK_HEIGHT              ;6 líneas de alto
        MOV SI,BRICK_WIDTH/2             ;medios ladrillos (11 píxeles):
        MOV CX,BRICKS_X                  ;uno en el extremo izquierdo...
        CALL FILL_RECT                   ;rellena el rectángulo
        MOV CX,BRICKS_END_X-BRICK_WIDTH/2-1 ;...y uno en el extremo derecho
        CALL FILL_RECT                   ;rellena el rectángulo
        MOV SI,BRICK_WIDTH               ;ladrillos enteros entre ellos
        MOV CX,BRICKS_X+BRICK_STEP_X/2   ;desde x = 16
    DBRS_NEXT:
        CALL FILL_RECT                   ;un ladrillo
        ADD CX,BRICK_STEP_X              ;el siguiente
        CMP CX,BRICKS_END_X-BRICK_STEP_X/2 ;(el último empieza en 280)
        JB DBRS_NEXT                     ;si es menor, salta a DBRS_NEXT
        RET                              ;regresa a quien la llamó
    DRAW_BRICK_ROW_SHIFTED ENDP

;-----------------------------------------------------------------------------
; DRAW_BRICK_ROW - una fila de 13 ladrillos a lo ancho de la pantalla
;   ENTRADA: DX = y, AL = color
;-----------------------------------------------------------------------------
    DRAW_BRICK_ROW PROC NEAR             ;ENTRADA: DX = y, AL = color
        MOV SI,BRICK_WIDTH               ;ladrillos de 23 x 6
        MOV DI,BRICK_HEIGHT              ;DI = BRICK_HEIGHT
        MOV CX,BRICKS_X                  ;desde la izquierda
    DBR_NEXT:
        CALL FILL_RECT                   ;un ladrillo
        ADD CX,BRICK_STEP_X              ;el siguiente
        CMP CX,BRICKS_END_X              ;compara CX con BRICKS_END_X
        JB DBR_NEXT                      ;si es menor, salta a DBR_NEXT
        RET                              ;regresa a quien la llamó
    DRAW_BRICK_ROW ENDP

;-----------------------------------------------------------------------------
; UPDATE_HIGH_SCORE - guarda el mejor puntaje (y marca un récord nuevo)
;-----------------------------------------------------------------------------
    UPDATE_HIGH_SCORE PROC NEAR
        MOV AX,SCORE                     ;¿el puntaje es mejor?
        CMP AX,HIGH_SCORE                ;compara AX con HIGH_SCORE
        JBE UHS_DONE                     ;si es menor o igual, salta a UHS_DONE
        MOV HIGH_SCORE,AX                ;sí: récord nuevo
        MOV NEW_RECORD,1                 ;NEW_RECORD = 1
    UHS_DONE:
        RET                              ;regresa a quien la llamó
    UPDATE_HIGH_SCORE ENDP

;=============================================================================
;  UTILIDADES DE VIDEO Y TEXTO
;=============================================================================

;-----------------------------------------------------------------------------
; CLEAR_SCREEN - limpia la pantalla poniendo otra vez el modo de video 04h,
;   con la paleta CGA 0 sobre fondo negro (los colores de los menús)
;-----------------------------------------------------------------------------
    CLEAR_SCREEN PROC NEAR               ;limpia poniendo otra vez el modo de video
        PUSH AX                          ;(los menús usan la paleta 0)
        PUSH CX                          ;guarda CX
        MOV AH,00h                       ;pone el modo de video
        MOV AL,04h                       ;CGA 320x200, 4 colores
        INT 10h                          ;servicio 10h del BIOS

        MOV CL,00h                       ;fondo negro
        MOV CH,00h                       ;paleta 0: verde, rojo, café
        CALL SET_PALETTE                 ;pone los colores CGA
        POP CX                           ;restaura CX
        POP AX                           ;restaura AX
        RET                              ;regresa a quien la llamó
    CLEAR_SCREEN ENDP

;-----------------------------------------------------------------------------
; SET_PALETTE - colores CGA (BIOS INT 10h, AH=0Bh)
;   ENTRADA: CL = fondo (bits 0-3 = color, bit 4 = paleta brillante)
;            CH = paleta (0 = verde/rojo/café, 1 = cian/magenta/gris)
;-----------------------------------------------------------------------------
    SET_PALETTE PROC NEAR                ;ENTRADA: CL = fondo, CH = paleta
        PUSH AX                          ;(la paleta cambia toda la pantalla
        PUSH BX                          ;de una vez: todos los píxeles de
        MOV AH,0Bh                       ;color 1, 2 o 3 cambian juntos)
        MOV BH,00h                       ;BH = 0 -> color de fondo
        MOV BL,CL                        ;bits 0-3 color, bit 4 = colores brillantes
        INT 10h                          ;servicio 10h del BIOS

        MOV AH,0Bh                       ;AH = 0Bh
        MOV BH,01h                       ;BH = 1 -> paleta CGA
        MOV BL,CH                        ;paleta 0 o 1
        INT 10h                          ;servicio 10h del BIOS
        POP BX                           ;restaura BX
        POP AX                           ;restaura AX
        RET                              ;regresa a quien la llamó
    SET_PALETTE ENDP

;-----------------------------------------------------------------------------
; SET_LEVEL_PALETTE - la paleta CGA y el fondo del nivel actual
;   (de las tablas LEVEL_BACKGROUND y LEVEL_PALETTE)
;-----------------------------------------------------------------------------
    SET_LEVEL_PALETTE PROC NEAR          ;colores CGA del nivel actual
        PUSH BX                          ;guarda BX
        PUSH CX                          ;guarda CX
        CALL LEVEL_INDEX                 ;BX = nivel - 1
        MOV CL,LEVEL_BACKGROUND[BX]      ;fondo del nivel
        MOV CH,LEVEL_PALETTE[BX]         ;paleta del nivel
        CALL SET_PALETTE                 ;pone los colores CGA
        POP CX                           ;restaura CX
        POP BX                           ;restaura BX
        RET                              ;regresa a quien la llamó
    SET_LEVEL_PALETTE ENDP

;-----------------------------------------------------------------------------
; FILL_RECT - rellena un rectángulo píxel por píxel (BIOS INT 10h, AH=0Ch, como en
;   el episodio "Drawing a Pixel" del tutorial)
;   ENTRADA: CX = x, DX = y, SI = ancho, DI = alto, AL = color
;            (bit 7 de AL = 1 -> XOR del color con la pantalla)
;-----------------------------------------------------------------------------
    FILL_RECT PROC NEAR                  ;ENTRADA: CX = x, DX = y, SI = ancho,
        PUSH AX                          ;         DI = alto, AL = color
        PUSH BX                          ;    (bit 7 de AL = modo XOR)
        PUSH CX                          ;guarda CX
        PUSH DX                          ;guarda DX
        PUSH SI                          ;guarda SI
        PUSH DI                          ;guarda DI
        PUSH BP                          ;guarda BP
        MOV BL,AL                        ;BL = color (INT 10h usa AL)
        MOV BP,CX                        ;BP = primera columna
        ADD SI,CX                        ;SI = última columna + 1
        ADD DI,DX                        ;DI = última línea + 1
    FR_NEXT_LINE:
        CMP DX,DI                        ;¿ya van todas las líneas?
        JAE FR_DONE                      ;si es mayor o igual, salta a FR_DONE
        MOV CX,BP                        ;vuelve a la primera columna
    FR_NEXT_PIXEL:
        CMP CX,SI                        ;¿fin de esta línea?
        JAE FR_LINE_DONE                 ;si es mayor o igual, salta a FR_LINE_DONE
        MOV AH,0Ch                       ;escribe un píxel
        MOV AL,BL                        ;color
        MOV BH,00h                       ;página 0
        INT 10h                          ;CX = columna, DX = línea
        INC CX                           ;siguiente columna
        JMP FR_NEXT_PIXEL                ;salta a FR_NEXT_PIXEL
    FR_LINE_DONE:
        INC DX                           ;siguiente línea
        JMP FR_NEXT_LINE                 ;salta a FR_NEXT_LINE
    FR_DONE:
        POP BP                           ;restaura BP
        POP DI                           ;restaura DI
        POP SI                           ;restaura SI
        POP DX                           ;restaura DX
        POP CX                           ;restaura CX
        POP BX                           ;restaura BX
        POP AX                           ;restaura AX
        RET                              ;regresa a quien la llamó
    FILL_RECT ENDP

;-----------------------------------------------------------------------------
; DRAW_SPRITE - dibuja una imagen escrita como texto: '.' vacío, '1' '2' '3' color
;   ENTRADA: SI -> dibujo, CX, DX = posición, SPR_W, SPR_H = tamaño,
;            SPR_MODE = opaco / transparente / XOR, SPR_MIRROR = 1 -> en espejo
;-----------------------------------------------------------------------------
    DRAW_SPRITE PROC NEAR                ;ENTRADA: SI -> dibujo, CX,DX = posición
        PUSH AX                          ;         SPR_W, SPR_H, SPR_MODE, SPR_MIRROR
        PUSH BX                          ;texto del dibujo: '.' vacío, '1'-'3' color
        PUSH CX                          ;guarda CX
        PUSH DX                          ;guarda DX
        PUSH SI                          ;guarda SI
        PUSH DI                          ;guarda DI
        PUSH BP                          ;guarda BP
        MOV BP,CX                        ;BP = x izquierda
        MOV AX,SPR_H                     ;filas a dibujar
        MOV SPR_ROWS_LEFT,AX             ;SPR_ROWS_LEFT = AX
    DSP_NEXT_ROW:
        XOR DI,DI                        ;DI = columna dentro del dibujo
    DSP_NEXT_PIXEL:
        MOV AL,[SI]                      ;carácter de este píxel
        INC SI                           ;SI = SI + 1
        CMP AL,'.'                       ;¿vacío?
        JNE DSP_COLORED                  ;si no son iguales, salta a DSP_COLORED
        CMP SPR_MODE,SPRITE_OPAQUE       ;'.': negro, o nada
        JNE DSP_SKIP                     ;si no son iguales, salta a DSP_SKIP
        XOR AL,AL                        ;opaco: color 0 (negro)
        JMP DSP_PLOT                     ;salta a DSP_PLOT
    DSP_COLORED:
        SUB AL,'0'                       ;'1'..'3' -> 1..3
        CMP SPR_MODE,SPRITE_XOR          ;¿modo XOR?
        JNE DSP_PLOT                     ;si no son iguales, salta a DSP_PLOT
        OR AL,XOR_PIXEL                  ;bit 7 = XOR
    DSP_PLOT:
        MOV CX,DI                        ;x = izquierda + columna
        CMP SPR_MIRROR,0                 ;(en espejo: izquierda + ancho - 1 - columna)
        JE DSP_NO_MIRROR                 ;si son iguales, salta a DSP_NO_MIRROR
        NEG CX                           ;CX = -CX
        ADD CX,SPR_W                     ;CX = CX + SPR_W
        DEC CX                           ;CX = CX - 1
    DSP_NO_MIRROR:
        ADD CX,BP                        ;CX = CX + BP
        MOV AH,0Ch                       ;escribe un píxel
        MOV BH,00h                       ;página 0
        INT 10h                          ;servicio 10h del BIOS
    DSP_SKIP:
        INC DI                           ;siguiente columna
        CMP DI,SPR_W                     ;compara DI con SPR_W
        JB DSP_NEXT_PIXEL                ;si es menor, salta a DSP_NEXT_PIXEL
        INC DX                           ;siguiente fila
        DEC SPR_ROWS_LEFT                ;SPR_ROWS_LEFT = SPR_ROWS_LEFT - 1
        JNZ DSP_NEXT_ROW                 ;si no es cero, salta a DSP_NEXT_ROW
        POP BP                           ;restaura BP
        POP DI                           ;restaura DI
        POP SI                           ;restaura SI
        POP DX                           ;restaura DX
        POP CX                           ;restaura CX
        POP BX                           ;restaura BX
        POP AX                           ;restaura AX
        RET                              ;regresa a quien la llamó
    DRAW_SPRITE ENDP

;-----------------------------------------------------------------------------
; PRINT_STRING - escribe un texto en modo gráfico con la fuente 8x8 del BIOS
;   (INT 10h AH=0Eh, como en el episodio "Displaying Text")
;   ENTRADA: SI -> texto que termina en '$', DH = fila, DL = columna, BL = color
;-----------------------------------------------------------------------------
    PRINT_STRING PROC NEAR               ;ENTRADA: SI -> texto que termina en '$',
        PUSH AX                          ;         DH = fila, DL = columna, BL = color
        PUSH BX                          ;guarda BX
        PUSH SI                          ;guarda SI
        MOV AH,02h                       ;pone la posición del cursor
        MOV BH,00h                       ;página 0
        INT 10h                          ;servicio 10h del BIOS
    PS_NEXT_CHAR:
        MOV AL,[SI]                      ;siguiente letra
        CMP AL,'$'                       ;¿fin del texto?
        JE PS_DONE                       ;si son iguales, salta a PS_DONE
        MOV AH,0Eh                       ;teletipo: escribe AL, avanza el cursor
        MOV BH,00h                       ;página 0 (BL = color en modo gráfico)
        INT 10h                          ;servicio 10h del BIOS
        INC SI                           ;SI = SI + 1
        JMP PS_NEXT_CHAR                 ;salta a PS_NEXT_CHAR
    PS_DONE:
        POP SI                           ;restaura SI
        POP BX                           ;restaura BX
        POP AX                           ;restaura AX
        RET                              ;regresa a quien la llamó
    PRINT_STRING ENDP

;-----------------------------------------------------------------------------
; PRINT_CENTERED - escribe un texto centrado en una fila
;   ENTRADA: SI -> texto que termina en '$', DH = fila, BL = color
;-----------------------------------------------------------------------------
    PRINT_CENTERED PROC NEAR             ;ENTRADA: SI -> texto, DH = fila, BL = color
        PUSH AX                          ;columna = (40 - largo) / 2
        PUSH DX                          ;guarda DX
        PUSH SI                          ;guarda SI
        XOR AX,AX                        ;AX = largo del texto
    PC_COUNT:
        CMP BYTE PTR [SI],'$'            ;¿fin del texto?
        JE PC_COUNTED                    ;si son iguales, salta a PC_COUNTED
        INC AX                           ;una letra más
        INC SI                           ;SI = SI + 1
        JMP PC_COUNT                     ;salta a PC_COUNT
    PC_COUNTED:
        POP SI                           ;SI -> inicio del texto otra vez
        MOV DL,40                        ;DL = (40 - largo) / 2
        SUB DL,AL                        ;DL = DL - AL
        SHR DL,1                         ;DL = DL / 2
        CALL PRINT_STRING                ;escribe el texto
        POP DX                           ;restaura DX
        POP AX                           ;restaura AX
        RET                              ;regresa a quien la llamó
    PRINT_CENTERED ENDP

;-----------------------------------------------------------------------------
; PRINT_NUMBER - escribe un número de 5 dígitos (00000 - 65535)
;   ENTRADA: AX = valor, DH = fila, DL = columna, BL = color
;-----------------------------------------------------------------------------
    PRINT_NUMBER PROC NEAR               ;ENTRADA: AX = valor (5 dígitos),
        PUSH AX                          ;         DH = fila, DL = columna, BL = color
        PUSH CX                          ;guarda CX
        PUSH DX                          ;guarda DX
        PUSH SI                          ;guarda SI
        PUSH DI                          ;guarda DI
        PUSH DX                          ;guarda la posición en pantalla
        MOV SI,OFFSET NUMBER_BUFFER+4    ;llena el búfer desde el último dígito
        MOV CX,5                         ;5 dígitos
        MOV DI,10                        ;divide entre 10
    PN_NEXT_DIGIT:
        XOR DX,DX                        ;DX:AX = valor
        DIV DI                           ;AX = AX / 10, DX = residuo
        ADD DL,'0'                       ;dígito -> carácter ASCII
        MOV [SI],DL                      ;lo escribe en el búfer
        DEC SI                           ;siguiente dígito hacia la izquierda
        LOOP PN_NEXT_DIGIT               ;CX = CX - 1, repite hasta 0
        POP DX                           ;posición en pantalla
        MOV SI,OFFSET NUMBER_BUFFER      ;escribe los 5 dígitos
        CALL PRINT_STRING                ;escribe el texto
        POP DI                           ;restaura DI
        POP SI                           ;restaura SI
        POP DX                           ;restaura DX
        POP CX                           ;restaura CX
        POP AX                           ;restaura AX
        RET                              ;regresa a quien la llamó
    PRINT_NUMBER ENDP

;=============================================================================
;  SONIDO (PARLANTE DE LA PC)
;  El canal 2 del PIT genera una onda cuadrada de 1193180 / divisor Hz y
;  los bits 0-1 del puerto 61h la conectan al parlante.
;=============================================================================

;-----------------------------------------------------------------------------
; START_TONE - empieza un tono en el parlante de la PC (sigue sonando)
;   ENTRADA: AX = divisor (1193180 / frecuencia)
;-----------------------------------------------------------------------------
    START_TONE PROC NEAR                 ;ENTRADA: AX = divisor
        PUSH AX                          ;guarda AX
        PUSH AX                          ;(necesitamos AX dos veces)
        MOV AL,0B6h                      ;canal 2, byte bajo+alto, onda cuadrada
        OUT 43h,AL                       ;puerto de comandos del PIT
        POP AX                           ;restaura AX
        OUT 42h,AL                       ;byte bajo del divisor
        MOV AL,AH                        ;AL = AH
        OUT 42h,AL                       ;byte alto del divisor
        IN AL,61h                        ;lee el puerto de control del parlante
        OR AL,03h                        ;parlante encendido
        OUT 61h,AL                       ;escribe AL en el puerto 61h
        MOV MUSIC_ON_SPEAKER,0           ;(el parlante toca algo nuevo;
        POP AX                           ; MUSIC_TICK lo pone para la música)
        RET                              ;regresa a quien la llamó
    START_TONE ENDP

;-----------------------------------------------------------------------------
; PLAY_SOUND - un pitido que no detiene el juego: UPDATE_SOUND lo apaga
;   después de CL cuadros
;   ENTRADA: AX = divisor, CL = cuadros
;-----------------------------------------------------------------------------
    PLAY_SOUND PROC NEAR                 ;ENTRADA: AX = divisor, CL = cuadros
        CALL START_TONE                  ;el juego sigue corriendo: UPDATE_SOUND
        MOV SOUND_TIMER,CL               ;lo apaga después de CL cuadros
        RET                              ;regresa a quien la llamó
    PLAY_SOUND ENDP

;-----------------------------------------------------------------------------
; SPEAKER_OFF - silencio
;-----------------------------------------------------------------------------
    SPEAKER_OFF PROC NEAR
        PUSH AX                          ;guarda AX
        IN AL,61h                        ;puerto de control del parlante
        AND AL,0FCh                      ;parlante apagado (bits 0 y 1 = 0)
        OUT 61h,AL                       ;escribe AL en el puerto 61h
        MOV SOUND_TIMER,0                ;ningún pitido sonando
        MOV MUSIC_ON_SPEAKER,0           ;tampoco ninguna nota de música
        POP AX                           ;restaura AX
        RET                              ;regresa a quien la llamó
    SPEAKER_OFF ENDP

;-----------------------------------------------------------------------------
; UPDATE_SOUND - descuenta los cuadros del pitido actual
;-----------------------------------------------------------------------------
    UPDATE_SOUND PROC NEAR               ;se llama una vez por cuadro
        CMP SOUND_TIMER,0                ;ningún pitido sonando
        JE US_DONE                       ;si son iguales, salta a US_DONE
        DEC SOUND_TIMER                  ;un cuadro menos
        JNZ US_DONE                      ;si no es cero, salta a US_DONE
        CALL SPEAKER_OFF                 ;se acabó el tiempo: silencio
    US_DONE:
        RET                              ;regresa a quien la llamó
    UPDATE_SOUND ENDP

;-----------------------------------------------------------------------------
; PLAY_MELODY - toca una lista de notas (el juego espera hasta que termina)
;   ENTRADA: SI -> (divisor, tics), (divisor, tics) ... 0
;-----------------------------------------------------------------------------
    PLAY_MELODY PROC NEAR                ;ENTRADA: SI -> (divisor, tics) ... 0
        PUSH AX                          ;detiene el juego hasta que termina
        PUSH CX                          ;guarda CX
        PUSH SI                          ;guarda SI
    PM_NEXT_NOTE:
        MOV AX,[SI]                      ;divisor de la nota
        CMP AX,0                         ;¿fin de la melodía?
        JE PM_END                        ;si son iguales, salta a PM_END
        CALL START_TONE                  ;la toca
        MOV CX,[SI+2]                    ;durante esta cantidad de tics
        CALL DELAY_TICKS                 ;espera CX tics
        ADD SI,4                         ;siguiente nota
        JMP PM_NEXT_NOTE                 ;salta a PM_NEXT_NOTE
    PM_END:
        CALL SPEAKER_OFF                 ;silencio
        POP SI                           ;restaura SI
        POP CX                           ;restaura CX
        POP AX                           ;restaura AX
        RET                              ;regresa a quien la llamó
    PLAY_MELODY ENDP

;-----------------------------------------------------------------------------
; START_MUSIC - empieza una música que suena (y se repite) mientras el programa
;   sigue trabajando. MUSIC_TICK se debe llamar una vez por tic (una vez por
;   cuadro en el juego).
;   ENTRADA: SI -> (divisor, tics) ... 0     (divisor NOTE_REST = silencio)
;-----------------------------------------------------------------------------
    START_MUSIC PROC NEAR                ;ENTRADA: SI -> música
        MOV MUSIC_START,SI               ;recuerda el inicio (para repetirla)
        MOV MUSIC_PTR,SI                 ;primera nota
        MOV MUSIC_LEFT,0                 ;empieza en el siguiente tic
        RET                              ;regresa a quien la llamó
    START_MUSIC ENDP

;-----------------------------------------------------------------------------
; STOP_MUSIC - se acaba la música de fondo y se silencia el parlante
;-----------------------------------------------------------------------------
    STOP_MUSIC PROC NEAR
        MOV MUSIC_PTR,0                  ;sin música
        MOV MUSIC_START,0                ;(ninguna música elegida)
        CALL SPEAKER_OFF                 ;silencio
        RET                              ;regresa a quien la llamó
    STOP_MUSIC ENDP

;-----------------------------------------------------------------------------
; MUSIC_TICK - un paso de la música de fondo (una vez por tic):
;   - cuando una nota termina, se lee la siguiente (en el 0, la música se repite)
;   - el último tic de una nota es silencio (notas separadas y con vida)
;   - un efecto de sonido del juego va primero: mientras corre SOUND_TIMER
;     la música no toca el parlante; después su nota vuelve a sonar
;   El parlante solo se programa cuando cambia la nota que hay que tocar.
;-----------------------------------------------------------------------------
    MUSIC_TICK PROC NEAR
        CMP MUSIC_PTR,0                  ;¿no suena música?
        JE MT_DONE                       ;si son iguales, salta a MT_DONE
        PUSH AX                          ;guarda AX
        PUSH SI                          ;guarda SI
        CMP MUSIC_LEFT,0                 ;¿terminó la nota actual?
        JNE MT_COUNT                     ;si no son iguales, salta a MT_COUNT
        MOV SI,MUSIC_PTR                 ;SI -> siguiente nota
        CMP WORD PTR [SI],0              ;¿fin de la música?
        JNE MT_READ                      ;si no son iguales, salta a MT_READ
        MOV SI,MUSIC_START               ;sí: vuelve a la primera nota
    MT_READ:
        MOV AX,[SI]                      ;divisor de la nota
        MOV MUSIC_NOTE,AX                ;MUSIC_NOTE = AX
        MOV AX,[SI+2]                    ;su duración en tics
        MOV MUSIC_LEN,AX                 ;MUSIC_LEN = AX
        MOV MUSIC_LEFT,AX                ;MUSIC_LEFT = AX
        ADD SI,4                         ;la nota que sigue
        MOV MUSIC_PTR,SI                 ;MUSIC_PTR = SI
    MT_COUNT:
        DEC MUSIC_LEFT                   ;se usa un tic de la nota

        CMP SOUND_TIMER,0                ;está sonando un efecto:
        JNE MT_END                       ;va primero
        MOV AX,MUSIC_NOTE                ;¿qué nota debe sonar ahora?
        CMP AX,NOTE_REST                 ;un silencio: callar
        JE MT_SILENCE                    ;si son iguales, salta a MT_SILENCE
        CMP MUSIC_LEFT,0                 ;último tic de una nota larga:
        JNE MT_PLAY                      ;silencio corto
        CMP MUSIC_LEN,1                  ;compara MUSIC_LEN con 1
        JA MT_SILENCE                    ;si es mayor, salta a MT_SILENCE
    MT_PLAY:
        CMP AX,MUSIC_ON_SPEAKER          ;¿ya está sonando?
        JE MT_END                        ;si son iguales, salta a MT_END
        CALL START_TONE                  ;toca la nota
        MOV MUSIC_ON_SPEAKER,AX          ;(la música tiene el parlante)
        JMP MT_END                       ;salta a MT_END
    MT_SILENCE:
        CMP MUSIC_ON_SPEAKER,0           ;¿está sonando una nota de música?
        JE MT_END                        ;si son iguales, salta a MT_END
        CALL SPEAKER_OFF                 ;sí: silencio
    MT_END:
        POP SI                           ;restaura SI
        POP AX                           ;restaura AX
    MT_DONE:
        RET                              ;regresa a quien la llamó
    MUSIC_TICK ENDP

;-----------------------------------------------------------------------------
; DELAY_TICKS - espera CX tics del reloj del BIOS (18,2 por segundo)
;   ENTRADA: CX = tics
;-----------------------------------------------------------------------------
    DELAY_TICKS PROC NEAR                ;ENTRADA: CX = tics de 55 ms a esperar
        PUSH AX                          ;guarda AX
        PUSH BX                          ;guarda BX
        PUSH CX                          ;guarda CX
        PUSH ES                          ;guarda ES
        MOV AX,0040h                     ;área de datos del BIOS: el contador de tics en
        MOV ES,AX                        ;0040:006C sube 18,2 veces por segundo
        MOV BX,006Ch                     ;BX = 006Ch
        JCXZ DT_DONE                     ;0 tics: nada que esperar
    DT_NEXT_TICK:
        MOV AX,ES:[BX]                   ;valor actual del contador
    DT_WAIT:
        CMP AX,ES:[BX]                   ;espera hasta que cambie el contador
        JE DT_WAIT                       ;si son iguales, salta a DT_WAIT
        LOOP DT_NEXT_TICK                ;CX = CX - 1, hasta 0
    DT_DONE:
        POP ES                           ;restaura ES
        POP CX                           ;restaura CX
        POP BX                           ;restaura BX
        POP AX                           ;restaura AX
        RET                              ;regresa a quien la llamó
    DELAY_TICKS ENDP

;-----------------------------------------------------------------------------
; WAIT_NEXT_TICK - espera un tic (un paso de animación de los menús)
;-----------------------------------------------------------------------------
    WAIT_NEXT_TICK PROC NEAR             ;un paso de 55 ms de los menús
        PUSH CX                          ;guarda CX
        MOV CX,1                         ;1 tic
        CALL DELAY_TICKS                 ;espera CX tics
        POP CX                           ;restaura CX
        RET                              ;regresa a quien la llamó
    WAIT_NEXT_TICK ENDP

;=============================================================================
;  VARIOS
;=============================================================================

;-----------------------------------------------------------------------------
; RANDOM - números pseudoaleatorios (generador congruencial lineal)
;   SALIDA: AX = número al azar (el byte alto AH es la parte más aleatoria)
;-----------------------------------------------------------------------------
    RANDOM PROC NEAR                     ;SALIDA: AX = número pseudoaleatorio
        PUSH DX                          ;generador congruencial lineal:
        MOV AX,RANDOM_SEED               ;semilla = semilla * 25173 + 13849
        MOV DX,25173                     ;DX = 25173
        MUL DX                           ;DX:AX = semilla * 25173
        ADD AX,13849                     ;(solo se guarda la palabra baja)
        MOV RANDOM_SEED,AX               ;usa el byte alto (AH): es la
        POP DX                           ;parte más aleatoria
        RET                              ;regresa a quien la llamó
    RANDOM ENDP

;-----------------------------------------------------------------------------
; FLUSH_KEYBOARD - vacía el búfer de teclado del BIOS
;-----------------------------------------------------------------------------
    FLUSH_KEYBOARD PROC NEAR             ;vacía el búfer de teclado del BIOS
    FK_NEXT:
        MOV AH,01h                       ;¿hay alguna tecla esperando?
        INT 16h                          ;servicio 16h del BIOS
        JZ FK_DONE                       ;no -> listo
        MOV AH,00h                       ;sí -> la lee y la olvida
        INT 16h                          ;servicio 16h del BIOS
        JMP FK_NEXT                      ;salta a FK_NEXT
    FK_DONE:
        RET                              ;regresa a quien la llamó
    FLUSH_KEYBOARD ENDP

;-----------------------------------------------------------------------------
; INIT_MOUSE - busca un controlador de ratón (INT 33h); el juego también
;   funciona sin él
;-----------------------------------------------------------------------------
    INIT_MOUSE PROC NEAR                 ;¿hay controlador de ratón?
        PUSH ES                          ;guarda ES
        XOR AX,AX                        ;el vector de INT 33h no debe estar vacío
        MOV ES,AX                        ;(tabla de interrupciones en 0000:0000)
        MOV BX,33h*4                     ;4 bytes por interrupción
        MOV AX,ES:[BX]                   ;desplazamiento de la rutina
        OR AX,ES:[BX+2]                  ;OR segmento de la rutina
        POP ES                           ;restaura ES
        JZ IM_DONE                       ;ambos 0 -> no hay controlador
        MOV AX,0000h                     ;reinicia el controlador del ratón
        INT 33h                          ;AX = FFFFh si hay un ratón instalado
        CMP AX,0FFFFh                    ;compara AX con 0FFFFh
        JNE IM_DONE                      ;si no son iguales, salta a IM_DONE
        MOV MOUSE_PRESENT,1              ;(el cursor del ratón queda oculto)
    IM_DONE:
        RET                              ;regresa a quien la llamó
    INIT_MOUSE ENDP

;-----------------------------------------------------------------------------
; DISCARD_MOUSE_INPUT - olvida los movimientos y clics del ratón hechos hasta ahora
;-----------------------------------------------------------------------------
    DISCARD_MOUSE_INPUT PROC NEAR        ;olvida movimientos y clics hasta ahora
        CMP MOUSE_PRESENT,0              ;no hay ratón -> nada que hacer
        JE DMI_DONE                      ;si son iguales, salta a DMI_DONE
        MOV AX,000Bh                     ;lee (y reinicia) el movimiento
        INT 33h                          ;servicio 33h del BIOS/DOS
        MOV AX,0005h                     ;lee (y reinicia) los clics
        MOV BX,0000h                     ;BX = 0000h
        INT 33h                          ;servicio 33h del BIOS/DOS
    DMI_DONE:
        RET                              ;regresa a quien la llamó
    DISCARD_MOUSE_INPUT ENDP

;-----------------------------------------------------------------------------
; SET_KEYBOARD_RATE - repetición de teclas más rápida (INT 16h, AH=03h) para que
;   al mantener una flecha la paleta se mueva suave
;-----------------------------------------------------------------------------
    SET_KEYBOARD_RATE PROC NEAR          ;repetición: 250 ms de espera, 30 por s
        MOV AH,03h                       ;pone la velocidad de repetición
        MOV AL,05h                       ;subfunción: velocidad y espera
        MOV BH,00h                       ;espera de 250 ms
        MOV BL,00h                       ;30 repeticiones por segundo
        INT 16h                          ;servicio 16h del BIOS
        RET                              ;regresa a quien la llamó
    SET_KEYBOARD_RATE ENDP

;-----------------------------------------------------------------------------
; RESTORE_KEYBOARD_RATE - la repetición de teclas normal otra vez (al salir)
;-----------------------------------------------------------------------------
    RESTORE_KEYBOARD_RATE PROC NEAR      ;valores normales: 500 ms, 10,9 por s
        MOV AH,03h                       ;pone la velocidad de repetición
        MOV AL,05h                       ;subfunción: velocidad y espera
        MOV BH,01h                       ;espera de 500 ms
        MOV BL,0Bh                       ;10,9 repeticiones por segundo
        INT 16h                          ;servicio 16h del BIOS
        RET                              ;regresa a quien la llamó
    RESTORE_KEYBOARD_RATE ENDP

;-----------------------------------------------------------------------------
; CONCLUDE_EXIT_GAME - modo texto y de vuelta a DOS (como en "Exit Program")
;-----------------------------------------------------------------------------
    CONCLUDE_EXIT_GAME PROC NEAR         ;de vuelta al modo texto y a DOS
        CALL SPEAKER_OFF                 ;silencio
        CALL RESTORE_KEYBOARD_RATE       ;teclado normal
        MOV AH,00h                       ;pone el modo de video
        MOV AL,03h                       ;modo texto 80x25 a color
        INT 10h                          ;servicio 10h del BIOS

        MOV AH,4Ch                       ;termina el programa
        MOV AL,00h                       ;código de retorno 0
        INT 21h                          ;servicio 21h de DOS
    CONCLUDE_EXIT_GAME ENDP

CODE ENDS
END MAIN                                ;el programa empieza en MAIN
