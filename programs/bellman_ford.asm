lw $s0, 0($zero)           # $s0 = n (word 0)
addi $t3, $zero, 32767     # $t3 = INF
add $t1, $zero, $zero      # $t1 = 0
sw $t1, 4($zero)           # dist[1] = 0  (word 1, byte 4)
addi $t1, $zero, 8         # byte ptr for word 2
addi $t2, $zero, 2         # r = 2
addi $t9, $s0, 1           # $t9 = n+1 (sentinel)
init_loop:
beq $t2, $t9, init_done
sw $t3, 0($t1)             # dist[r] = INF
addi $t1, $t1, 4           # next word byte address
addi $t2, $t2, 1           # r++
beq $zero, $zero, init_loop
init_done:
lw $s1, 128($zero)         # $s1 = m (word 32, byte 128)
addi $s2, $zero, 1         # iteration = 1
addi $t9, $s0, -1          # $t9 = n-1
outer:
slt $t6, $t9, $s2          # exit if iter > n-1
bne $t6, $zero, donebf
addi $s3, $zero, 0         # link index j = 0
addi $s4, $zero, 132       # byte ptr to first link (word 33)
inner:
beq $s3, $s1, inner_done
lw $t0, 0($s4)             # $t0 = from
lw $t1, 4($s4)             # $t1 = to
lw $t2, 8($s4)             # $t2 = cost
add $t7, $t0, $t0          # 2*from
add $t7, $t7, $t7          # 4*from  (byte address of dist[from])
lw $t3, 0($t7)             # $t3 = dist[from]
add $t8, $t1, $t1          # 2*to
add $t8, $t8, $t8          # 4*to    (byte address of dist[to])
lw $t4, 0($t8)             # $t4 = dist[to]
add $t5, $t3, $t2          # $t5 = dist[from] + cost
slt $t6, $t5, $t4          # $t6 = 1 if candidate < dist[to]
beq $t6, $zero, skip
sw $t5, 0($t8)             # dist[to] = candidate
skip:
addi $s4, $s4, 12          # next link (3 words * 4 bytes)
addi $s3, $s3, 1           # j++
beq $zero, $zero, inner
inner_done:
addi $s2, $s2, 1           # iteration++
beq $zero, $zero, outer
donebf:
done: beq $zero, $zero, done
