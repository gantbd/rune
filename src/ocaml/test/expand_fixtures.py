"""Sources for the generator and schema tests: plain Rune machines written with `for`, `schema` and `use`.
A variable is read only as (val x); a bare atom is always a literal."""

def rosetta(intent):
    return (f'(rosetta (intent {intent}) (values exact-input) (outcomes {intent}) (who "the generator tests") '
            f'(what "one generated state or edge") (when "on the path") (where "boundary") (why "fidelity to the FSM") '
            f'(how "closed construction") (extent "one value") (examples "generated"))')

def chain(n=5, i='i', k='k'):
    """a chain q0..qn, an edge per step, a grid of two nested generators, and a lockstep pair"""
    return f'''(machine expand-chain
  {rosetta('"hold a generated chain"')}
  (initial q0)
  (for (({i} (range 0 {n})))
    (state (name q (val {i})) {rosetta(f'(text "represent step " (val {i}))')}))
  (for (({i} (range 0 {n - 1})))
    (edge (from (name q (val {i}))) (to (name q (add (val {i}) 1)))
      {rosetta(f'(text "advance " (val {i}) " to " (add (val {i}) 1))')}
      (precondition (text "step " (val {i}) " is complete"))))
  (for (({i} (range 0 1)))
    (for (({k} (set left right)))
      (state (name cell (val {i}) (val {k})) {rosetta(f'(text "cell " (val {i}) " " (val {k}))')})))
  (for (({i} (range 5 8)) ({k} (set a b c d)))
    (state (name pair (val {i}) (val {k})) {rosetta(f'(text "pair " (val {i}) " " (val {k}))')}))
  (for (({i} (range 0 1)))
    (for (({k} (set left right)))
      (edge (from (name q {n})) (to (name cell (val {i}) (val {k}))) {rosetta(f'(text "enter cell " (val {i}) " " (val {k}))')}
        (precondition (text "cell " (val {i}) " " (val {k}) " is chosen")))))
  (for (({i} (range 5 8)) ({k} (set a b c d)))
    (edge (from (name q {n})) (to (name pair (val {i}) (val {k}))) {rosetta(f'(text "enter pair " (val {i}) " " (val {k}))')}
      (precondition (text "pair " (val {i}) " " (val {k}) " is chosen")))))
'''

def schemas(n=5, p='p', r='r', c='c', ks='ks', frm='from', i='i', k='k'):
    """the same family written with first-order schemas: a chain, a row built from an earlier schema, and entries"""
    return f'''(machine expand-schemas
  {rosetta('"hold a generated chain"')}
  (initial q0)
  (schema chain-states state ({p} {r})
    (for (({i} (val {r})))
      (state (name (val {p}) (val {i})) {rosetta(f'(text "represent step " (val {i}))')})))
  (schema chain-edges edge ({p} {r})
    (for (({i} (val {r})))
      (edge (from (name (val {p}) (val {i}))) (to (name (val {p}) (add (val {i}) 1)))
        {rosetta(f'(text "advance " (val {i}) " to " (add (val {i}) 1))')}
        (precondition (text "step " (val {i}) " is complete")))))
  (schema cell-state state ({c})
    (state (val {c}) {rosetta(f'(text "cell " (val {c}))')}))
  (schema row state ({p} {ks})
    (for (({k} (val {ks})))
      (use state cell-state (name (val {p}) (val {k})))))
  (schema enter edge ({frm} {p} {ks})
    (for (({k} (val {ks})))
      (edge (from (val {frm})) (to (name (val {p}) (val {k}))) {rosetta(f'(text "enter " (val {p}) " " (val {k}))')}
        (precondition (text "choose " (val {p}) " " (val {k}))))))
  (use state chain-states q (range 0 {n}))
  (use state row cellL (set a b))
  (use state row cellR (set a b c))
  (use edge chain-edges q (range 0 {n - 1}))
  (use edge enter q{n} cellL (set a b))
  (use edge enter q{n} cellR (set a b c)))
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
    out = f'(schema l0 state (c) (state (val c) {rosetta(chr(34) + "leaf" + chr(34))}))\n  '
    for i in range(1, top + 1):
        out += f'(schema l{i} state (c) (use state l{i - 1} (val c)))\n  '
    return out

# (maker, fragment of Scry's message). A fragment 'AFTER:text' means: a lawful expansion that Scry's own checks refuse later.
REFUSALS = {
    'range-reversed': (lambda s: swap(s, '(range 0 5)', '(range 5 0)'), 'rule=generator-range-order'),
    'lockstep-size-mismatch': (lambda s: swap(s, '(i (range 5 8)) (k (set a b c d))', '(i (range 5 7)) (k (set a b c d))'), 'rule=generator-lockstep-size'),
    'unbound-variable': (lambda s: swap(s, '(text "step " (val i) " is complete")', '(text "step " (val j) " is complete")'), 'rule=generator-unbound'),
    'shadowed-variable': (lambda s: swap(s, '(for ((k (set left right)))', '(for ((i (set left right)))'), 'rule=generator-shadow'),
    'variable-bound-twice': (lambda s: swap(s, '(i (range 5 8)) (k (set a b c d))', '(i (range 5 8)) (i (set a b c d))'), 'rule=generator-bound-twice'),
    'sub-below-zero': (lambda s: swap(s, '(to (name q (add (val i) 1)))', '(to (name q (sub (val i) 1)))'), 'rule=generator-result-range'),
    'depth-four': (lambda s: wrap(s, '(for ((k (set left right)))', '(for ((a (set 1))) (for ((b (set 2))) ', 2), 'rule=generator-depth'),
    'range-above-bound': (lambda s: swap(s, '(range 0 5)', '(range 0 5000)'), 'rule=generator-range-size'),
    'product-above-bound': (lambda s: wrap(s, '(for ((k (set left right)))', '(for ((a (range 0 1100))) ', 1), 'rule=generator-forms'),
    'for-is-the-whole-source': (lambda s: '(for ((i (range 0 2))) (state (name q (val i))))', 'rule=generator-whole-source'),
    'set-element-is-a-list': (lambda s: swap(s, '(set left right)', '(set left (right))'), 'rule=generator-set-element'),
    'name-without-parts': (lambda s: swap(s, '(state (name q (val i))', '(state (name)'), 'rule=generator-name-parts'),
    'name-part-with-space': (lambda s: swap(s, '(state (name q (val i))', '(state (name q " x")'), 'rule=generator-name-part-shape'),
    'empty-binding-list': (lambda s: swap(s, '(for ((i (range 0 5)))', '(for ()'), 'rule=generator-no-binding'),
    'binding-is-not-a-pair': (lambda s: swap(s, '(for ((i (range 0 5)))', '(for ((i))'), 'rule=generator-binding-shape'),
    'val-without-a-name': (lambda s: swap(s, '(name q (val i))', '(name q (val))'), 'rule=generator-val-shape'),
    'mixed-kinds': (lambda s: swap(s, '(for ((i (range 0 1)))\n    (for ((k (set left right)))\n      (state', '(for ((i (range 0 1)))\n    (for ((k (set left right)))\n      (signal xx) (state'), 'rule=generator-kind-mixed'),
    'a-bare-atom-is-a-literal': (lambda s: swap(s, '(name cell (val i) (val k))', '(name cell i (val k))'), 'AFTER:rule=name-duplicate'),
    'duplicate-generated-state': (lambda s: swap(s, '(i (range 5 8)) (k (set a b c d))', '(i (range 5 8)) (k (set a a c d))'), 'AFTER:rule=edge-to-undeclared'),
}

SCHEMA_REFUSALS = {
    'use-of-a-later-schema': (lambda s: swap(s, '(schema chain-states', '(schema early state () (use state cell-state x))\n  (schema chain-states'), 'rule=schema-use-undefined'),
    'self-use': (lambda s: swap(s, '(schema chain-states', '(schema loop-one state (c) (use state loop-one (val c)))\n  (schema chain-states'), 'rule=schema-use-undefined'),
    'use-states-the-wrong-kind': (lambda s: swap(s, '(use state chain-states q (range 0 5))', '(use edge chain-states q (range 0 5))'), 'rule=use-kind-mismatch'),
    'use-without-a-kind': (lambda s: swap(s, '(use state chain-states q (range 0 5))', '(use chain-states q (range 0 5))'), 'rule=use-undefined'),
    'use-of-an-undefined-schema': (lambda s: swap(s, '(use state chain-states q', '(use state nowhere q'), 'rule=use-undefined'),
    'wrong-arity': (lambda s: swap(s, '(use state chain-states q (range 0 5))', '(use state chain-states q)'), 'rule=use-arity'),
    'schema-passed-as-argument': (lambda s: swap(s, '(use state chain-states q (range 0 5))', '(use state chain-states q chain-edges)'), 'rule=generator-scalar-as-domain'),
    'scalar-where-a-domain-is-expected': (lambda s: swap(s, '(use state chain-states q (range 0 5))', '(use state chain-states q 7)'), 'rule=generator-scalar-as-domain'),
    'domain-used-as-a-value': (lambda s: swap(s, '(use state row cellL (set a b))', '(use state cell-state (range 0 2))'), 'rule=generator-domain-as-value'),
    'list-as-an-argument': (lambda s: swap(s, '(use state chain-states q (range 0 5))', '(use state chain-states q (zip a b))'), 'rule=use-argument-shape'),
    'wrong-declared-kind': (lambda s: swap(s, '(schema chain-states', '(schema wrong edge () (state x))\n  (schema chain-states'), 'rule=schema-kind-mismatch'),
    'schema-defined-twice': (lambda s: swap(s, '(schema chain-states', '(schema cell-state state () (state y))\n  (schema chain-states'), 'rule=schema-twice'),
    'schema-inside-a-generator': (lambda s: swap(s, '(use state chain-states q', '(for ((i (range 0 1))) (schema s state () (state x)))\n  (use state chain-states q'), 'rule=generator-schema-nested'),
    'instantiation-too-deep': (lambda s: swap(swap(s, '(schema chain-states', ladder(5) + '(schema chain-states'), '(use edge enter q', '(use state l5 deep)\n  (use edge enter q'), 'rule=use-depth'),
    'forms-bound-across-uses': (lambda s: swap(s, '(use state chain-states q (range 0 5))', '(use state chain-states q (range 0 4000))\n  (use edge chain-edges q (range 0 4000))'), 'rule=generator-forms'),
    'iterations-bound': (lambda s: swap(s, '(initial q0)', '(initial q0)\n  (for ((a (range 0 200))) (for ((b (range 0 200))) (for ((c (set))) (state x))))'), 'rule=generator-iterations'),
    'two-kinds-in-one-schema': (lambda s: swap(s, '(schema chain-states', '(schema both state () (state x) (edge (from x) (to y)))\n  (schema chain-states'), 'rule=schema-kind-mismatch'),
}
