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

