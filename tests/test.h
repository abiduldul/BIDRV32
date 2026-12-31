# CHECK n, reg, nilai : gagal dengan kode n bila reg != nilai
.macro CHECK n, reg, val
    li   t6, \val
    li   a0, \n
    bne  \reg, t6, fail
.endm

.macro DONE
    li   a0, 0
    ecall
fail:
    ecall
.endm
