#include <inttypes.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

extern uint64_t rune_step(uint32_t state, uint64_t evidence);

enum scenario { FIRST, LAST, PRE_REFUSAL, POST_REFUSAL, TERMINAL, INVALID, RANDOM };

static enum scenario parse_scenario(const char *value) {
  if (strcmp(value, "first") == 0) return FIRST;
  if (strcmp(value, "last") == 0) return LAST;
  if (strcmp(value, "pre-refusal") == 0) return PRE_REFUSAL;
  if (strcmp(value, "post-refusal") == 0) return POST_REFUSAL;
  if (strcmp(value, "terminal") == 0) return TERMINAL;
  if (strcmp(value, "invalid") == 0) return INVALID;
  if (strcmp(value, "random") == 0) return RANDOM;
  fprintf(stderr, "unknown scenario %s\n", value);
  exit(65);
}

static uint64_t next(uint64_t *seed) {
  *seed ^= *seed << 13;
  *seed ^= *seed >> 7;
  *seed ^= *seed << 17;
  return *seed;
}

static void inputs(enum scenario scenario, uint32_t states, uint64_t *seed,
                   uint32_t *state, uint64_t *evidence) {
  uint32_t last = states - 2;
  *evidence = UINT64_MAX;
  if (scenario == FIRST) {
    *state = 0;
  } else if (scenario == LAST) {
    *state = last;
  } else if (scenario == PRE_REFUSAL) {
    *state = last;
    *evidence &= ~(UINT64_C(1) << (last * 2));
  } else if (scenario == POST_REFUSAL) {
    *state = last;
    *evidence &= ~(UINT64_C(1) << (last * 2 + 1));
  } else if (scenario == TERMINAL) {
    *state = states - 1;
  } else if (scenario == INVALID) {
    *state = states;
  } else if (scenario == RANDOM) {
    *state = (uint32_t)(next(seed) % (states + 1));
    *evidence = next(seed);
  }
}

int main(int argc, char **argv) {
  if (argc != 4) {
    fputs("usage: benchmark SCENARIO STATES ITERATIONS\n", stderr);
    return 64;
  }
  enum scenario scenario = parse_scenario(argv[1]);
  uint32_t states = (uint32_t)strtoul(argv[2], NULL, 10);
  uint64_t iterations = strtoull(argv[3], NULL, 10);
  if (states < 2 || states > 32 || iterations == 0) return 64;
  uint64_t seed = UINT64_C(0x9e3779b97f4a7c15);
  uint64_t checksum = 0;
  struct timespec before, after;
  clock_gettime(CLOCK_MONOTONIC_RAW, &before);
  for (uint64_t iteration = 0; iteration < iterations; iteration++) {
    uint32_t state;
    uint64_t evidence;
    inputs(scenario, states, &seed, &state, &evidence);
    checksum = (checksum << 7 | checksum >> 57) ^ rune_step(state, evidence);
  }
  clock_gettime(CLOCK_MONOTONIC_RAW, &after);
  uint64_t nanos = (uint64_t)(after.tv_sec - before.tv_sec) * UINT64_C(1000000000) +
                   (uint64_t)(after.tv_nsec - before.tv_nsec);
  printf("{\"checksum\":\"%016" PRIx64
         "\",\"elapsed_nanos\":%" PRIu64 ",\"iterations\":%" PRIu64 "}\n",
         checksum, nanos, iterations);
  return 0;
}
