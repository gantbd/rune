.text
.p2align 2
.globl _rune_descriptor_reference
_rune_descriptor_reference:
  cmp w0, #32
  csel w2, w0, wzr, lo
  b.hs 9f
  adr x3, 10f
  add x3, x3, x2, lsl #4
  ldrh w4, [x3]
  ldrh w5, [x3, #2]
  ldrb w6, [x3, #4]
  ldrb w7, [x3, #5]
  tbz w7, #0, 8f
  cmp w6, #255
  b.eq 1f
  lsr x8, x1, x6
  tbz x8, #0, 7f
1:
  ldr x9, [x3, #8]
  bic x9, x9, x1
  cbz x9, 6f
  rbit x9, x9
  clz x9, x9
  lsl x9, x9, #16
  mov x0, #4
  movk x0, #0x8000, lsl #48
  orr x0, x0, x9
  ret
6:
  orr x0, x4, x5, lsl #16
  ret
7:
  lsl x9, x6, #16
  mov x0, #2
  movk x0, #0x8000, lsl #48
  orr x0, x0, x9
  ret
8:
  mov x0, #3
  movk x0, #0x8000, lsl #48
  ret
9:
  mov x0, #1
  movk x0, #0x8000, lsl #48
  ret
.p2align 4
10:
  .space 16
