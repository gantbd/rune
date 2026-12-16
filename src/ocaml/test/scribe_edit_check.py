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


def fmt(t):
    return t if isinstance(t, str) else "(" + " ".join(fmt(x) for x in t) + ")"


def atom(t):
    return isinstance(t, str) and not t.startswith('"') and t != "then"


EFFECTS = ("reads", "writes", "creates", "destroys")


def edge_words(e):
    """The sentence of an edge: from and to first, then the clauses in the order written, the rosetta among them."""
    parts = e[1:]
    if len(parts) < 3 or head(parts[0]) != "from" or head(parts[1]) != "to" or sum(1 for c in parts if head(c) == "rosetta") != 1:
        return None
    if not (len(parts[0]) == 2 and atom(parts[0][1]) and len(parts[1]) == 2 and atom(parts[1][1])):
        return None
    words = ["add", "edge", "from", parts[0][1], "to", parts[1][1]]
    for c in parts[2:]:
        h = head(c)
        if h == "rosetta":
            words += ["rosetta", fmt(c)]
        elif h == "emit" and len(c) == 2 and atom(c[1]):
            words += ["emitting", c[1]]
        elif h == "next" and len(c) == 3 and atom(c[1]):
            words += ["setting", c[1], "to", fmt(c[2])]
        elif h == "on-symbol" and len(c) == 3 and atom(c[1]) and c[2] == "any":
            words += ["on", "symbol", c[1]]
        elif c == ["on-end"]:
            words += ["on", "end"]
        elif h == "on-value" and len(c) == 3 and atom(c[1]) and head(c[2]) == "range" and len(c[2]) == 3 and atom(c[2][1]) and atom(c[2][2]):
            words += ["when", c[1], "is", "between", c[2][1], "and", c[2][2]]
        elif h == "on-value" and len(c) == 3 and atom(c[1]) and head(c[2]) == "set" and len(c[2]) > 1 and all(atom(v) for v in c[2][1:]):
            words += ["when", c[1], "is", "one", "of", " ".join(c[2][1:])]
        elif h == "gate" and len(c) == 2 and atom(c[1]):
            words += ["gated", "by", c[1]]
        elif h in EFFECTS and len(c) == 2 and atom(c[1]):
            words += [h, c[1]]
        else:
            words += ["containing", fmt(c)]
    return words


def named_words(k):
    """A state, signal, condition, relation, gate or nested machine, its forms in the order written."""
    h = k[0]
    if len(k) < 3 or not atom(k[1]) or sum(1 for x in k[2:] if head(x) == "rosetta") != 1:
        return None
    if h == "gate" and sum(1 for x in k[2:] if head(x) == "criteria") > 1:
        return None
    words = ["add", h, k[1]]
    for x in k[2:]:
        if head(x) == "rosetta":
            words += ["rosetta", fmt(x)]
        elif h == "gate" and head(x) == "criteria" and len(x) == 2:
            words += ["requiring", fmt(x[1])]
        else:
            words += ["containing", fmt(x)]
    return words


def kid_sentences(kids, root, scope):
    """The sentences that say the children of a machine or a composition, each beginning with the scope; (sentences, named, fallback)."""
    sent, named, fallback = [], 0, 0
    pre = scope
    for k in kids:
        h = head(k)
        w = None
        if h == "rosetta":
            continue
        if h == "machine" and root == "machine" and len(k) >= 3 and atom(k[1]) and sum(1 for x in k[2:] if head(x) == "rosetta") == 1:
            own = [x for x in k[2:] if head(x) == "rosetta"]
            sent.append(pre + ["add", "machine", k[1], "rosetta", fmt(own[0])])
            inner, n2, f2 = kid_sentences(k[2:], "machine", pre + ["within", "machine", k[1]])
            sent += inner
            named += 1 + n2
            fallback += f2
            continue
        if h in ("state", "signal", "condition", "relation", "gate"):
            w = named_words(k)
        elif h == "edge":
            w = edge_words(k)
        elif h == "component" and len(k) == 3 and atom(k[1]):
            w = ["add", "component", k[1], "as", fmt(k[2])]
        elif h == "initial" and len(k) == 2 and atom(k[1]):
            w = ["set", "initial", "to", k[1]]
        elif h == "permits" and len(k) > 1 and all(atom(x) for x in k[1:]):
            w = ["set", "permits", "to"] + k[1:]
        elif h == "input-symbol" and len(k) == 3 and atom(k[1]) and head(k[2]) == "bytes" and len(k[2]) == 2 and atom(k[2][1]):
            w = ["set", "input", "symbol", k[1], "to", k[2][1], "bytes"]
        elif h == "input-stream" and len(k) == 2 and head(k[1]) == "vector" and len(k[1]) == 3 and atom(k[1][1]) and atom(k[1][2]):
            w = ["set", "input", "stream", "to", k[1][1], "of", k[1][2]]
        elif h == "input-cost" and len(k) == 5 and [head(x) for x in k[1:]] == ["on-symbol", "on-end", "transition", "emit"] and all(len(x) == 2 and atom(x[1]) for x in k[1:]):
            w = ["set", "input", "cost", "to"] + [x[1] for x in k[1:]]
        elif h == "exits" and len(k) > 1 and all(isinstance(p, list) and len(p) == 2 and atom(p[0]) and atom(p[1]) for p in k[1:]):
            sent += [pre + ["add", "exit", p[0], "to", p[1]] for p in k[1:]]
            named += len(k) - 1
            continue
        elif h == "stage" and len(k) == 3 and atom(k[1]) and atom(k[2]):
            w = ["add", "stage", k[1], "of", k[2]]
        elif h == "input" and len(k) == 3 and atom(k[1]) and head(k[2]) == "bytes" and len(k[2]) == 2 and atom(k[2][1]):
            w = ["add", "input", k[1], "of", k[2][1], "bytes"]
        elif h == "let" and len(k) == 3 and atom(k[1]) and head(k[2]) in ("run", "product") and len(k[2]) >= 2 and atom(k[2][1]):
            kind, parts, ok = k[2][0], [], True
            for c in k[2][2:]:
                ch = head(c)
                if kind == "run" and ch in ("instance", "stream") and len(c) == 2:
                    parts += [ch, fmt(c[1])]
                elif ch in ("bound", "cut", "max") and len(c) == 2 and atom(c[1]) and (kind == "product" or ch == "bound"):
                    parts += [ch, c[1]]
                elif kind == "product" and ch == "stream" and len(c) == 2:
                    parts += ["stream", fmt(c[1])]
                else:
                    ok = False
            w = ["add", kind, k[1], "of", k[2][1]] + parts if ok else None
        elif h == "let" and len(k) == 3 and atom(k[1]) and head(k[2]) not in ("run", "product"):
            w = ["add", "let", k[1], "as", fmt(k[2])]
        elif h == "ref" and len(k) == 3 and atom(k[1]) and atom(k[2]):
            w = ["add", "ref", k[1], k[2]]
        elif h == "output" and len(k) == 2:
            w = ["set", "output", "to", fmt(k[1])]
        if w is None:
            w = ["add", "form", fmt(k)]
            fallback += 1
        else:
            named += 1
        sent.append(pre + w)
    return sent, named, fallback


def to_sentences(tree):
    """Every form of an admitted machine or composition as a sentence where one exists, and as add form where not.
    Returns (sentences, named, fallback), or None when the file is not one the sentences can begin."""
    root, name, kids = tree[0], tree[1], tree[2:]
    if root not in ("machine", "composition") or not atom(name):
        return None
    ros = [k for k in kids if head(k) == "rosetta"]
    if len(ros) != 1 or (root == "composition" and head(kids[0]) != "rosetta"):
        return None
    sent = [["new", root, name, "rosetta", fmt(ros[0])]]
    more, named, fallback = kid_sentences(kids, root, [])
    return sent + more, named, fallback


def corpus(rune, work, files):
    """Each admitted file is built from nothing by the sentences that say it, and equals its own canonical layout."""
    bad = built = named = fallback = skipped = 0
    for i, f in enumerate(files):
        try:
            tree = read(open(f).read())
        except Exception:
            skipped += 1
            continue
        conv = to_sentences(tree) if isinstance(tree, list) else None
        canon = os.path.join(work, f"c{i}-canon.rune")
        if conv is None or run(rune, "-o", canon, f).returncode != 0:
            skipped += 1
            continue
        sent, n, fb = conv
        out = os.path.join(work, f"c{i}-built.rune")
        # the suffix of the target names its kind
        out = os.path.join(work, f"c{i}-" + os.path.basename(f))
        r = run(rune, *join_then(sent), "in", out)
        if r.returncode != 0:
            print(f"  {os.path.basename(f)}: the sentences are refused: {r.stderr.strip()[:300]}")
            bad += 1
            continue
        if open(canon).read() != open(out).read():
            print(f"  {os.path.basename(f)}: the built file differs from its canonical layout")
            bad += 1
            continue
        built += 1
        named += n
        fallback += fb
        os.remove(out)
        os.remove(canon)
    print(f"  corpus: {built} files built from nothing equal their canonical layout; {named} forms by a sentence, {fallback} by add form, {skipped} skipped")
    return bad, built, named


if __name__ == "__main__":
    mode = sys.argv[1]
    if mode == "buildup":
        rune, work = sys.argv[2:4]
        seeds = range(int(sys.argv[4]))
        sys.exit(1 if buildup(rune, work, seeds) else 0)
    if mode == "names":
        tree = read(open(sys.argv[2]).read())
        print(" ".join(f"{head(c)}:{second(c) if second(c) and not isinstance(second(c), list) else '-'}" if head(c) != "edge" else
                       "edge:" + next(x[1] for x in c[1:] if head(x) == "from") + ">" + next(x[1] for x in c[1:] if head(x) == "to")
                       for c in tree[2:] if isinstance(c, list)))
        sys.exit(0)
    if mode == "corpus":
        rune, work = sys.argv[2:4]
        bad, built, named = corpus(rune, work, sys.argv[4:])
        sys.exit(1 if bad or built == 0 else 0)
    if mode == "delta":
        kind, before, after = sys.argv[2:5]
        kv = dict(a.split("=", 1) for a in sys.argv[5:])
        sys.exit(0 if delta(kind, before, after, **kv) else 1)
    sys.exit(2)
