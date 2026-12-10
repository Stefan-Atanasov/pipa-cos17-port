#!/usr/bin/env python3
"""NDS32 (AndeStar V3, big-endian code) disassembler wrapper for Novatek touch FW.

- Uses nds32le-elf-objdump (-m n1h_v3 -EB) as an oracle for the base ISA
  (every halfword address is decoded once, PC-relative targets are rebased).
- Adds what objdump does not decode for raw binaries:
    ex9.it imm5 (0xdd40|i), ex9.it imm9 (0xea00|i, i>=32)  -> ITB table expansion
      (j/jal inside the table are absolute: {PC[31:25], imm24, 0})
    ifcall9 (0xf800|imm9, target = pc + imm9*2), ifret16 (0x83ff)
    ifcall  (0x4e00xxxx, target = pc + sext16*2)
- Recursive-descent from reset/vector/ITB/pointer roots, switch tables
  (movi rX,#tab ; ex9/lh [rX+(r0<<1)] ; add ; jr rX), linear fill of the rest.
Usage: nds32dis.py <ilm> <out.dis> [<dlm> <dlm_base>]  -> also writes <out>.json
"""
import sys, os, re, json, subprocess, struct, tempfile

OBJDUMP = 'nds32le-elf-objdump'
BR_MN = {'j', 'jal', 'j8', 'beq', 'bne', 'beqz', 'bnez', 'bgez', 'bltz', 'bgtz', 'blez',
         'bgezal', 'bltzal', 'beqz38', 'bnez38', 'beqs38', 'bnes38', 'beqzs8', 'bnezs8',
         'beqc', 'bnec'}


def oracle_decode(blobs):
    """blobs: list of 2- or 4-byte bytes. returns list of (mnemonic, operands, target_off or None)."""
    slot = 4
    buf = bytearray()
    for b in blobs:
        if len(b) == 2:
            buf += b + b'\x92\x00'
        else:
            buf += b
    with tempfile.NamedTemporaryFile(dir=os.environ.get('TMPDIR'), delete=False) as f:
        f.write(buf)
        fn = f.name
    out = subprocess.run([OBJDUMP, '-D', '-b', 'binary', '-m', 'n1h_v3', '-EB', fn],
                         capture_output=True, text=True).stdout
    os.unlink(fn)
    res = [None] * len(blobs)
    for line in out.splitlines():
        m = re.match(r'^\s*([0-9a-f]+):\t([0-9a-f ]+?)\s*\t(.*)$', line)
        if not m:
            continue
        a = int(m.group(1), 16)
        if a % slot:
            continue
        i = a // slot
        if i >= len(res):
            continue
        txt = m.group(3).strip()
        parts = txt.split(None, 1)
        mn = parts[0]
        ops = parts[1] if len(parts) > 1 else ''
        tgt = None
        if mn in BR_MN:
            mm = re.search(r'0x([0-9a-f]+)\s*$', ops)
            if mm:
                tgt = int(mm.group(1), 16) - a
        res[i] = (mn, ops, tgt)
    return res


def s16(x):
    return x - 0x10000 if x & 0x8000 else x


class Dis:
    def __init__(self, code, base=0, itb=None):
        self.code = code
        self.base = base
        self.n = len(code)
        self.itb = itb if itb is not None else self.find_itb()
        self.ins = {}  # addr -> dict
        self._decode_all()

    def find_itb(self):
        # movi rX,#imm ; mtusr rX,$itb   (42 0e 00 21 for r0)
        c = self.code
        for m in re.finditer(rb'\x42[\x00-\xff]\x00\x21', c):
            p = m.start()
            if c[p + 1] & 0x0f != 0x0e:
                continue
            w = struct.unpack('>I', c[p - 4:p])[0]
            if (w >> 25) == 0x22:  # movi
                imm = w & 0xfffff
                if imm & 0x80000:
                    imm -= 0x100000
                return imm
        return None

    def _decode_all(self):
        c = self.code
        keys = {}
        order = []
        lens = {}
        for a in range(0, self.n - 1, 2):
            L = 2 if c[a] & 0x80 else 4
            if a + L > self.n:
                continue
            k = bytes(c[a:a + L])
            lens[a] = k
            if k not in keys:
                keys[k] = len(order)
                order.append(k)
        dec = oracle_decode(order)
        self.raw = {}
        for a, k in lens.items():
            self.raw[a] = (k, dec[keys[k]])
        # ITB table
        self.itbd = []
        if self.itb is not None:
            tb = [bytes(c[self.itb + 4 * i:self.itb + 4 * i + 4]) for i in range(512)]
            td = oracle_decode(tb)
            for i, (b, d) in enumerate(zip(tb, td)):
                w = struct.unpack('>I', b)[0]
                mn, ops, _ = d if d else ('?', '', None)
                tgt = None
                if (w >> 25) == 0x24:  # J-format j/jal: absolute in EX9
                    tgt = (w & 0xffffff) << 1
                    ops = '0x%x' % tgt
                self.itbd.append((mn, ops, tgt, w))

    def insn(self, a):
        """decoded instruction at a: dict(len, mn, ops, tgt, kind, ex9)"""
        if a in self.ins:
            return self.ins[a]
        if a not in self.raw:
            return None
        k, d = self.raw[a]
        L = len(k)
        h = (k[0] << 8) | k[1]
        mn, ops, tgt = d if d else ('*unknown*', '', None)
        if tgt is not None:
            tgt = a + tgt
            ops = re.sub(r'0x[0-9a-f]+\s*$', '0x%x' % tgt, ops)
        ex9 = None
        if L == 2 and 0xdd40 <= h <= 0xdd5f:
            ex9 = h & 0x1f
        elif L == 2 and (h & 0xfe00) == 0xea00 and (h & 0x1ff) >= 32:
            ex9 = h & 0x1ff
        if ex9 is not None:
            emn, eops, etgt, w = self.itbd[ex9]
            r = dict(len=2, mn='ex9.it', ops='#%d' % ex9, tgt=etgt, emn=emn, eops=eops, ex9=ex9)
        elif L == 2 and (h & 0xfe00) == 0xf800:
            r = dict(len=2, mn='ifcall9', ops='', tgt=a + ((h & 0x1ff) << 1))
        elif L == 2 and h == 0x83ff:
            r = dict(len=2, mn='ifret16', ops='', tgt=None)
        elif L == 4 and k[0] == 0x4e and k[1] == 0x00:
            t = a + (s16((k[2] << 8) | k[3]) << 1)
            r = dict(len=4, mn='ifcall', ops='', tgt=t)
        elif L == 4 and k == b'\x4a\x00\x00\x61':
            r = dict(len=4, mn='ifret', ops='', tgt=None)
        else:
            r = dict(len=L, mn=mn, ops=ops, tgt=tgt)
        if r['tgt'] is not None and r['mn'] in ('ifcall9', 'ifcall'):
            r['ops'] = '0x%x' % r['tgt']
        r['bytes'] = k
        self.ins[a] = r
        return r


def eff(r):
    """effective mnemonic/operands (ex9 expanded)"""
    if r['mn'] == 'ex9.it':
        return r['emn'], r['eops']
    return r['mn'], r['ops']


def flow(r):
    """returns (falls_through, branch_targets, call_targets, is_indirect_jump)"""
    mn, ops = eff(r)
    t = r.get('tgt')
    if mn in ('j', 'j8'):
        return False, [t], [], False
    if mn == 'jal':
        return True, [], [t], False
    if mn in ('ifcall9', 'ifcall'):
        return True, [], [t], False
    if mn in BR_MN:
        return True, [t], [], False
    if mn.startswith('ifret'):
        # ifret is a NOP when IFCON=0 (code shared between inline-call and fall-through)
        return True, [], [], False
    if mn in ('ret', 'ret5', 'iret', 'pop25', 'retr'):
        return False, [], [], False
    if mn in ('jr', 'jr5'):
        if '$lp' in ops:
            return False, [], [], False
        return False, [], [], True
    if mn in ('jral', 'jral5'):
        return True, [], [], False
    if mn == 'break' and '0x7fff' in ops:
        return False, [], [], False
    return True, [], [], False


def analyze(d, extra_roots=()):
    c = d.code
    roots = [0]
    # vector table: 4-byte slots after reset up to first non-insn; take words until 0x124
    for a in range(4, 0x124, 4):
        roots.append(a)
    # ITB j/jal targets
    calls = set()
    for (mn, ops, t, w) in d.itbd:
        if t is not None and t < d.n:
            if mn == 'jal':
                calls.add(t)
            roots.append(t)
    # pointers stored in ILM low area (exception dispatch 0x124..)
    for a in range(0x124, 0x400, 4):
        v = struct.unpack('<I', c[a:a + 4])[0]
        if v == 0:
            continue
        if not (0x200 <= v < d.n and v % 2 == 0):
            break
        roots.append(v)
        calls.add(v)
    for a in range(0x340, 0x400, 2):
        r = d.insn(a)
        if r and r['mn'] == 'movi' and r['ops'].startswith('$r15'):
            v = int(r['ops'].split('#')[1], 0)
            if 0x200 <= v < d.n:
                roots.append(v)
                calls.add(v)
    roots += list(extra_roots)
    calls |= set(extra_roots)
    code = set()
    data = {}  # addr -> len (jump tables)
    jt = {}    # jr addr -> list of targets
    work = list(roots)
    seen = set()
    while work:
        a = work.pop()
        hist = []
        while a not in seen and 0 <= a < d.n:
            if d.itb is not None and d.itb <= a < d.itb + 2048:
                break
            r = d.insn(a)
            if r is None:
                break
            seen.add(a)
            code.add(a)
            hist.append((a, r))
            ft, br, cl, ind = flow(r)
            for t in br:
                if t is not None:
                    work.append(t)
            for t in cl:
                if t is not None:
                    calls.add(t)
                    work.append(t)
            if ind:
                tabs = find_jtab(d, a, hist[-16:-1][::-1])
                if tabs:
                    base, ents, size, esz = tabs
                    jt[a] = ents
                    data[base] = (size, esz)
                    for t in ents:
                        work.append(t)
                        seen.discard(t) if t in data else None
            if not ft:
                break
            a += r['len']
    return code, calls, jt, data


def prev_insns(d, a, n=8, code=None):
    """walk backwards (heuristic): try 2/4 byte predecessors"""
    out = []
    cur = a
    for _ in range(n):
        p = None
        for L in (2, 4):
            r = d.insn(cur - L)
            if r and r['len'] == L:
                p = cur - L
                break
        if p is None:
            break
        out.append((p, d.insn(p)))
        cur = p
    return out


def find_jtab(d, a, hist):
    """switch: movi rT,#tab ; l{b,h}[s] rI,[rT + (rI << s)] ; add rT,rI,rT ; jr rT"""
    r = d.insn(a)
    mn, ops = eff(r)
    m = re.search(r'\$(r\d+|ta|p0|p1|fp|gp)', ops)
    if not m:
        return None
    reg = m.group(0)
    base = None
    esz = None
    shift = 0
    for p, pr in hist:
        pmn, pops = eff(pr)
        if pmn in ('lb', 'lh', 'lbs', 'lhs', 'lw') and ('[' + reg + ' +') in pops:
            esz = {'lb': 1, 'lbs': 1, 'lh': 2, 'lhs': 2, 'lw': 4}[pmn]
        if pmn == 'add_slli' and pops.startswith(reg + ','):
            mm = re.search(r'#(0x[0-9a-f]+|\d+)\s*$', pops)
            if mm:
                shift = int(mm.group(1), 0)
        if pmn == 'movi' and pops.startswith(reg + ','):
            base = int(re.search(r'#(-?0x[0-9a-f]+|-?\d+)', pops).group(1), 0)
            break
    nxt = a + r['len']
    if base is None or esz is None or not (nxt <= base <= nxt + 2):
        return None
    signed = False
    nmax = None
    for p, pr in hist:
        pmn, pops = eff(pr)
        if pmn in ('slti45', 'sltsi45', 'slti', 'sltsi'):
            mm = re.search(r'#(0x[0-9a-f]+|\d+)', pops)
            if mm:
                nmax = int(mm.group(1), 0)
                break
    ents = []
    i = 0
    fmt = {1: '<B', 2: '<H', 4: '<I'}[esz]
    while True:
        if nmax is not None and i >= nmax:
            break
        if nmax is None and i >= 64:
            break
        o = base + esz * i
        v = struct.unpack(fmt, d.code[o:o + esz])[0] << shift
        t = base + v
        if t <= base + esz * i or t >= d.n or t % 2:
            break
        ents.append(t)
        i += 1
    if not ents:
        return None
    size = esz * len(ents)
    size += size % 2
    return base, ents, size, esz


STORE_RE = re.compile(r'^(s[bhw]|smw|sbi|shi|swi)')
MEM_RE = re.compile(r'\[\$?(\w+)?\s*(?:\+\s*#(-?0x[0-9a-f]+|-?\d+))?\]')


def find_gp(d):
    """sethi $gp,#hi ; ori $gp,$gp,#lo near reset"""
    for a in range(0x340, 0x400, 2):
        r = d.insn(a)
        if r and r['mn'] == 'sethi' and r['ops'].startswith('$gp'):
            hi = int(r['ops'].split('#')[1], 0)
            r2 = d.insn(a + 4)
            lo = int(r2['ops'].split('#')[1], 0)
            return (hi << 12) | lo
    return 0


class ConstTrack:
    """tiny per-linear-run constant propagation for address annotation"""
    def __init__(self, gp):
        self.gp = gp
        self.v = {}

    def reset(self, keep_callee=False):
        if keep_callee:
            self.v = {k: x for k, x in self.v.items() if k in ('$r6', '$r7', '$r8', '$r9', '$r10', '$r11', '$r12', '$r13', '$r14', '$fp')}
        else:
            self.v = {}

    def step(self, mn, ops):
        """returns annotation string or ''"""
        note = ''
        regs = re.findall(r'\$\w+', ops)
        imm = re.findall(r'#(-?0x[0-9a-f]+|-?\d+)', ops)
        immv = int(imm[-1], 0) if imm else None
        if mn.endswith('.gp') or mn in ('lbi.gp', 'lbsi.gp', 'lhi.gp', 'lhsi.gp', 'lwi.gp', 'sbi.gp', 'shi.gp', 'swi.gp', 'addi.gp'):
            if immv is not None:
                addr = (self.gp + immv) & 0xffffffff
                note = '@0x%x' % addr
                if mn == 'addi.gp' and regs:
                    self.v[regs[0]] = addr
                    return note
        m = MEM_RE.search(ops)
        if m and not mn.endswith('.gp') and m.group(1):
            br = '$' + m.group(1)
            if br in self.v and '<<' not in ops:
                off = int(m.group(2), 0) if m.group(2) else 0
                if mn.endswith('.bi') or mn.endswith('.bim') or mn.endswith('.bm'):
                    off = 0
                note = '@0x%x' % ((self.v[br] + off) & 0xffffffff)
        # destination update
        if not regs:
            return note
        dst = regs[0]
        if STORE_RE.match(mn) or mn.startswith('b') or mn.startswith('j') or mn in ('push25', 'pop25', 'ifcall9', 'ifcall', 'ex9.it', 'mtsr', 'mtusr', 'dsb', 'isb', 'nop'):
            if mn in ('jal', 'jral', 'jral5', 'ifcall', 'ifcall9'):
                self.reset(keep_callee=True)
            if mn in ('smw.adm', 'smw.bim', 'push25', 'pop25'):
                pass
            if MEM_RE.search(ops) and ('.bi' in mn or '.ad' in mn or '.bm' in mn):
                mm = MEM_RE.search(ops)
                if mm.group(1):
                    self.v.pop('$' + mm.group(1), None)
            return note
        if mn == 'sethi' and immv is not None:
            self.v[dst] = (immv << 12) & 0xffffffff
        elif mn in ('movi', 'movi55', 'movpi45') and immv is not None:
            self.v[dst] = immv & 0xffffffff
        elif mn in ('ori',) and len(regs) >= 2 and regs[1] in self.v and immv is not None:
            self.v[dst] = self.v[regs[1]] | immv
        elif mn in ('addi', 'addi45', 'addi333', 'subi45', 'subi333') and len(regs) >= 1 and immv is not None:
            src = regs[1] if len(regs) >= 2 else regs[0]
            if src in self.v:
                sg = -1 if mn.startswith('subi') else 1
                self.v[dst] = (self.v[src] + sg * immv) & 0xffffffff
            else:
                self.v.pop(dst, None)
        elif mn in ('mov55', 'mov') and len(regs) == 2 and regs[1] in self.v:
            self.v[dst] = self.v[regs[1]]
        else:
            self.v.pop(dst, None)
            if mn.startswith('lmw') or mn.startswith('lwi') and '.bi' in mn:
                pass
            mm = MEM_RE.search(ops)
            if mm and mm.group(1) and ('.bi' in mn or '.ad' in mn or '.bm' in mn):
                self.v.pop('$' + mm.group(1), None)
        if self.v.get(dst) is not None and mn in ('sethi', 'ori', 'movi') and self.v[dst] >= 0x100000:
            note = (note + ' ' if note else '') + '=0x%x' % self.v[dst]
        return note


def fmt_ins(a, r, labels, note=''):
    b = r['bytes'].hex(' ')
    mn, ops = r['mn'], r['ops']
    s = '%6x:\t%-12s\t%s' % (a, b, mn)
    if ops:
        s += ' ' + ops
    if r['mn'] == 'ex9.it':
        s += '\t=> %s %s' % (r['emn'], r['eops'])
    t = r.get('tgt')
    if t is not None and t in labels:
        s += '\t<%s>' % labels[t]
    if note:
        s += '\t; ' + note
    return s


def main():
    ilm = open(sys.argv[1], 'rb').read()
    outp = sys.argv[2]
    d = Dis(ilm)
    gp = find_gp(d)
    code, calls, jt, data = analyze(d)
    # function starts = call targets in code; ifcall targets are inline helpers
    ifct = set()
    for a in code:
        r = d.insn(a)
        if r['mn'] in ('ifcall9', 'ifcall'):
            ifct.add(r['tgt'])
    labels = {}
    for t in sorted(calls):
        if t in code:
            labels[t] = ('ifc_%x' if (t in ifct) else 'f_%x') % t
    brt = set()
    for a in code:
        ft, br, cl, ind = flow(d.insn(a))
        brt.update(x for x in br if x is not None)
    for a, ents in jt.items():
        brt.update(ents)
    rodata = d.itb + 2048 if d.itb is not None else d.n
    lines = []
    a = 0
    n_code = n_fill = 0
    ex9n = ifc = 0
    ct = ConstTrack(gp)
    while a < d.n - 1:
        if d.itb is not None and a == d.itb:
            lines.append('\n; ---- EX9 instruction table (ITB) at 0x%x, 512 entries ----' % a)
            for i, (mn, ops, t, w) in enumerate(d.itbd):
                lines.append('%6x:\t%08x    \titb[%3d] %s %s' % (a + 4 * i, w, i, mn, ops))
            a += 2048
            continue
        if a >= rodata:
            lines.append('\n; ---- rodata (LE words) ----')
            for o in range(a, d.n, 16):
                ws = [int.from_bytes(ilm[x:x + 4], 'little') for x in range(o, min(o + 16, d.n - 3), 4)]
                lines.append('%6x:\t.word %s' % (o, ' '.join('0x%08x' % w for w in ws)))
            break
        if a in data:
            sz, esz = data[a]
            vals = [int.from_bytes(ilm[a + esz * i:a + esz * i + esz], 'little') for i in range(sz // esz)]
            lines.append('%6x:\t.jtab%d %s\t; targets %s' % (a, esz * 8, ' '.join('%d' % v for v in vals),
                                                         ' '.join('0x%x' % (a + v) for v in vals)))
            a += sz
            continue
        if 0x4 <= a < 0x124:
            # vector table: 4-byte slots
            r = d.insn(a)
            lines.append(fmt_ins(a, r, labels) + '\t; vector %d' % ((a - 4) // 4 + 1))
            a += 4
            continue
        if 0x124 <= a < 0x250 and a not in code:
            w = int.from_bytes(ilm[a:a + 4], 'little')
            lines.append('%6x:\t.word 0x%08x' % (a, w) + ('\t<%s>' % labels[w] if w in labels else ''))
            a += 4
            continue
        r = d.insn(a)
        if r is None:
            break
        tag = ''
        if a in labels:
            lines.append('\n%s:' % labels[a])
            ct.reset()
        elif a in brt:
            ct.reset(keep_callee=False)
        mn, ops = eff(r)
        note = ct.step(mn, ops)
        if a in code:
            n_code += 1
        else:
            n_fill += 1
            tag = ' [lin]'
        lines.append(fmt_ins(a, r, labels, (note + tag).strip()))
        if r['mn'] == 'ex9.it':
            ex9n += 1
        if r['mn'].startswith('if'):
            ifc += 1
        a += r['len']
    unk = sum(1 for l in lines if '*unknown*' in l)
    brk = sum(1 for l in lines if '\tbreak16' in l)
    hdr = ['; %s  ITB=0x%x gp=0x%x  code(recursive) insns=%d  linear-fill insns=%d  functions=%d  jumptables=%d'
           % (os.path.basename(sys.argv[1]), d.itb or 0, gp, n_code, n_fill, len(labels), len(jt)),
           '; *unknown* in code area=%d  break16=%d  ex9.it=%d  ifcall/ifret=%d  rodata from 0x%x' % (unk, brk, ex9n, ifc, rodata)]
    open(outp, 'w').write('\n'.join(hdr + lines) + '\n')
    print('\n'.join(hdr))
    json.dump(dict(itb=d.itb, gp=gp, code=sorted(code), calls=sorted(calls), labels={str(k): v for k, v in labels.items()},
                   jt={str(k): v for k, v in jt.items()}, data={str(k): v for k, v in data.items()}),
              open(outp + '.json', 'w'))


if __name__ == '__main__':
    main()
