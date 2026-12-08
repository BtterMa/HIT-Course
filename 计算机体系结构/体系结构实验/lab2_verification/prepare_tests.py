"""Extract the published programs and generate independent ISA reference traces."""
from pathlib import Path
import html
import re
import json
import hashlib

ROOT = Path(__file__).resolve().parent
DATA = ROOT / 'data'
MASK = 0xffffffff

def plain(s):
    return html.unescape(re.sub('<[^>]+>', '', s)).strip()

def sx(n, width):
    return n - (1 << width) if n & (1 << (width - 1)) else n

def signed(n):
    return sx(n & MASK, 32)

def simulate(program, memory):
    regs, pc, writes, stores = [0] * 32, 0, [], []
    for step in range(200000):
        ins = program[pc // 4]
        op, op4 = ins >> 26, (ins >> 22) & 15
        rd, rj, rk = ins & 31, (ins >> 5) & 31, (ins >> 10) & 31
        a, b = regs[rj], regs[rk]
        imm = (ins >> 10) & 0xfff
        next_pc, result = pc + 4, None
        if op == 0 and op4 == 0:
            fn = (ins >> 15) & 0x7f
            if fn == 0x20: result = a + b
            elif fn == 0x22: result = a - b
            elif fn == 0x24: result = int(signed(a) < signed(b))
            elif fn == 0x25: result = int(a < b)
            elif fn == 0x28: result = ~(a | b)
            elif fn == 0x29: result = a & b
            elif fn == 0x2a: result = a | b
            elif fn == 0x2b: result = a ^ b
            elif fn == 0x38: result = a * b
            else: raise ValueError(f'Unknown R instruction {ins:08x}')
        elif op == 0 and op4 == 1:
            fn = (ins >> 15) & 0x7f
            sh = (ins >> 10) & 31
            if fn == 1: result = a << sh
            elif fn == 9: result = a >> sh
            elif fn == 17: result = signed(a) >> sh
            else: raise ValueError(f'Unknown shift {ins:08x}')
        elif op == 0 and op4 == 0xa: result = a + sx(imm, 12)
        elif op == 0 and op4 == 8: result = int(signed(a) < sx(imm, 12))
        elif op == 0 and op4 == 0xe: result = a | imm
        elif op == 5: result = ((ins >> 5) & 0xfffff) << 12
        elif op == 0xa and op4 in (2, 6):
            addr = (a + sx(imm, 12)) & MASK
            assert addr % 4 == 0 and addr < 2048
            if op4 == 2: result = memory[addr // 4]
            else:
                memory[addr // 4] = regs[rd]
                stores.append((addr, regs[rd]))
        elif op in (0x16, 0x17):
            taken = (a == regs[rd]) if op == 0x16 else (a != regs[rd])
            if taken: next_pc = pc + (sx((ins >> 10) & 0xffff, 16) << 2)
        elif op in (0x14, 0x15):
            off = ((ins & 0x3ff) << 16) | ((ins >> 10) & 0xffff)
            next_pc = pc + (sx(off, 26) << 2)
            if op == 0x15:
                rd, result = 1, pc + 4
            elif next_pc == pc:
                return writes, stores, pc, memory, regs
        elif op == 0x13:
            next_pc = (a + (sx((ins >> 10) & 0xffff, 16) << 2)) & MASK
            result = pc + 4
        else: raise ValueError(f'Unknown instruction pc={pc:08x} ins={ins:08x}')
        if result is not None and rd:
            regs[rd] = result & MASK
            writes.append((pc, rd, regs[rd]))
        pc = next_pc & MASK
    raise ValueError('Reference execution did not terminate')

def save_hex(name, values, width):
    (DATA / name).write_text(''.join(f'{v:0{width}x}\n' for v in values), encoding='ascii')

def emit_case(case, program, initial):
    trace, stores, end_pc, memory, regs = simulate(program, initial.copy())
    save_hex(f'inst{case}.hex', program + [0] * (256-len(program)), 8)
    save_hex(f'trace{case}.hex', [(p << 37) | (r << 32) | d for p,r,d in trace], 24)
    save_hex(f'stores{case}.hex', [(a << 32) | d for a,d in stores] or [0], 16)
    save_hex(f'final{case}.hex', memory, 8)
    return dict(case=case, instructions=len(program), writes=len(trace),
                stores=len(stores), end_pc=end_pc)

def main():
    source = (ROOT / 'source_lab2_2025.html').read_text(encoding='utf-8')
    programs = []
    for block in re.findall(r'<pre[^>]*>(.*?)</pre>', source, re.S):
        rows = re.findall(r'0x([0-9a-f]{4}):\s+([0-9a-f]{8})\s+', plain(block))
        if rows and rows[0][0] == '0000':
            assert [int(p,16) for p,_ in rows] == list(range(0, len(rows)*4, 4))
            programs.append([int(v,16) for _,v in rows])
    assert len(programs) == 4, len(programs)
    initial = []
    for row in re.findall(r'<tr[^>]*>(.*?)</tr>', source, re.S):
        cells = [plain(c) for c in re.findall(r'<t[dh][^>]*>(.*?)</t[dh]>', row, re.S)]
        if len(cells) == 5 and re.fullmatch('[0-1][0-9a-f]', cells[0]):
            initial.extend(int(c) & MASK for c in cells[1:])
    assert len(initial) == 128, len(initial)
    # Verify the local data source agrees with the current published table.
    local = ROOT.parent / 'fu_env/coa/lab2/lab2.srcs/sources_1/imports/hitcoa_at2025/cpu_data.coe'
    vals = re.findall(r'\b[0-9a-fA-F]{8}\b', local.read_text())
    assert [int(v,16) for v in vals[:128]] == initial
    initial += [0] * 384
    save_hex('data.hex', initial, 8)
    metadata = [emit_case(i, p, initial) for i,p in enumerate(programs)]
    for case in range(3):
        official = local.with_name(f'cpu_ans{case}.coe').read_text().split('=', 2)[-1]
        answers = [int(v,16) for v in re.findall(r'\b[0-9a-fA-F]{16}\b', official)]
        generated = [int(v,16) for v in (DATA/f'trace{case}.hex').read_text().split()]
        assert generated == answers, f'Course trace disagreement in case {case}'
    # Directed control/hazard regression: BNE and BEQ in both directions,
    # load->branch, wrong-path stores, BL/JIRL with a changing target.
    def addi(d,j,imm): return 0x02800000 | ((imm & 0xfff)<<10) | (j<<5) | d
    def cond(op,j,d,delta): return (op<<26) | (((delta//4)&0xffff)<<10) | (j<<5) | d
    def branch(op,delta):
        v=(delta//4)&0x3ffffff
        return (op<<26) | ((v&0xffff)<<10) | (v>>16)
    directed = [
        addi(2,0,0), addi(3,0,8), addi(2,2,1),
        cond(0x17,2,3,-4),  # loop back until r2==8
        0x28800004,        # ld.w r4,r0,0
        cond(0x17,4,0,8),  # immediately dependent branch, taken
        0x29800002,        # must never store to source memory
        cond(0x16,2,3,8),  # BEQ taken
        0x29801002,        # must never store
        cond(0x16,2,0,8),  # BEQ not taken
        addi(5,0,7),
        branch(0x15,12),   # BL -> subroutine
        addi(6,5,1),
        branch(0x14,16),   # skip subroutine
        addi(5,5,2),
        0x4c000020,        # jirl r0,r1,0 -> PC48
        0x29802002,        # must never store
        addi(7,0,80),
        0x4c0000e0,        # same JIRL later targets PC88
        0x29803002,        # must never store
        addi(7,7,8),
        branch(0x14,-12),
        addi(8,0,123),
        branch(0x14,0),
    ]
    metadata.append(emit_case(4, directed, initial))
    payload = dict(source='https://hit-coa.gitlab.io/hit-coa-la32r-lab/fu/labs/lab2_2025.html',
                   source_sha256=hashlib.sha256(source.encode()).hexdigest(), cases=metadata)
    (DATA/'metadata.json').write_text(json.dumps(payload,indent=2), encoding='utf-8')
    with (DATA/'cases.vh').open('w',encoding='ascii') as f:
        for c in metadata:
            f.write(f"{c['case']}: begin expected_writes={c['writes']}; expected_stores={c['stores']}; end_pc=32'h{c['end_pc']:08x}; end\n")
    print(json.dumps(metadata,indent=2))

if __name__ == '__main__': main()
