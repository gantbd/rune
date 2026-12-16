"""The independent check of the edit sentences of `rune scribe` (req/scribe-edit-v1.md).

It owns three things the OCaml module does not share with it: a reader of Rune text, the meaning of each sentence (a delta
on the list of top-level children of a machine), and a generator of machines that are built from nothing by sentences and
compared with the same machine written down directly and laid out by `rune scribe -o`."""
import os, random, subprocess, sys

KEYS = ["intent", "values", "outcomes", "who", "what", "when", "where", "why", "how", "extent", "examples"]


def read(text):
    pos = 0
    n = len(text)

    def skip():
        nonlocal pos
        while pos < n and text[pos] in " \t\r\n":
            pos += 1

    def form():
        nonlocal pos
        skip()
        if text[pos] == "(":
            pos += 1
            items = []
            while True:
                skip()
                if text[pos] == ")":
                    pos += 1
                    return items
                items.append(form())
        if text[pos] == '"':
            start = pos
            pos += 1
            while text[pos] != '"':
                pos += 2 if text[pos] == "\\" else 1
            pos += 1
            return text[start:pos]
        start = pos
        while pos < n and text[pos] not in ' \t\r\n()";':
            pos += 1
        return text[start:pos]

    tree = form()
    skip()
    assert pos == n, "more than one form"
    return tree


def children(path):
    tree = read(open(path).read())
    assert tree[0] == "machine"
    return tree[1], tree[2:]


def head(c):
    return c[0] if isinstance(c, list) and c else None


def second(c):
    return c[1] if isinstance(c, list) and len(c) > 1 else None


def rosetta(intent=None, values="test", base=None):
    """a rosetta written down directly: eleven keys, the intent and outcomes from the text"""
    text = intent or "hold the test machine"
    parts = []
    for k in KEYS:
        if k in ("intent", "outcomes"):
            parts.append(f'({k} "{text}")')
        elif k == "values":
            parts.append(f"(values {values})")
        else:
            parts.append(f'({k} "{k} of the test")')
    return "(rosetta " + " ".join(parts) + ")"


NEW = ["new", "machine", "gen", "because", "hold the test machine", "with", "values", "test"] + sum(
    ([ "with", k, f"{k} of the test"] for k in KEYS if k not in ("intent", "values", "outcomes")), [])


def run(rune, *args):
    return subprocess.run([rune, "scribe", *args], capture_output=True, text=True)


def generate(seed, rune, work):
    """One machine from nothing by sentences, and the same machine written down directly. Returns (sentences, source)."""
    rng = random.Random(seed)
    states = [f"s{i}" for i in range(rng.randint(2, 7))]
    signals = [f"g{i}" for i in range(rng.randint(0, min(3, len(states) - 1)))]
    comps = [f"c{i}" for i in range(rng.randint(0, 2))]
    sent = [list(NEW)]
    kids = []
    for s in states:
        sent.append(["add", "state", s, "because", f"state {s}"])
        kids.append(f"(state {s} {rosetta(f'state {s}')})")
    sent.append(["set", "initial", "to", states[0]])
    kids.append(f"(initial {states[0]})")
    for g in signals:
        sent.append(["add", "signal", g])
        kids.append(f"(signal {g} {rosetta()})")
    for c in comps:
        sent.append(["add", "component", c, "as", "(u 8)"])
        kids.append(f"(component {c} (u 8))")
    # a chain: one edge out of each state, so no state needs a scrutinee and no cycle of edges reads no symbol
    edges = [(states[i], states[i + 1]) for i in range(len(states) - 1)]
    emitters = list(signals) + [None] * (len(edges) - len(signals))
    rng.shuffle(emitters)
    emitted = set()
    for i, (a, b) in enumerate(edges):
        emit = emitters[i] if i < len(emitters) else None
        words = ["add", "edge", "from", a, "to", b]
        text = f"(edge (from {a}) (to {b}) "
        why = f"edge {i}"
        words += ["because", why]
        text += rosetta(why)
        if emit:
            words += ["emitting", emit]
            emitted.add(emit)
        if rng.random() < 0.4:
            words += ["containing", f'(precondition "p{i}")']
        # the order in the tree: from, to, rosetta, emit, containing
        body = [f"(from {a})", f"(to {b})", rosetta(why)]
        if emit:
            body.append(f"(emit {emit})")
        if words[-2:-1] == ["containing"]:
            body.append(f'(precondition "p{i}")')
        sent.append(words)
        kids.append("(edge " + " ".join(body) + ")")
    source = "(machine gen " + rosetta() + " " + " ".join(kids) + ")\n"
    return sent, source


def join_then(sentences):
    out = []
    for i, s in enumerate(sentences):
        if i:
            out.append("then")
        out += s
    return out


def buildup(rune, work, seeds):
    """Every seeded machine is built by one run of `then`-joined sentences and equals the directly written machine."""
    bad = 0
    for seed in seeds:
        sent, source = generate(seed, rune, work)
        direct = os.path.join(work, f"direct-{seed}.machine.rune")
        canon = os.path.join(work, f"canon-{seed}.machine.rune")
        built = os.path.join(work, f"built-{seed}.machine.rune")
        open(direct, "w").write(source)
        r = run(rune, "-o", canon, direct)
        if r.returncode != 0:
            print(f"  seed {seed}: the directly written machine is refused: {r.stderr.strip()[:300]}")
            bad += 1
            continue
        r = run(rune, *join_then(sent), "in", built)
        if r.returncode != 0:
            print(f"  seed {seed}: the sentences are refused: {r.stderr.strip()[:300]}")
            bad += 1
            continue
        if open(canon).read() != open(built).read():
            print(f"  seed {seed}: the built machine differs from the directly written one")
            bad += 1
        if run(rune, "--check", built).returncode != 0:
            print(f"  seed {seed}: the built machine is not canonical")
            bad += 1
    return bad


def delta(kind, before, after, **k):
    """The meaning of a sentence as a delta on the list of top-level children."""
    _, b = children(before)
    _, a = children(after)
    if kind == "remove":
        want = [c for c in b if not (head(c) == k["kind"] and second(c) == k["name"])]
    elif kind == "remove-edge":
        hits = [c for c in b if head(c) == "edge" and ["from", k["a"]] in c[1:] and ["to", k["b"]] in c[1:]]
        want = [c for c in b if c is not hits[0]] if len(hits) == 1 else None
    elif kind == "initial":
        want = [["initial", k["name"]] if head(c) == "initial" else c for c in b]
    elif kind == "rename":
        o, n = k["a"], k["b"]

        def sub(x):
            if x == o:
                return n
            return x

        want = []
        for c in b:
            if head(c) == "state" and second(c) == o:
                want.append(["state", n] + c[2:])
            elif head(c) == "edge":
                want.append(["edge"] + [[p[0], sub(p[1])] if head(p) in ("from", "to") else p for p in c[1:]])
            elif head(c) == "initial":
                want.append(["initial", sub(c[1])] + c[2:])
            else:
                want.append(c)
    else:
        raise ValueError(kind)

    def key(c):  # the printer sorts the sections by rank, stably: compare as multisets of children
        return repr(c)

    return want is not None and sorted(map(key, want)) == sorted(map(key, a))


if __name__ == "__main__":
    mode = sys.argv[1]
    if mode == "buildup":
        rune, work = sys.argv[2:4]
        seeds = range(int(sys.argv[4]))
        sys.exit(1 if buildup(rune, work, seeds) else 0)
    if mode == "delta":
        kind, before, after = sys.argv[2:5]
        kv = dict(a.split("=", 1) for a in sys.argv[5:])
        sys.exit(0 if delta(kind, before, after, **kv) else 1)
    sys.exit(2)
