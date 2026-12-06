#!/usr/bin/env python3
"""The certificate of a composition of machine-data machines (fsm/rune-machine-product-v1, design): a model, with no tool code. A machine of the data profile
is a bounded transducer from a stream of symbols to a stream of bytes with the certificate (S, E, R): at most S steps and at most E emitted bytes for one input
symbol (the certificate's steps_per_symbol and emit_per_symbol), and a run bound R for a stream of the stream_max symbols. Composition is a monoid:
  sequential   A . B reads what A writes: for one input symbol of A, at most E_A bytes reach B, each at most S_B steps, each at most E_B bytes:
               S = S_A + E_A * S_B, E = E_A * E_B; the unit is the identity machine (S = 0, E = 1) which copies a byte
  parallel     A x n runs n instances of A on n cuts of the input that the layout names, each on its own instance, and writes the outputs in order:
               S = S_A, E = E_A, R = n * R_A; a cut is free because a stream cut anywhere gives the same result (the chunked replay law)
There is no loop: the number of instances of a product is a number of the certificate, known before the run."""
from dataclasses import dataclass
@dataclass(frozen=True)
class Cert:
    S: int      # steps for one input symbol
    E: int      # bytes emitted for one input symbol
UNIT = Cert(0, 1)
def seq(a, b, fault=None):
    s = a.S + a.E * b.S if fault != 'steps-add' else a.S + b.S
    e = a.E * b.E if fault != 'emit-add' else a.E + b.E
    return Cert(s, e)
def par(a, n): return Cert(a.S, a.E), n
def run_bound(c, symbols): return c.S * symbols
