# Bubble sort, smallest first.
# Data memory: word 0 is the number of values, and the values follow it.

        lw   $s0, 0($zero)        # n
        beq  $s0, $zero, done
        addi $s1, $s0, -1         # comparisons in this pass
        beq  $s1, $zero, done

pass:   addi $t0, $zero, 4        # address of the left value
        add  $t1, $s1, $zero      # comparisons left

compare:
        lw   $t2, 0($t0)          # left
        lw   $t3, 4($t0)          # right
        slt  $t4, $t3, $t2        # right < left?
        beq  $t4, $zero, next
        sw   $t3, 0($t0)          # swap them
        sw   $t2, 4($t0)
next:   addi $t0, $t0, 4
        addi $t1, $t1, -1
        bne  $t1, $zero, compare

        addi $s1, $s1, -1         # the largest value is in place now
        bne  $s1, $zero, pass

done:   beq  $zero, $zero, done   # a branch to itself ends the program
