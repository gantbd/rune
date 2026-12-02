"""Sources for the Level 2 refinement tests: a coarse machine whose one state is a nested machine, with the exits
declared and the rank being the authored order of the body's states."""
from expand_fixtures import rosetta, swap

def node(kind, name, intent=None):
    return f'({kind} {name} {rosetta(chr(34) + (intent or name) + chr(34))})'

def edge(a, b, text=None):
    return f'(edge (from {a}) (to {b}) {rosetta(chr(34) + (text or a + " to " + b) + chr(34))})'

def parent(exits='(exits (ok done) (bad held))', body_states=('a', 'b', 'ok', 'bad'),
           body_edges=(('a', 'b'), ('b', 'ok'), ('b', 'bad')), coarse=(('start', 'phase'), ('phase', 'done'), ('phase', 'held'))):
    body = ' '.join(node('state', s) for s in body_states) + ' ' + ' '.join(edge(a, b) for a, b in body_edges)
    return f'''(machine refine-parent
  {rosetta('"hold one refined phase"')}
  (initial start)
  {node('state', 'start')}
  {node('state', 'done')}
  {node('state', 'held')}
  (machine phase
    {rosetta('"one phase whose inner steps are silent from above"')}
    (initial a)
    {body}
    {exits})
  {' '.join(edge(a, b) for a, b in coarse)})
'''
