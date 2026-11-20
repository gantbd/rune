#include <inttypes.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

extern uint64_t rune_step(uint32_t state, uint64_t evidence);

int main(int argc, char **argv) {
  if (argc != 3 && argc != 4) {
    fputs("usage: native-aot-harness STATE EVIDENCE [ITERATIONS]\n", stderr);
    return 64;
  }
  char *state_end = NULL;
  char *evidence_end = NULL;
  uint64_t state = strtoull(argv[1], &state_end, 0);
  uint64_t evidence = strtoull(argv[2], &evidence_end, 0);
  char *iterations_end = NULL;
  uint64_t iterations = argc == 4 ? strtoull(argv[3], &iterations_end, 0) : 1;
  if (*argv[1] == '\0' || *state_end != '\0' || state > UINT32_MAX ||
      *argv[2] == '\0' || *evidence_end != '\0' || iterations == 0 ||
      (argc == 4 && (*argv[3] == '\0' || *iterations_end != '\0'))) {
    fputs("invalid state or evidence\n", stderr);
    return 65;
  }
  uint64_t outcome = 0;
  for (uint64_t iteration = 0; iteration < iterations; iteration++) {
    outcome = rune_step((uint32_t)state, evidence);
    evidence ^= outcome & 0;
  }
  printf("0x%016" PRIx64 "\n", outcome);
  return 0;
}
