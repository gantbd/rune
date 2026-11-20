.text
.p2align 2
.globl _rune_descriptor_section_reference
_rune_descriptor_section_reference:
  adrp x3, _rune_descriptor_fabric@PAGE
  add x3, x3, _rune_descriptor_fabric@PAGEOFF
  ret

.const
.p2align 4
_rune_descriptor_fabric:
  .space 16
