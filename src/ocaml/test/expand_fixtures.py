"""Sources for the Level 0 generator tests: plain Rune machines written with the generator."""
import re, os

def rosetta(intent):
    return (f'(rosetta (intent {intent}) (values exact-input) (outcomes {intent}) (who "the generator tests") '
            f'(what "one generated state or edge") (when "on the path") (where "boundary") (why "fidelity to the FSM") '
            f'(how "closed construction") (extent "one value") (examples "generated"))')

def chain(n=5):
    """a chain q0..qn, an edge per step, and a grid of two nested generators"""
    return f'''(machine expand-chain
  {rosetta('"hold a generated chain"')}
  (initial q0)
  (for $i (range 0 {n})
    (state (name q $i) {rosetta('(text "represent step " $i)')}))
  (for $i (range 0 {n - 1})
    (edge (from (name q $i)) (to (name q (add $i 1)))
      {rosetta('(text "advance " $i " to " (add $i 1))')}
      (precondition (text "step " $i " is complete"))))
  (for $i (range 0 1)
    (for $k (set left right)
      (state (name cell $i $k) {rosetta('(text "cell " $i " " $k)')})))
  (for ($i $k) (zip (range 0 3) (set a b c d))
    (state (name pair $i $k) {rosetta('(text "pair " $i " " $k)')}))
  (for $i (range 0 1)
    (for $k (set left right)
      (edge (from (name q {n})) (to (name cell $i $k)) {rosetta('(text "enter cell " $i " " $k)')}
        (precondition (text "cell " $i " " $k " is chosen")))))
  (for ($i $k) (zip (range 0 3) (set a b c d))
    (edge (from (name q {n})) (to (name pair $i $k)) {rosetta('(text "enter pair " $i " " $k)')}
      (precondition (text "pair " $i " " $k " is chosen")))))
'''

# refusals: each must be refused by the oracle and by Scry (exit 3)

def schemas(n=5):
    """the same family written with first-order schemas: a chain, a row built from an earlier schema, and entries"""
    return f'''(machine expand-schemas
  {rosetta('"hold a generated chain"')}
  (initial q0)
  (schema chain-states state ($p $r)
    (for $i $r
      (state (name $p $i) {rosetta('(text "represent step " $i)')})))
  (schema chain-edges edge ($p $r)
    (for $i $r
      (edge (from (name $p $i)) (to (name $p (add $i 1)))
        {rosetta('(text "advance " $i " to " (add $i 1))')}
        (precondition (text "step " $i " is complete")))))
  (schema cell-state state ($c)
    (state $c {rosetta('(text "cell " $c)')}))
  (schema row state ($p $ks)
    (for $k $ks
      (use cell-state (name $p $k))))
  (schema enter edge ($from $p $ks)
    (for $k $ks
      (edge (from $from) (to (name $p $k)) {rosetta('(text "enter " $p " " $k)')}
        (precondition (text "choose " $p " " $k)))))
  (use chain-states q (range 0 {n}))
  (use row cellL (set a b))
  (use row cellR (set a b c))
  (use chain-edges q (range 0 {n - 1}))
  (use enter q{n} cellL (set a b))
  (use enter q{n} cellR (set a b c)))
'''

def swap(src, old, new):
    assert old in src, old
    return src.replace(old, new, 1)

def wrap(src, anchor, prefix, closers):
    """put PREFIX before the form that starts at ANCHOR and close it CLOSERS times after that form"""
    i = src.index(anchor); depth = 0; k = i
    while True:
        if src[k] == '(': depth += 1
        elif src[k] == ')':
            depth -= 1
            if depth == 0: break
        k += 1
    return src[:i] + prefix + src[i:k + 1] + ')' * closers + src[k + 1:]

def ladder(top):
    """schemas l0..l<top>, each using the one before it"""
    out = f'(schema l0 state ($c) (state $c {rosetta('"leaf"')}))\n  '
    for i in range(1, top + 1):
        out += f'(schema l{i} state ($c) (use l{i - 1} $c))\n  '
    return out

SCHEMA_REFUSALS = {
    'use-of-a-later-schema': (lambda s: swap(s, '(schema chain-states', '(schema early state () (use cell-state x))\n  (schema chain-states'), 'not defined earlier'),
    'self-use': (lambda s: swap(s, '(schema chain-states', '(schema loop-one state ($c) (use loop-one $c))\n  (schema chain-states'), 'not defined earlier'),
    'use-of-an-undefined-schema': (lambda s: swap(s, '(use chain-states q', '(use nowhere q'), 'no such schema'),
    'wrong-arity': (lambda s: swap(s, '(use chain-states q (range 0 5))', '(use chain-states q)'), 'expected'),
    'schema-passed-as-argument': (lambda s: swap(s, '(use chain-states q (range 0 5))', '(use chain-states q chain-edges)'), 'not a range or a set'),
    'scalar-where-a-domain-is-expected': (lambda s: swap(s, '(use chain-states q (range 0 5))', '(use chain-states q 7)'), 'not a range or a set'),
    'domain-used-as-a-value': (lambda s: swap(s, '(use row cellL (set a b))', '(use cell-state (range 0 2))'), 'it can only be iterated'),
    'zip-as-an-argument': (lambda s: swap(s, '(use chain-states q (range 0 5))', '(use chain-states q (zip (range 0 1) (range 0 1)))'), 'not an argument'),
    'wrong-declared-kind': (lambda s: swap(s, '(schema chain-states', '(schema wrong edge () (state x))\n  (schema chain-states'), 'declares kind'),
    'schema-defined-twice': (lambda s: swap(s, '(schema chain-states', '(schema cell-state state () (state y))\n  (schema chain-states'), 'defined twice'),
    'schema-inside-a-generator': (lambda s: swap(s, '(use chain-states q', '(for $i (range 0 1) (schema s state () (state x)))\n  (use chain-states q'), 'only valid outside'),
    'instantiation-too-deep': (lambda s: swap(swap(s, '(schema chain-states', ladder(5) + '(schema chain-states'), '(use enter q', '(use l5 deep)\n  (use enter q'), 'nested deeper'),
    'forms-bound-across-uses': (lambda s: swap(s, '(use chain-states q (range 0 5))', '(use chain-states q (range 0 4000))\n  (use chain-edges q (range 0 4000))'), 'would generate'),
    'iterations-bound': (lambda s: swap(s, '(initial q0)', '(initial q0)\n  (for $a (range 0 200) (for $b (range 0 200) (for $c (set) (state x))))'), 'iterations'),
    'two-kinds-in-one-schema': (lambda s: swap(s, '(schema chain-states', '(schema both state () (state x) (edge (from x) (to y)))\n  (schema chain-states'), 'declares kind'),
}

REFUSALS = {
    'range-reversed': (lambda s: swap(s, '(range 0 5)', '(range 5 0)'), 'lower bound exceeds'),
    'zip-size-mismatch': (lambda s: swap(s, '(zip (range 0 3)', '(zip (range 0 2)'), 'different sizes'),
    'unbound-variable': (lambda s: swap(s, '(text "step " $i " is complete")', '(text "step " $j " is complete")'), 'unbound loop variable'),
    'shadowed-variable': (lambda s: swap(s, '(for $k (set left right)', '(for $i (set left right)'), 'shadows an enclosing variable'),
    'variable-without-dollar': (lambda s: swap(s, '(for $k (set left right)', '(for k (set left right)'), 'must start with $'),
    'sub-below-zero': (lambda s: swap(s, '(to (name q (add $i 1)))', '(to (name q (sub $i 1)))'), 'is outside 0..'),
    'depth-four': (lambda s: wrap(s, '(for $k (set left right)', '(for $a (set 1) (for $b (set 2) ', 2), 'nested deeper than'),
    'range-above-bound': (lambda s: swap(s, '(range 0 5)', '(range 0 5000)'), 'larger than the expansion bound'),
    'product-above-bound': (lambda s: wrap(s, '(for $k (set left right)', '(for $a (range 0 1100) ', 1), 'the expansion would generate'),
    'for-is-the-whole-source': (lambda s: '(for $i (range 0 2) (state (name q $i)))', 'cannot be the whole source'),
    'set-element-is-a-list': (lambda s: swap(s, '(set left right)', '(set left (right))'), 'plain atoms or literals'),
    'name-without-parts': (lambda s: swap(s, '(state (name q $i)', '(state (name)'), 'at least one part'),
    'name-part-with-space': (lambda s: swap(s, '(state (name q $i)', '(state (name q " x")'), 'plain atoms'),
    'mixed-kinds': (lambda s: swap(s, '(for $i (range 0 1)\n    (for $k (set left right)\n      (state', '(for $i (range 0 1)\n    (for $k (set left right)\n      (signal xx) (state'), 'one kind'),
    'duplicate-generated-state': (lambda s: swap(s, '(range 0 3) (set a b c d)', '(range 0 3) (set a a c d)'), 'AFTER'),
}

