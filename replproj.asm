.MODEL SMALL
.STACK 100h
LOCALS @@
JUMPS

.DATA
    prompt      db '>>> $'
    newline     db 13, 10, '$'
    err_msg     db 'Syntax Error', 13, 10, '$'
    msg_undef_var db 'Error: undefined variable', 13, 10, '$'
    eval_err db 0
    
    kw_exit     db 'exit'
    kw_print    db 'print'
    kw_if       db 'if'
    kw_elif     db 'elif'
    kw_else     db 'else'
    kw_while        db 'while'
    while_cond_ptr  dw 0
    while_body_ptr  dw 0

    vars        dw 26 dup(0)        
    vars_defined        dw 26 dup(0)
    in_buf      db 80               
    in_len      db 0                
    in_data     db 82 dup(0)        
    branch_buf  db 82 dup(0)        

.CODE
start:
    mov ax, @data
    mov ds, ax
    mov es, ax                      
    cld



repl_loop:
    mov dx, offset prompt
    mov ah, 09h
    int 21h

    mov dx, offset in_buf
    mov ah, 0Ah
    int 21h

    mov dx, offset newline
    mov ah, 09h
    int 21h

    xor bh, bh
    mov bl, [in_len]
    mov byte ptr in_data[bx], 0

    cmp bl, 0
    je repl_loop
    
    mov byte  ptr eval_err, 0

    mov si, offset in_data
    call exec_line

    jmp repl_loop

exit_prog:
    mov ax, 4C00h
    int 21h

skip_spaces:
    mov al, [si]
    cmp al, ' '
    je @@next
    cmp al, 9
    je @@next
    ret
@@next:
    inc si
    jmp skip_spaces

is_ident_char:
    cmp al, 'a'
    jl @@chk_upper
    cmp al, 'z'
    jle @@is_id
@@chk_upper:
    cmp al, 'A'
    jl @@chk_digit
    cmp al, 'Z'
    jle @@is_id
@@chk_digit:
    cmp al, '0'
    jl @@chk_under
    cmp al, '9'
    jle @@is_id
@@chk_under:
    cmp al, '_'
    je @@is_id
    clc
    ret
@@is_id:
    stc
    ret


match_kw_exact:
    push si
    push di
    push cx
    repe cmpsb
    pop cx
    pop di
    jne @@no_match
    pop si
    push si
    add si, cx
    mov al, [si]
    call is_ident_char
    jc @@no_match_keep_si
    pop si
    xor ax, ax
    ret
@@no_match_keep_si:
    pop si
    or ax, 1
    ret
@@no_match:
    pop si
    or ax, 1
    ret

parse_val:
    call skip_spaces
    mov al, [si]

    cmp al, '('
    jne @@not_paren
    inc si
    call eval_expr
    push ax
    call skip_spaces
    cmp byte ptr [si], ')'
    jne @@paren_err
    inc si
    pop ax
    ret
@@paren_err:
    pop ax
    mov dx, offset err_msg
    mov ah, 09h
    int 21h
    xor ax, ax
    ret

@@not_paren:
    xor dx, dx
    cmp al, '-'
    jne @@check_var
    mov dx, 1
    inc si
    call skip_spaces
    mov al, [si]

@@check_var:
    cmp al, 'a'
    jl @@parse_num
    cmp al, 'z'
    jg @@parse_num

    inc si
    sub al, 'a'
    xor ah, ah
    mov di, ax
    cmp vars_defined[di], 0
    je  @@undef_var_err

    mov bx, ax
    shl bx, 1
    mov ax, vars[bx]
    jmp @@apply_sign

@@undef_var_err:
    push ds
    mov  ax, @data
    mov  ds, ax
    mov  dx, offset msg_undef_var
    mov  ah, 09h
    int  21h
    pop  ds
    mov byte ptr eval_err , 1
    xor  ax, ax
    stc
    ret

@@parse_num:
    xor ax, ax
    mov cx, 10
@@digit_loop:
    mov bl, [si]
    cmp bl, '0'
    jl @@apply_sign
    cmp bl, '9'
    jg @@apply_sign
    sub bl, '0'
    xor bh, bh
    push dx
    mul cx
    pop dx
    add ax, bx
    inc si
    jmp @@digit_loop

@@apply_sign:
    cmp dx, 1
    jne @@done
    neg ax
@@done:
    ret


eval_expr:
    call parse_val
    push ax
    call skip_spaces
    mov al, [si]

    cmp al, '+'
    je @@op_add
    cmp al, '-'
    je @@op_sub
    cmp al, '*'
    je @@op_mul
    cmp al, '/'
    je @@op_div
    cmp al, '&'
    je @@op_and
    cmp al, '|'
    je @@op_or
    cmp al, '='
    je @@check_eq
    cmp al, '!'
    je @@check_neq
    cmp al, '<'
    jne @@not_lt
    jmp @@check_lt
@@not_lt:
    cmp al, '>'
    jne @@not_gt
    jmp @@check_gt
@@not_gt:

    pop ax
    ret

@@op_add:
    inc si
    call parse_val
    mov bx, ax
    pop ax
    add ax, bx
    ret

@@op_sub:
    inc si
    call parse_val
    mov bx, ax
    pop ax
    sub ax, bx
    ret
    
@@op_mul:
    inc si
    call parse_val
    mov bx, ax
    pop ax
    imul bx
    ret

@@op_div:
    inc si
    call parse_val
    mov bx, ax
    pop ax
    cmp bx, 0
    je @@div_zero
    cwd
    idiv bx
    ret
@@div_zero:
    xor ax, ax
    ret

@@op_and:
    inc si
    call parse_val
    mov bx, ax
    pop ax
    cmp ax, 0
    je @@ret_false
    cmp bx, 0
    je @@ret_false
    mov ax, 1
    ret

@@op_or:
    inc si
    call parse_val
    mov bx, ax
    pop ax
    cmp ax, 0
    jne @@ret_true
    cmp bx, 0
    jne @@ret_true
    xor ax, ax
    ret

@@check_eq:
    cmp byte ptr [si+1], '='
    jne @@single_val
    add si, 2
    call parse_val
    mov bx, ax
    pop ax
    cmp ax, bx
    je @@ret_true
    jmp @@ret_false

@@check_neq:
    cmp byte ptr [si+1], '='
    jne @@single_val
    add si, 2
    call parse_val
    mov bx, ax
    pop ax
    cmp ax, bx
    jne @@ret_true
    jmp @@ret_false

@@check_lt:
    inc si
    cmp byte ptr [si], '='
    je @@op_lte
    call parse_val
    mov bx, ax
    pop ax
    cmp ax, bx
    jge @@ret_false
    jmp @@ret_true
@@op_lte:
    inc si
    call parse_val
    mov bx, ax
    pop ax
    cmp ax, bx
    jg @@ret_false
    jmp @@ret_true

@@check_gt:
    inc si
    cmp byte ptr [si], '='
    je @@op_gte
    call parse_val
    mov bx, ax
    pop ax
    cmp ax, bx
    jg @@ret_true
    jmp @@ret_false
@@op_gte:
    inc si
    call parse_val
    mov bx, ax
    pop ax
    cmp ax, bx
    jge @@ret_true
    jmp @@ret_false

@@single_val:
    pop ax
    ret
@@ret_true:
    mov ax, 1
    ret
@@ret_false:
    xor ax, ax
    ret


exec_line:
    call skip_spaces
    mov al, [si]
    test al, al
    jz @@done

    mov di, offset kw_exit
    mov cx, 4
    call match_kw_exact
    jnz @@chk_print
    jmp exit_prog

@@chk_print:
    mov di, offset kw_print
    mov cx, 5
    call match_kw_exact
    jnz @@chk_if
    add si, 5
    call skip_spaces

    cmp byte ptr [si], '('
    jne @@syntax_err
    inc si
    call skip_spaces

    cmp byte ptr [si], '"'
    jne @@print_num
    inc si
    
@@print_str_loop:
    mov al, [si]
    test al, al
    jz @@syntax_err
    cmp al, '"'
    je @@print_str_end
    mov dl, al
    mov ah, 02h
    int 21h
    inc si
    jmp @@print_str_loop
    
@@print_str_end:
    inc si
    call skip_spaces
    cmp byte ptr [si], ')'
    jne @@syntax_err
    inc si
    mov dx, offset newline
    mov ah, 09h
    int 21h
    ret

@@print_num:
    call eval_expr
    cmp byte ptr eval_err,0
    jne @@print_num_done
    
    call print_int
    call skip_spaces
    cmp byte ptr [si], ')'
    jne @@syntax_err
    inc si
    ret

@@print_num_done:
    ret

@@chk_if:
    mov di, offset kw_if
    mov cx, 2
    call match_kw_exact
    jnz @@chk_while
    add si, 2
    call exec_if_chain
    ret
@@find_if_colon:
    mov al, [si]
    test al, al
    jz @@if_err
    cmp al, ':'
    je @@if_colon_ok
    inc si
    jmp @@find_if_colon
@@if_colon_ok:
    inc si
    pop ax
    cmp ax, 0
    je @@run_else
    call copy_then_branch
    mov si, offset branch_buf
    call exec_line
    ret
@@run_else:
    call find_else_colon
    jc @@done
    call exec_line
    ret
@@if_err:
    pop ax
    mov dx, offset err_msg
    mov ah, 09h
    int 21h
    ret


@@chk_while:
    mov di, offset kw_while
    mov cx, 5
    call match_kw_exact
    jz @@do_while
    jmp @@chk_assign

@@do_while:
    add si, 5
    call skip_spaces
    mov [while_cond_ptr], si

@@find_while_colon:
    mov al, [si]
    test al, al
    jz @@while_err
    cmp al, ':'
    je @@while_colon_ok
    inc si
    jmp @@find_while_colon

@@while_colon_ok:
    inc si
    call skip_spaces
    mov [while_body_ptr], si

@@while_loop:
    mov si, [while_cond_ptr]
    call eval_expr
    cmp byte ptr eval_err, 0
    jne @@done
    cmp ax, 0
    je @@done

    mov si, [while_body_ptr]
    call exec_line
    cmp byte ptr eval_err, 0
    jne @@done
    jmp @@while_loop

@@while_err:
    mov dx, offset err_msg
    mov ah, 09h
    int 21h
    ret
    
@@chk_assign:
    mov al, [si]
    cmp al, 'a'
    jl @@syntax_err
    cmp al, 'z'
    jg @@syntax_err
    sub al, 'a'
    xor ah, ah
    mov bx, ax
    inc si
    call skip_spaces
    cmp byte ptr [si], '='
    jne @@syntax_err
    inc si
    push bx
    call eval_expr
    pop bx
    mov vars_defined[bx] , 1
    shl bx, 1
    mov vars[bx], ax
@@done:
    ret

@@syntax_err:
    mov dx, offset err_msg
    mov ah, 09h
    int 21h
    ret

 
copy_then_branch:
    push si
    push di
    mov di, offset branch_buf
@@copy_loop:
    mov al, [si]
    test al, al
    jz @@copy_end
    cmp al, 'e'
    jne @@copy_byte
    cmp byte ptr [si+1], 'l'
    jne @@copy_byte
    cmp byte ptr [si+2], 's'
    jne @@copy_byte
    cmp byte ptr [si+3], 'e'
    jne @@copy_byte
    jmp @@copy_end
@@copy_byte:
    mov [di], al
    inc si
    inc di
    jmp @@copy_loop
@@copy_end:
    mov byte ptr [di], 0
    pop di
    pop si
    ret

find_else_colon:
@@fe_loop:
    mov al, [si]
    test al, al
    jz @@fe_not_found
    cmp al, 'e'
    jne @@fe_next
    cmp byte ptr [si+1], 'l'
    jne @@fe_next
    cmp byte ptr [si+2], 's'
    jne @@fe_next
    cmp byte ptr [si+3], 'e'
    jne @@fe_next
    add si, 4
    call skip_spaces
    cmp byte ptr [si], ':'
    jne @@fe_not_found
    inc si
    clc
    ret
@@fe_next:
    inc si
    jmp @@fe_loop
@@fe_not_found:
    stc
    ret
    

exec_if_chain:
@@eval_cond:
    call skip_spaces
    call eval_expr
    push ax

@@find_colon:
    mov al, [si]
    test al, al
    jz @@if_syntax_err
    cmp al, ':'
    je @@colon_ok
    inc si
    jmp @@find_colon

@@colon_ok:
    inc si                 
    pop ax
    cmp ax, 0
    je @@skip_true_branch

    
    call copy_branch_until_kw
    mov si, offset branch_buf
    call exec_line
    ret

@@skip_true_branch:
    
    call find_next_branch
    cmp al, 1               
    je @@eval_cond
    cmp al, 2               
    je @@run_else_body
    ret                     

@@run_else_body:
    call exec_line
    ret

@@if_syntax_err:
    pop ax
    mov dx, offset err_msg
    mov ah, 09h
    int 21h
    ret


copy_branch_until_kw:
    push si
    push di
    mov di, offset branch_buf
@@cb_loop:
    mov al, [si]
    test al, al
    jz @@cb_done
    call is_else_or_elif_here
    jc @@cb_done
    mov [di], al
    inc si
    inc di
    jmp @@cb_loop
@@cb_done:
    mov byte ptr [di], 0
    pop di
    pop si
    ret

find_next_branch:
    push bx
    push cx
    push dx
@@fnb_loop:
    mov al, [si]
    test al, al
    jz @@fnb_none

    
    cmp al, 'e'
    jne @@fnb_next
    cmp byte ptr [si+1], 'l'
    jne @@fnb_next
    cmp byte ptr [si+2], 'i'
    jne @@fnb_chk_else
    cmp byte ptr [si+3], 'f'
    jne @@fnb_next

    
    mov al, [si+4]
    cmp al, ' '
    je @@fnb_elif_found
    cmp al, 9
    je @@fnb_elif_found
    cmp al, ':'
    je @@fnb_elif_found
    jmp @@fnb_next

@@fnb_elif_found:
    add si, 4               
    pop dx
    pop cx
    pop bx
    mov al, 1
    ret

@@fnb_chk_else:
    cmp byte ptr [si+2], 's'
    jne @@fnb_next
    cmp byte ptr [si+3], 'e'
    jne @@fnb_next

    
    mov bx, si
    add bx, 4
@@fnb_else_scan:
    mov al, [bx]
    test al, al
    jz @@fnb_none
    cmp al, ':'
    je @@fnb_else_found
    inc bx
    jmp @@fnb_else_scan

@@fnb_else_found:
    inc bx
    mov si, bx
    pop dx
    pop cx
    pop bx
    mov al, 2
    ret

@@fnb_next:
    inc si
    jmp @@fnb_loop

@@fnb_none:
    pop dx
    pop cx
    pop bx
    xor al, al
    ret

is_else_or_elif_here:
    push si
    push ax
    mov al, [si]
    cmp al, 'e'
    jne @@not_kw
    cmp byte ptr [si+1], 'l'
    jne @@not_kw
    cmp byte ptr [si+2], 'i'
    jne @@chk_else_kw
    cmp byte ptr [si+3], 'f'
    jne @@not_kw
    add si, 4
    mov al, [si]
    call is_ident_char
    jc @@not_kw
    jmp @@yes_kw
@@chk_else_kw:
    cmp byte ptr [si+2], 's'
    jne @@not_kw
    cmp byte ptr [si+3], 'e'
    jne @@not_kw
    add si, 4
    mov al, [si]
    call is_ident_char
    jc @@not_kw
@@yes_kw:
    pop ax
    pop si
    stc
    ret
@@not_kw:
    pop ax
    pop si
    clc
    ret


print_int:
    push ax
    push bx
    push cx
    push dx

    xor cx, cx
    mov bx, 10

    cmp ax, 0
    jge @@positive
    push ax
    mov dl, '-'
    mov ah, 02h
    int 21h
    pop ax
    neg ax

@@positive:
    xor dx, dx
    div bx
    push dx
    inc cx
    cmp ax, 0
    jne @@positive

@@print_digits:
    pop dx
    add dl, '0'
    mov ah, 02h
    int 21h
    loop @@print_digits

    mov dx, offset newline
    mov ah, 09h
    int 21h

    pop dx
    pop cx
    pop bx
    pop ax
    ret

END start