#!/usr/bin/env python3
"""The reference of machine-compose-v1 (req/machine-compose-v1.md): a parser of the form, its refusals, its certificate, and an executor over stage objects through
`rune invoke --stream` (the denotation). It is the oracle of the Scry, Weave, Invoke and Engrave stages of the form, as the OCaml builder is the oracle of the cascade."""
import subprocess, math
class Refusal(Exception): pass
CHUNK = 4096
def parse(text):
    toks = text.replace('(', ' ( ').replace(')', ' ) ').split(); pos = 0
    def node():
        nonlocal pos
        t = toks[pos]; pos += 1
        if t == '(':
            out = []
            while toks[pos] != ')': out.append(node())
            pos += 1; return out
        if t == ')': raise Refusal('unbalanced')
        return int(t) if t.lstrip('-').isdigit() else t
    tree = node()
    if pos != len(toks): raise Refusal('text after the composition')
    return tree
class Composition:
    def __init__(self, text):
        t = parse(text)
        if not isinstance(t, list) or t[0] != 'composition' or len(t) < 3 or not isinstance(t[1], str): raise Refusal('not a composition')
        self.name, self.stages, self.inputs, self.lets, self.out = t[1], {}, {}, [], None
        defined = {}
        for s in t[2:]:
            if self.out is not None: raise Refusal('a statement after the output')
            if not isinstance(s, list) or not s: raise Refusal('malformed statement')
            k = s[0]
            if k == 'stage':
                if len(s) != 3 or s[1] in self.stages or s[1] in defined: raise Refusal('stage declared twice or malformed')
                self.stages[s[1]] = s[2]
            elif k == 'input':
                if len(s) != 3 or s[1] in defined or s[1] in self.stages or s[2][0] != 'bytes' or not isinstance(s[2][1], int) or s[2][1] < 0: raise Refusal('input malformed or name reused')
                self.inputs[s[1]] = s[2][1]; defined[s[1]] = s[2][1]
            elif k == 'let':
                if len(s) != 3 or s[1] in defined or s[1] in self.stages: raise Refusal(f'name {s[1]} defined twice')
                self.lets.append((s[1], s[2])); defined[s[1]] = None
            elif k == 'output': self.out = s
            elif k == 'rosetta': pass
            else: raise Refusal(f'unknown statement {k}')
        if self.out is None or len(self.out) != 2: raise Refusal('no output')
    # ---- the bounds of expressions: names are checked to be defined earlier, which makes the graph acyclic
    def expr_bound(self, e, env):
        if isinstance(e, str):
            if e not in env: raise Refusal(f'{e} used before it is defined')
            return env[e]
        k = e[0]
        if k == 'bytes':
            if not all(isinstance(b, int) and 0 <= b < 256 for b in e[1:]): raise Refusal('a byte out of range')
            return len(e) - 1
        if k == 'zeros':
            if len(e) != 2 or not isinstance(e[1], int) or e[1] < 0: raise Refusal('zeros of a non constant')
            return e[1]
        if k == 'cat': return sum(self.expr_bound(x, env) for x in e[1:])
        if k == 'slice':
            if len(e) != 4 or not isinstance(e[2], int) or not isinstance(e[3], int) or e[2] < 0 or e[3] < 0: raise Refusal('slice of a non constant')
            if e[2] + e[3] > self.expr_bound(e[1], env): raise Refusal('slice outside its bytes')
            return e[3]
        raise Refusal(f'unknown expression {k}')
    def certificate(self, plans, fault=None):
        """{name: (bytes bound, steps bound)} and the total steps, from the plans of the stages: (S, E, width, symbol bytes)"""
        env = {n: b for n, b in self.inputs.items()}; steps = {}
        for name, e in self.lets:
            k = e[0]
            if k in ('run', 'product'):
                if e[1] not in self.stages: raise Refusal(f'stage {e[1]} is not declared')
                S, E, width, sym = plans[e[1]]
                if sym not in (0, 1): raise Refusal(f'stage {e[1]} reads symbols of {sym} bytes')
                opts = {o[0]: o for o in e[2:] if isinstance(o, list)}
                if sym == 0 and ('stream' in opts or k == 'product'): raise Refusal(f'stage {e[1]} reads no symbols and takes no stream')
                stream = self.expr_bound(opts['stream'][1], env) if 'stream' in opts else 0
                if 'instance' in opts and self.expr_bound(opts['instance'][1], env) > width: raise Refusal('an instance wider than the stage')
                if k == 'run':
                    runs, n = 1, stream
                else:
                    cut, mx = opts['cut'][1], opts['max'][1]
                    if not (isinstance(cut, int) and isinstance(mx, int) and cut > 0 and mx > 0): raise Refusal('cut and max are positive constants')
                    if stream > cut * mx: raise Refusal('a stream longer than cut * max')
                    runs, n = mx, cut
                    if fault == 'product-once': runs = 1
                emit = E + n if fault == 'emit-add' else E * (n + 2)
                st = S + n if fault == 'steps-add' else S * (n + 2)
                if sym == 0: emit, st = E, S    # a walk: one chain, no symbol and no end
                env[name] = runs * emit if k == 'product' else emit
                if 'bound' in opts:
                    if not isinstance(opts['bound'][1], int) or opts['bound'][1] < 0: raise Refusal('a bound that is not a constant')
                    env[name] = min(env[name], opts['bound'][1]) if fault != 'bound-ignored' else env[name]
                steps[name] = runs * st
            else: env[name] = self.expr_bound(e, env)
        out = self.expr_bound(self.out[1], env)
        return env, steps, out
    # ---- the execution
    def run(self, stages, inputs, check_bounds=True):
        plans = {n: s.plan for n, s in stages.items()}
        for n in self.stages:
            if n not in stages: raise Refusal(f'stage {n} was not supplied')
        env_b, steps_b, out_b = self.certificate({n: plans[n] for n in self.stages})
        vals = {}
        for n, mx in self.inputs.items():
            if n not in inputs or len(inputs[n]) > mx: raise Refusal(f'input {n} is missing or longer than {mx}')
            vals[n] = inputs[n]
        trace = {}
        def ev(e):
            if isinstance(e, str): return vals[e]
            k = e[0]
            if k == 'bytes': return bytes(e[1:])
            if k == 'zeros': return bytes(e[1])
            if k == 'cat': return b''.join(ev(x) for x in e[1:])
            if k == 'slice': return ev(e[1])[e[2]:e[2] + e[3]]
        for name, e in self.lets:
            if e[0] in ('run', 'product'):
                st = stages[self.stages[e[1]] if False else e[1]]
                opts = {o[0]: o for o in e[2:] if isinstance(o, list)}
                data = ev(opts['stream'][1]) if 'stream' in opts else b''
                inst = ev(opts['instance'][1]) if 'instance' in opts else b''
                if e[0] == 'run' and st.plan[3] == 0: out, steps = st.walk(inst)
                elif e[0] == 'run': out, steps = st.stream_run(inst, data)
                else:
                    cut, mx = opts['cut'][1], opts['max'][1]
                    if len(data) > cut * mx: raise Refusal('a stream longer than cut * max')
                    out, steps = b'', 0
                    for i in range(0, len(data), cut):
                        o, s = st.stream_run(inst, data[i:i + cut]); out += o; steps += s
                if len(out) > env_b[name]: raise Refusal(f'{name} wrote {len(out)} bytes, more than its bound {env_b[name]}')
                vals[name] = out; trace[name] = (len(out), steps)
            else: vals[name] = ev(e)
        result = ev(self.out[1])
        if check_bounds:
            for n, (b, s) in trace.items():
                if b > env_b[n] or s > steps_b[n]: raise Refusal(f'{n} took {s} steps and wrote {b} bytes, the certificate says {steps_b[n]} and {env_b[n]}')
        return result, trace, (env_b, steps_b, out_b)
class Stage:
    """a machine object run through `rune invoke --stream`"""
    def __init__(self, rune, obj):
        self.rune, self.obj = rune, obj
        plan = subprocess.run([rune, 'invoke', obj, '--plan'], capture_output=True).stdout.decode('latin1').split('\n')
        cert = plan[1]; num = lambda k: int(cert.split(k + '=')[1].split()[0])
        self.WB = (num('width_bits') + 7) // 8
        sym = [l for l in plan if l.startswith('input symbol bytes=')]
        self.plan = (num('steps_per_symbol'), num('emit_per_symbol'), self.WB, int(sym[0].split('=')[1]) if sym else 0)
        names = [l.split()[2] for l in plan if l.startswith('state ')]
        self.initial = [i for i, l in enumerate([l for l in plan if l.startswith('state ')]) if ' initial' in l][0]
    def walk(self, inst):
        """a stage that reads no symbols: its attempts one at a time through `rune invoke --state` (not the stream route), until it halts"""
        inst = inst + bytes(self.WB - len(inst)); state, out, steps = self.initial, b'', 0
        for _ in range(self.plan[0] + 2):
            p = subprocess.run([self.rune, 'invoke', self.obj, '--state', str(state), '--instance', inst.hex()], capture_output=True)
            o = bytes.fromhex(p.stdout.decode().split('\n')[0])
            if o[0] == 1: return out, steps
            if o[0] != 0: raise Refusal(f'a stage refused: class {o[0]}')
            state = int.from_bytes(o[3:5], 'big'); inst = o[5:5 + self.WB]; steps += 1
            if len(o) > 5 + self.WB: k = o[5 + self.WB]; out += o[6 + self.WB:6 + self.WB + k]
        raise Refusal('a stage did not halt')
    def stream_run(self, inst, data):
        inst = inst + bytes(self.WB - len(inst)); state, out, pos, steps = self.initial, b'', 0, 0
        limit = len(data) // CHUNK + 6
        for _ in range(limit):
            part = data[pos:pos + CHUNK]; end = 1 if pos + len(part) >= len(data) else 0
            p = subprocess.run([self.rune, 'invoke', self.obj, '--stream'], input=state.to_bytes(2, 'big') + len(part).to_bytes(2, 'big') + bytes([end]) + inst + part, capture_output=True)
            lines = p.stdout.decode().split('\n'); o = bytes.fromhex(lines[0]); WB = self.WB
            cls, state, used, inst = o[0], int.from_bytes(o[1:3], 'big'), int.from_bytes(o[3:5], 'big'), o[5:5 + WB]
            n = int.from_bytes(o[5 + WB:9 + WB], 'big'); out += o[9 + WB:9 + WB + n]; pos += used; steps += int(lines[1].split('steps=')[1])
            if cls == 1: return out, steps
            if cls != 0: raise Refusal(f'a stage refused: class {cls}')
        raise Refusal('a stage did not halt')
