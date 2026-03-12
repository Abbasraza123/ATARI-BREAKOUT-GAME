org 100h

VIDEO_SEG        equ 0B800h
SCREEN_COLS      equ 80
SCREEN_ROWS      equ 25

BRICKS_ROWS      equ 4
BRICKS_PER_ROW   equ 15
BRICK_WIDTH      equ 4
BRICKS_START_ROW equ 3
BRICKS_START_COL equ 10
BRICKS_TOTAL     equ BRICKS_ROWS*BRICKS_PER_ROW

PADDLE_ROW       equ 22
PADDLE_WIDTH     equ 9
PADDLE_SPEED     equ 3

STATE_WELCOME    equ 0
STATE_PLAYING    equ 1
STATE_GAMEOVER   equ 3
STATE_WON        equ 4

start:
    mov ax, 3
    int 10h

    call init_game

main_loop:
    mov al, [game_state]

    cmp al, STATE_WELCOME
    jne .check_play
    jmp welcome_state

.check_play:
    cmp al, STATE_PLAYING
    jne .check_over
    jmp game_playing

.check_over:
    cmp al, STATE_GAMEOVER
    jne .check_won
    jmp game_over_screen

.check_won:
    cmp al, STATE_WON
    jne .loop_again
    jmp game_won_screen

.loop_again:
    jmp main_loop


; =====================================================
; STATES
; =====================================================

welcome_state:
    call draw_welcome_screen

welcome_wait_key:
    mov ah, 1
    int 16h
    jz welcome_wait_key

    mov ah, 0
    int 16h

    cmp ah, 1
    jne .check_enter
    jmp exit_program

.check_enter:
    cmp ah, 1Ch
    jne welcome_wait_key

    mov byte [game_state], STATE_PLAYING
    call full_redraw
    jmp main_loop


game_playing:
    call erase_old_ball
    call erase_old_paddle

    call check_keyboard
    call update_ball
    call check_collisions

    call draw_paddle
    call draw_ball
    call draw_hud

    mov cx, 1
    mov dx, 45000
    mov ah, 86h
    int 15h
    jmp main_loop


game_over_screen:
    call clear_screen

    mov dh, 10
    mov dl, 33
    call set_cursor
    mov si, msg_game_over
    call print_string

    mov dh, 12
    mov dl, 29
    call set_cursor
    mov si, final_score_text
    call print_string
    mov ax, [score]
    call print_number

    mov dh, 14
    mov dl, 20
    call set_cursor
    mov si, msg_restart_exit
    call print_string

go_wait:
    mov ah, 0
    int 16h

    cmp ah, 1
    jne .check_r
    jmp exit_program

.check_r:
    cmp al, 'r'
    je .restart
    cmp al, 'R'
    je .restart
    jmp go_wait

.restart:
    call init_game
    jmp main_loop


game_won_screen:
    call clear_screen

    mov dh, 10
    mov dl, 35
    call set_cursor
    mov si, msg_won
    call print_string

    mov dh, 12
    mov dl, 29
    call set_cursor
    mov si, final_score_text
    call print_string
    mov ax, [score]
    call print_number

    mov dh, 14
    mov dl, 20
    call set_cursor
    mov si, msg_restart_exit
    call print_string

won_wait:
    mov ah, 0
    int 16h

    cmp ah, 1
    jne .check_r
    jmp exit_program

.check_r:
    cmp al, 'r'
    je .restart
    cmp al, 'R'
    je .restart
    jmp won_wait

.restart:
    call init_game
    jmp main_loop


exit_program:
    mov ax, 3
    int 10h
    mov ax, 4C00h
    int 21h


; =====================================================
; INIT
; =====================================================

init_game:
    mov word [paddle_x], 35
    mov word [old_paddle_x], 35

    mov byte [lives], 3
    mov word [score], 0
    mov byte [game_state], STATE_WELCOME

    call reset_ball_on_paddle
    call init_bricks
    ret


reset_ball_on_paddle:
    mov ax, [paddle_x]
    add ax, 4
    mov [ball_x], ax
    mov [old_ball_x], ax

    mov word [ball_y], 20
    mov word [old_ball_y], 20

    mov word [ball_vx], 0
    mov word [ball_vy], -1
    ret


init_bricks:
    mov cx, BRICKS_TOTAL
    mov di, bricks

.init_loop:
    mov byte [di], 1
    inc di
    loop .init_loop
    ret


; =====================================================
; DRAWING
; =====================================================

full_redraw:
    call clear_screen
    call draw_border
    call draw_bricks
    call draw_paddle
    call draw_ball
    call draw_hud
    ret


clear_screen:
    push ax
    push cx
    push di
    push es

    mov ax, VIDEO_SEG
    mov es, ax
    xor di, di
    mov ax, 0720h
    mov cx, SCREEN_COLS*SCREEN_ROWS
    rep stosw

    pop es
    pop di
    pop cx
    pop ax
    ret


draw_border:
    push cx
    mov cx, 80
    mov dl, 0

.top_loop:
    mov dh, 1
    mov al, '='
    mov bl, 08h
    call print_at_char
    inc dl
    loop .top_loop
    pop cx
    ret


print_at_char:
    push ax
    push bx
    push cx
    push dx
    push di
    push es

    xor cx, cx
    mov cl, al
    mov ch, bl

    mov ax, VIDEO_SEG
    mov es, ax

    xor ax, ax
    mov al, dh
    mov bl, 80
    mul bl

    xor bx, bx
    mov bl, dl
    add ax, bx
    shl ax, 1
    mov di, ax

    mov ax, cx
    mov [es:di], ax

    pop es
    pop di
    pop dx
    pop cx
    pop bx
    pop ax
    ret


draw_bricks:
    mov si, bricks
    mov byte [row_counter], 0

.row_loop:
    mov byte [col_counter], 0

.col_loop:
    cmp byte [si], 0
    je .next_brick

    ; brick_y = BRICKS_START_ROW + row_counter
    xor ax, ax
    mov al, [row_counter]
    add ax, BRICKS_START_ROW
    mov [brick_y], ax

    ; brick_x = BRICKS_START_COL + (col_counter * BRICK_WIDTH)
    xor ax, ax
    mov al, [col_counter]
    mov bl, BRICK_WIDTH
    mul bl
    add ax, BRICKS_START_COL
    mov [brick_x], ax

    ; choose row color
    xor bx, bx
    mov bl, [row_counter]
    mov bl, [brick_colors + bx]

    ; draw full brick width
    push cx
    mov cx, BRICK_WIDTH
    mov dh, byte [brick_y]
    mov dl, byte [brick_x]

.draw_loop:
    mov al, 219
    call print_at_char
    inc dl
    loop .draw_loop
    pop cx

.next_brick:
    inc si
    inc byte [col_counter]
    cmp byte [col_counter], BRICKS_PER_ROW
    jl .col_loop

    inc byte [row_counter]
    cmp byte [row_counter], BRICKS_ROWS
    jl .row_loop
    ret


draw_paddle:
    mov ax, [paddle_x]
    mov [old_paddle_x], ax

    mov dh, PADDLE_ROW
    mov dl, byte [paddle_x]
    mov al, '='
    mov bl, 1Fh

    push cx
    mov cx, PADDLE_WIDTH

.paddle_loop:
    push dx
    call print_at_char
    pop dx
    inc dl
    loop .paddle_loop
    pop cx
    ret


erase_old_paddle:
    mov dh, PADDLE_ROW
    mov dl, byte [old_paddle_x]
    mov al, ' '
    mov bl, 07h

    push cx
    mov cx, PADDLE_WIDTH

.erase_p_loop:
    push dx
    call print_at_char
    pop dx
    inc dl
    loop .erase_p_loop
    pop cx
    ret


draw_ball:
    mov ax, [ball_x]
    mov [old_ball_x], ax
    mov ax, [ball_y]
    mov [old_ball_y], ax

    mov dh, byte [ball_y]
    mov dl, byte [ball_x]
    mov al, 'O'
    mov bl, 0Fh
    call print_at_char
    ret


erase_old_ball:
    mov dh, byte [old_ball_y]
    mov dl, byte [old_ball_x]
    mov al, ' '
    mov bl, 07h
    call print_at_char
    ret


draw_hud:
    ; clear HUD line pieces by overwriting text again
    mov dh, 0
    mov dl, 0
    call set_cursor
    mov si, score_text
    call print_string
    mov ax, [score]
    call print_number

    mov dh, 0
    mov dl, 18
    call set_cursor
    mov si, lives_text
    call print_string

    xor ax, ax
    mov al, [lives]
    add al, '0'
    mov [tmp_life], al
    mov byte [tmp_life+1], 0
    mov si, tmp_life
    call print_string

    mov dh, 0
    mov dl, 30
    call set_cursor
    mov si, hud_hint
    call print_string
    ret


; =====================================================
; BALL + COLLISIONS
; =====================================================

update_ball:
    mov ax, [ball_x]
    add ax, [ball_vx]
    mov [ball_x], ax

    cmp ax, 0
    jge .check_right
    mov word [ball_x], 0
    neg word [ball_vx]
    call beep_sound
    jmp .move_vertical

.check_right:
    cmp ax, 79
    jle .move_vertical
    mov word [ball_x], 79
    neg word [ball_vx]
    call beep_sound

.move_vertical:
    mov ax, [ball_y]
    add ax, [ball_vy]
    mov [ball_y], ax

    cmp ax, 2
    jge .check_bottom
    mov word [ball_y], 2
    neg word [ball_vy]
    call beep_sound
    ret

.check_bottom:
    cmp ax, 23
    jle .done

    dec byte [lives]
    call beep_sound
    cmp byte [lives], 0
    jne .reset_ball

    mov byte [game_state], STATE_GAMEOVER
    ret

.reset_ball:
    call reset_ball_on_paddle

.done:
    ret


check_collisions:
    call check_paddle_collision
    call check_brick_collision
    ret


check_paddle_collision:
    mov ax, [ball_y]
    cmp ax, PADDLE_ROW-1
    jne .no_paddle

    mov ax, [ball_vy]
    cmp ax, 1
    jne .no_paddle

    mov ax, [ball_x]
    mov bx, [paddle_x]
    cmp ax, bx
    jl .no_paddle

    mov dx, bx
    add dx, PADDLE_WIDTH-1
    cmp ax, dx
    jg .no_paddle

    neg word [ball_vy]
    mov word [ball_y], PADDLE_ROW-1

    mov bx, [paddle_x]
    add bx, 4

    cmp ax, bx
    je .center
    jl .left

    mov word [ball_vx], 1
    call beep_sound
    ret

.left:
    mov word [ball_vx], -1
    call beep_sound
    ret

.center:
    mov word [ball_vx], 0
    call beep_sound

.no_paddle:
    ret


check_brick_collision:
    mov si, bricks
    mov byte [row_counter], 0

.row_loop:
    mov byte [col_counter], 0

.col_loop:
    cmp byte [si], 0
    je .next_brick

    ; brick_y = BRICKS_START_ROW + row_counter
    xor ax, ax
    mov al, [row_counter]
    add ax, BRICKS_START_ROW
    mov [brick_y], ax

    ; brick_x = BRICKS_START_COL + (col_counter * BRICK_WIDTH)
    xor ax, ax
    mov al, [col_counter]
    mov bl, BRICK_WIDTH
    mul bl
    add ax, BRICKS_START_COL
    mov [brick_x], ax

    ; row must match
    mov ax, [ball_y]
    cmp ax, [brick_y]
    jne .next_brick

    ; check full brick width
    mov ax, [ball_x]
    mov bx, [brick_x]
    cmp ax, bx
    jl .next_brick

    mov dx, bx
    add dx, BRICK_WIDTH-1
    cmp ax, dx
    jg .next_brick

    ; one hit breaks whole brick
    mov byte [si], 0

    ; erase full brick from screen
    push cx
    mov cx, BRICK_WIDTH
    mov dh, byte [brick_y]
    mov dl, byte [brick_x]

.erase_loop:
    mov al, ' '
    mov bl, 07h
    call print_at_char
    inc dl
    loop .erase_loop
    pop cx

    neg word [ball_vy]
    add word [score], 10
    call beep_sound
    call check_win_condition
    ret

.next_brick:
    inc si
    inc byte [col_counter]
    cmp byte [col_counter], BRICKS_PER_ROW
    jl .col_loop

    inc byte [row_counter]
    cmp byte [row_counter], BRICKS_ROWS
    jl .row_loop
    ret


check_win_condition:
    mov si, bricks
    mov cx, BRICKS_TOTAL

.win_loop:
    cmp byte [si], 1
    je .not_won
    inc si
    loop .win_loop

    mov byte [game_state], STATE_WON

.not_won:
    ret


; =====================================================
; KEYBOARD
; =====================================================

check_keyboard:
    mov ah, 1
    int 16h
    jz .done

    mov ah, 0
    int 16h

    cmp ah, 1
    jne .check_left
    jmp exit_program

.check_left:
    cmp ah, 4Bh
    jne .check_right

    mov ax, [paddle_x]
    cmp ax, 1
    jle .done
    sub ax, PADDLE_SPEED
    jns .store_left
    xor ax, ax

.store_left:
    mov [paddle_x], ax
    jmp .done

.check_right:
    cmp ah, 4Dh
    jne .check_restart

    mov ax, [paddle_x]
    cmp ax, 68
    jg .done
    add ax, PADDLE_SPEED
    cmp ax, 71
    jle .store_right
    mov ax, 71

.store_right:
    mov [paddle_x], ax
    jmp .done

.check_restart:
    cmp al, 'r'
    je .restart
    cmp al, 'R'
    je .restart
    jmp .done

.restart:
    call init_game
    call full_redraw

.done:
    ret


; =====================================================
; SOUND
; =====================================================

beep_sound:
    pusha
    in al, 61h
    or al, 3
    out 61h, al

    mov al, 0B6h
    out 43h, al
    mov ax, 1193
    out 42h, al
    mov al, ah
    out 42h, al

    mov cx, 0
    mov dx, 1800h
    mov ah, 86h
    int 15h

    in al, 61h
    and al, 0FCh
    out 61h, al
    popa
    ret


; =====================================================
; TEXT HELPERS
; =====================================================

set_cursor:
    mov [cursor_row], dh
    mov [cursor_col], dl
    ret


print_string:
    push si

.ps_loop:
    lodsb
    cmp al, 0
    je .done
    call print_char
    jmp .ps_loop

.done:
    pop si
    ret


print_char:
    push bx
    mov dh, [cursor_row]
    mov dl, [cursor_col]
    mov bl, 0Fh
    call print_at_char
    inc byte [cursor_col]
    pop bx
    ret


print_number:
    push ax
    push bx
    push cx
    push dx

    cmp ax, 0
    jne .work
    mov al, '0'
    call print_char
    jmp .out

.work:
    mov cx, 0
    mov bx, 10

.div_loop:
    xor dx, dx
    div bx
    add dl, '0'
    push dx
    inc cx
    cmp ax, 0
    jne .div_loop

.print_loop:
    pop ax
    call print_char
    loop .print_loop

.out:
    pop dx
    pop cx
    pop bx
    pop ax
    ret


; =====================================================
; WELCOME SCREEN
; =====================================================

draw_welcome_screen:
    call clear_screen

    mov dh, 3
    mov dl, 20
    call set_cursor
    mov si, msg_welcome
    call print_string

    mov dh, 6
    mov dl, 6
    call set_cursor
    mov si, msg_rules1
    call print_string

    mov dh, 7
    mov dl, 6
    call set_cursor
    mov si, msg_rules2
    call print_string

    mov dh, 8
    mov dl, 6
    call set_cursor
    mov si, msg_rules3
    call print_string

    mov dh, 10
    mov dl, 6
    call set_cursor
    mov si, msg_controls1
    call print_string

    mov dh, 11
    mov dl, 6
    call set_cursor
    mov si, msg_controls2
    call print_string

    mov dh, 13
    mov dl, 6
    call set_cursor
    mov si, msg_start
    call print_string

    mov dh, 14
    mov dl, 6
    call set_cursor
    mov si, msg_exit
    call print_string
    ret


; =====================================================
; DATA
; =====================================================

score_text        db 'Score: ',0
lives_text        db 'Lives: ',0
final_score_text  db 'Final score: ',0
hud_hint          db 'R=Restart  ESC=Exit',0

msg_welcome       db 'BREAKOUT - COAL PROJECT',0
msg_rules1        db 'Goal: break all bricks.',0
msg_rules2        db 'Each brick is 4 columns wide and breaks fully on hit.',0
msg_rules3        db 'You have 3 lives.',0
msg_controls1     db 'LEFT / RIGHT arrows = move paddle faster',0
msg_controls2     db 'R = restart game, ESC = exit',0
msg_start         db 'Press ENTER to start the game.',0
msg_exit          db 'Press ESC anytime to quit.',0

msg_game_over     db 'GAME OVER!',0
msg_won           db 'YOU WON!',0
msg_restart_exit  db 'Press R to restart or ESC to exit.',0

brick_colors      db 0Eh, 0Ah, 0Bh, 0Dh

paddle_x          dw 0
old_paddle_x      dw 0

ball_x            dw 0
ball_y            dw 0
old_ball_x        dw 0
old_ball_y        dw 0
ball_vx           dw 0
ball_vy           dw 0

lives             db 0
score             dw 0
game_state        db 0

bricks            times BRICKS_TOTAL db 0
brick_x           dw 0
brick_y           dw 0
row_counter       db 0
col_counter       db 0

cursor_row        db 0
cursor_col        db 0
tmp_life          db 0,0