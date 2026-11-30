#!/usr/bin/env python3
"""Executable specification of Sexplib0.Sexp.to_string_hum.

A direct port of the parts of OCaml's Format (stdlib format.ml) that to_string_hum uses:
the token queue with lazily known sizes, the scan stack, structural boxes (Pp_box), break
hints, forced newlines, and the end-of-print flush. The Rune port follows this file; both are
checked against the real OCaml printer (the oracle). Margin 78, indent 1.

usage: hum_reference.py < sexp   (parses a restricted s-expression, prints its hum form)
"""
import sys
from collections import deque

INF = 1000000010
MARGIN = 78
MAX_INDENT = MARGIN - 10


class Elem:
    __slots__ = ('size', 'token', 'length')

    def __init__(self, size, token, length):
        self.size, self.token, self.length = size, token, length


class Formatter:
    def __init__(self):
        self.queue = deque()
        self.out = []
        self.scan = []          # (left_total, Elem)
        self.boxes = []         # (box_type, width)
        self.space_left = MARGIN
        self.current_indent = 0
        self.is_new_line = True
        self.left_total = 1
        self.right_total = 1
        self.depth = 1
        sys_tok = Elem(-1, ('begin', 0, 'hov'), 0)
        self.queue.append(sys_tok)
        self.scan.append((-1, Elem(-1, ('text', ''), 0)))
        self.scan.append((1, sys_tok))

    # ---- output ----
    def text(self, s):
        self.out.append(s)

    def break_new_line(self, width, offset=0):
        self.out.append('\n')
        self.is_new_line = True
        indent = MARGIN - width + offset
        real = min(MAX_INDENT, indent)
        self.current_indent = real
        self.space_left = MARGIN - self.current_indent
        self.out.append(' ' * real)

    def break_same_line(self, width):
        self.space_left -= width
        self.out.append(' ' * width)

    def force_break_line(self):
        if not self.boxes:
            self.out.append('\n')
            return
        box_type, width = self.boxes[-1]
        if width > self.space_left and box_type in ('vbox', 'hvbox', 'hov', 'box'):
            self.break_new_line(width)

    # ---- tokens ----
    def format_token(self, size, token):
        kind = token[0]
        if kind == 'text':
            self.space_left -= size
            self.out.append(token[1])
            self.is_new_line = False
        elif kind == 'begin':
            _, off, ty = token
            insertion_point = MARGIN - self.space_left
            if insertion_point > MAX_INDENT:
                self.force_break_line()
            width = self.space_left - off
            box_type = ty if size > self.space_left else 'fits'
            if ty == 'vbox':
                box_type = 'vbox'
            self.boxes.append((box_type, width))
        elif kind == 'end':
            if self.boxes:
                self.boxes.pop()
        elif kind == 'newline':
            if not self.boxes:
                self.out.append('\n')
            else:
                self.break_new_line(self.boxes[-1][1])
        elif kind == 'break':
            _, fit_width, break_offset = token
            if not self.boxes:
                return
            box_type, width = self.boxes[-1]
            if box_type == 'hov':
                if size > self.space_left:
                    self.break_new_line(width, break_offset)
                else:
                    self.break_same_line(fit_width)
            elif box_type == 'box':
                if self.is_new_line:
                    self.break_same_line(fit_width)
                elif size > self.space_left:
                    self.break_new_line(width, break_offset)
                elif self.current_indent > MARGIN - width + break_offset:
                    self.break_new_line(width, break_offset)
                else:
                    self.break_same_line(fit_width)
            elif box_type in ('hvbox', 'vbox'):
                self.break_new_line(width, break_offset)
            else:  # fits, hbox
                self.break_same_line(fit_width)
        else:
            raise AssertionError(kind)

    def advance_left(self):
        while self.queue:
            e = self.queue[0]
            pending = self.right_total - self.left_total
            if e.size >= 0 or pending >= self.space_left:
                self.queue.popleft()
                size = e.size if e.size >= 0 else INF
                self.format_token(size, e.token)
                self.left_total += e.length
            else:
                break

    def enqueue(self, elem):
        self.right_total += elem.length
        self.queue.append(elem)

    def enqueue_advance(self, elem):
        self.enqueue(elem)
        self.advance_left()

    def init_scan_stack(self):
        self.scan = [(-1, Elem(-1, ('text', ''), 0))]

    def set_size(self, ty):
        if not self.scan:
            return
        left_total, elem = self.scan[-1]
        size = elem.size
        if left_total < self.left_total:
            self.init_scan_stack()
            return
        kind = elem.token[0]
        if kind == 'break':
            if ty:
                elem.size = self.right_total + size
                self.scan.pop()
        elif kind == 'begin':
            if not ty:
                elem.size = self.right_total + size
                self.scan.pop()

    def scan_push(self, b, elem):
        self.enqueue(elem)
        if b:
            self.set_size(True)
        self.scan.append((self.right_total, elem))

    # ---- the printing primitives to_string_hum uses ----
    def open_box(self, indent):
        self.depth += 1
        self.scan_push(False, Elem(-self.right_total, ('begin', indent, 'box'), 0))

    def close_box(self):
        if self.depth > 1:
            self.enqueue(Elem(0, ('end',), 0))
            self.set_size(True)
            self.set_size(False)
            self.depth -= 1

    def print_string(self, s):
        self.enqueue_advance(Elem(len(s), ('text', s), len(s)))

    def print_space(self):
        self.scan_push(True, Elem(-self.right_total, ('break', 1, 0), 1))

    def force_newline(self):
        self.enqueue_advance(Elem(0, ('newline',), 0))

    def flush(self):
        while self.depth > 1:
            self.close_box()
        self.right_total = INF
        self.advance_left()
        return ''.join(self.out)


# ---- Sexplib0 printing of atoms and lists ----
def must_escape(s):
    """Sexplib0's must_escape: true for the empty string, or when the scan from the last byte
    finds a delimiter, a byte outside the printable ASCII range, or a #| or |# pair."""
    return len(s) == 0 or must_escape_from(s, len(s) - 1)


def must_escape_from(s, i):
    while True:
        c = s[i]
        o = ord(c)
        if c in '"();\\':
            return True
        if c == '|':
            return i > 0 and (s[i - 1] == '#' or must_escape_from(s, i - 1))
        if c == '#':
            return i > 0 and (s[i - 1] == '|' or must_escape_from(s, i - 1))
        if o <= 32 or o >= 127:
            return True
        if i > 0:
            i -= 1
            continue
        return False


def escaped(s):
    out = []
    for ch in s:
        o = ord(ch)
        if ch in '"\\':
            out.append('\\' + ch)
        elif ch == '\n':
            out.append('\\n')
        elif ch == '\t':
            out.append('\\t')
        elif ch == '\r':
            out.append('\\r')
        elif ch == '\b':
            out.append('\\b')
        elif 32 <= o <= 126:
            out.append(ch)
        else:
            out.append('\\%03d' % o)
    return ''.join(out)


def esc_str(s):
    return '"' + escaped(s) + '"'


def is_one_line(s):
    i = s.find('\n')
    return i < 0 or i + 1 == len(s)


def pp_atom(f, s):
    if not must_escape(s):
        f.print_string(s)
    elif is_one_line(s):
        f.print_string(esc_str(s))
    else:
        # the multi-line path: a box of indent 0 (a Pp_box), lines joined by forced newlines
        f.depth += 1
        f.scan_push(False, Elem(-f.right_total, ('begin', 0, 'box'), 0))
        f.print_string(' "')
        index = 0
        while True:
            nl = s.find('\n', index)
            line = s[index:] if nl < 0 else s[index:nl]
            f.print_string(escaped(line))
            if nl < 0:
                break
            f.print_string('\\')
            f.force_newline()
            f.print_string('\\n')
            index = nl + 1
        f.print_string('"')
        f.close_box()


def pp_sexp(f, x):
    if isinstance(x, str):
        pp_atom(f, x)
    elif x:
        f.open_box(1)
        f.print_string('(')
        pp_sexp(f, x[0])
        for y in x[1:]:
            f.print_space()
            pp_sexp(f, y)
        f.print_string(')')
        f.close_box()
    else:
        f.print_string('()')


def to_string_hum(x):
    if isinstance(x, str) and '\n' not in x:
        return escaped_atom_mach(x)
    f = Formatter()
    pp_sexp(f, x)
    return f.flush()


def escaped_atom_mach(s):
    return esc_str(s) if must_escape(s) else s


if __name__ == '__main__':
    raise SystemExit('import hum_reference; use to_string_hum')
