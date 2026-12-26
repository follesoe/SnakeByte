/**
 * An Intel 8086, as far as a real-mode DOS program needs one: every documented instruction, no hardware
 * interrupts and no 8087. Clock counts are Intel's published ones; machine.js corrects them to real chips.
 *
 * Speed matters more than elegance here. step() is one flat switch without allocations, and flags are kept
 * as separate small integers, so that the JavaScript engine can keep everything in registers.
 */

export const AX = 0,
  CX = 1,
  DX = 2,
  BX = 3,
  SP = 4,
  BP = 5,
  SI = 6,
  DI = 7;
export const ES = 0,
  CS = 1,
  SS = 2,
  DS = 3;

export class CPU {
  constructor(mem) {
    this.mem = mem; // Uint8Array, 1 MB
    this.regs = new Uint16Array(8);
    this.segs = new Uint16Array(4);
    this.ip = 0;
    this.cf = this.af = this.zf = this.sf = this.of = this.df = this.iflag = this.tf = 0;
    this.parityByte = 0; // last result byte, for parity
    this.cycles = 0;
    this.onInt = null; // (n) => true when handled outside the machine
    this.override = -1; // segment override
    this.address = 0;
    this.offset = 0;
    this.mod = 0;
    this.rm = 0;
    this.reg = 0;
  }
  // memory
  readByte(a) {
    return this.mem[a & 0xfffff];
  }
  readWord(a) {
    return this.mem[a & 0xfffff] | (this.mem[(a + 1) & 0xfffff] << 8);
  }
  writeByte(a, v) {
    this.mem[a & 0xfffff] = v;
  }
  writeWord(a, v) {
    this.mem[a & 0xfffff] = v;
    this.mem[(a + 1) & 0xfffff] = v >> 8;
  }
  linear(seg, off) {
    return (this.segs[seg] << 4) + (off & 0xffff);
  }
  fetchByte() {
    const v = this.mem[((this.segs[CS] << 4) + this.ip) & 0xfffff];
    this.ip = (this.ip + 1) & 0xffff;
    return v;
  }
  fetchWord() {
    const l = this.fetchByte();
    return l | (this.fetchByte() << 8);
  }
  fetchSigned() {
    return (this.fetchByte() << 24) >> 24;
  }
  push(v) {
    this.regs[SP] -= 2;
    this.writeWord(this.linear(SS, this.regs[SP]), v);
  }
  pop() {
    const v = this.readWord(this.linear(SS, this.regs[SP]));
    this.regs[SP] += 2;
    return v;
  }
  // byte registers: al cl dl bl ah ch dh bh
  getReg8(i) {
    return i < 4 ? this.regs[i] & 255 : this.regs[i - 4] >> 8;
  }
  setReg8(i, v) {
    if (i < 4) this.regs[i] = (this.regs[i] & 0xff00) | (v & 255);
    else this.regs[i - 4] = (this.regs[i - 4] & 255) | ((v & 255) << 8);
  }
  // mod r/m
  decodeModRM() {
    const b = this.fetchByte(),
      r = this.regs;
    this.mod = b >> 6;
    this.reg = (b >> 3) & 7;
    this.rm = b & 7;
    if (this.mod === 3) return;
    let o,
      seg = DS,
      c;
    switch (this.rm) {
      case 0:
        o = r[BX] + r[SI];
        c = 7;
        break;
      case 1:
        o = r[BX] + r[DI];
        c = 8;
        break;
      case 2:
        o = r[BP] + r[SI];
        seg = SS;
        c = 8;
        break;
      case 3:
        o = r[BP] + r[DI];
        seg = SS;
        c = 7;
        break;
      case 4:
        o = r[SI];
        c = 5;
        break;
      case 5:
        o = r[DI];
        c = 5;
        break;
      case 6:
        if (this.mod === 0) {
          o = this.fetchWord();
          c = 6;
        } else {
          o = r[BP];
          seg = SS;
          c = 5;
        }
        break;
      default:
        o = r[BX];
        c = 5;
    }
    if (this.mod === 1) {
      o += this.fetchSigned();
      c += 4;
    } else if (this.mod === 2) {
      o += this.fetchWord();
      c += 4;
    }
    if (this.override >= 0) {
      seg = this.override;
      c += 2;
    }
    this.offset = o & 0xffff;
    this.address = (this.segs[seg] << 4) + this.offset;
    this.cycles += c;
  }
  getRM(w) {
    return this.mod === 3
      ? w
        ? this.regs[this.rm]
        : this.getReg8(this.rm)
      : w
        ? this.readWord(this.address)
        : this.readByte(this.address);
  }
  setRM(w, v) {
    if (this.mod === 3) {
      if (w) this.regs[this.rm] = v;
      else this.setReg8(this.rm, v);
    } else if (w) this.writeWord(this.address, v);
    else this.writeByte(this.address, v);
  }
  getReg(w) {
    return w ? this.regs[this.reg] : this.getReg8(this.reg);
  }
  setReg(w, v) {
    if (w) this.regs[this.reg] = v;
    else this.setReg8(this.reg, v);
  }
  // flags
  setSZP(v, w) {
    this.zf = v === 0 ? 1 : 0;
    this.sf = (v >> (w ? 15 : 7)) & 1;
    this.parityByte = v & 255;
  }
  parity() {
    let p = this.parityByte;
    p ^= p >> 4;
    p ^= p >> 2;
    p ^= p >> 1;
    return (p & 1) ^ 1;
  }
  getFlags() {
    return (
      this.cf |
      2 |
      (this.parity() << 2) |
      (this.af << 4) |
      (this.zf << 6) |
      (this.sf << 7) |
      (this.tf << 8) |
      (this.iflag << 9) |
      (this.df << 10) |
      (this.of << 11) |
      0xf000
    );
  }
  setFlags(f) {
    this.cf = f & 1;
    this.parityByte = f & 4 ? 0 : 1;
    this.af = (f >> 4) & 1;
    this.zf = (f >> 6) & 1;
    this.sf = (f >> 7) & 1;
    this.tf = (f >> 8) & 1;
    this.iflag = (f >> 9) & 1;
    this.df = (f >> 10) & 1;
    this.of = (f >> 11) & 1;
  }
  add(a, b, c, w) {
    const mask = w ? 0xffff : 0xff,
      r = a + b + c,
      v = r & mask;
    this.cf = r > mask ? 1 : 0;
    this.af = ((a ^ b ^ v) >> 4) & 1;
    this.of = (((a ^ v) & (b ^ v)) >> (w ? 15 : 7)) & 1;
    this.setSZP(v, w);
    return v;
  }
  sub(a, b, c, w) {
    const v = (a - b - c) & (w ? 0xffff : 0xff);
    this.cf = a < b + c ? 1 : 0;
    this.af = ((a ^ b ^ v) >> 4) & 1;
    this.of = (((a ^ b) & (a ^ v)) >> (w ? 15 : 7)) & 1;
    this.setSZP(v, w);
    return v;
  }
  logic(v, w) {
    this.cf = this.of = this.af = 0;
    this.setSZP(v, w);
    return v;
  }
  alu(op, a, b, w) {
    switch (op) {
      case 0:
        return this.add(a, b, 0, w);
      case 1:
        return this.logic(a | b, w);
      case 2:
        return this.add(a, b, this.cf, w);
      case 3:
        return this.sub(a, b, this.cf, w);
      case 4:
        return this.logic(a & b, w);
      case 6:
        return this.logic(a ^ b, w);
      default:
        return this.sub(a, b, 0, w); // sub, cmp
    }
  }
  shift(op, v, n, w) {
    const bits = w ? 16 : 8,
      mask = w ? 0xffff : 0xff,
      top = bits - 1;
    for (; n > 0; n--) {
      const hi = (v >> top) & 1,
        lo = v & 1;
      let c;
      switch (op) {
        case 0:
          v = ((v << 1) | hi) & mask;
          this.cf = hi;
          this.of = (v >> top) ^ hi;
          break;
        case 1:
          v = (v >> 1) | (lo << top);
          this.cf = lo;
          this.of = ((v >> top) ^ (v >> (top - 1))) & 1;
          break;
        case 2:
          c = this.cf;
          v = ((v << 1) | c) & mask;
          this.cf = hi;
          this.of = (v >> top) ^ hi;
          break;
        case 3:
          c = this.cf;
          v = (v >> 1) | (c << top);
          this.cf = lo;
          this.of = ((v >> top) ^ (v >> (top - 1))) & 1;
          break;
        case 5:
          v >>= 1;
          this.cf = lo;
          this.of = hi;
          this.setSZP(v, w);
          break;
        case 7:
          v = (v >> 1) | (hi << top);
          this.cf = lo;
          this.of = 0;
          this.setSZP(v, w);
          break;
        default:
          v = (v << 1) & mask;
          this.cf = hi;
          this.of = (v >> top) ^ hi;
          this.setSZP(v, w);
      }
    }
    return v;
  }
  condition(c) {
    let t;
    switch (c >> 1) {
      case 0:
        t = this.of;
        break;
      case 1:
        t = this.cf;
        break;
      case 2:
        t = this.zf;
        break;
      case 3:
        t = this.cf | this.zf;
        break;
      case 4:
        t = this.sf;
        break;
      case 5:
        t = this.parity();
        break;
      case 6:
        t = this.sf ^ this.of;
        break;
      default:
        t = this.zf | (this.sf ^ this.of);
    }
    return (t ^ (c & 1)) !== 0;
  }
  interrupt(n) {
    this.cycles += 51;
    if (this.onInt && this.onInt(n)) return;
    this.push(this.getFlags());
    this.push(this.segs[CS]);
    this.push(this.ip);
    this.iflag = this.tf = 0;
    this.ip = this.readWord(n * 4);
    this.segs[CS] = this.readWord(n * 4 + 2);
  }
  string(op, rep) {
    const w = op & 1,
      d = (this.df ? -1 : 1) * (w ? 2 : 1),
      r = this.regs,
      kind = op & 0xfe;
    const src = this.override >= 0 ? this.override : DS,
      cmp = kind === 0xa6 || kind === 0xae;
    const cost = { 0xa4: 17, 0xa6: 22, 0xaa: 10, 0xac: 13, 0xae: 15 }[kind];
    if (rep) this.cycles += 9;
    for (;;) {
      if (rep) {
        if (r[CX] === 0) break;
        r[CX]--;
      }
      this.cycles += cost;
      const S = this.linear(src, r[SI]),
        D = this.linear(ES, r[DI]);
      switch (kind) {
        case 0xa4:
          if (w) this.writeWord(D, this.readWord(S));
          else this.writeByte(D, this.readByte(S));
          r[SI] += d;
          r[DI] += d;
          break;
        case 0xa6:
          this.sub(w ? this.readWord(S) : this.readByte(S), w ? this.readWord(D) : this.readByte(D), 0, w);
          r[SI] += d;
          r[DI] += d;
          break;
        case 0xaa:
          if (w) this.writeWord(D, r[AX]);
          else this.writeByte(D, r[AX]);
          r[DI] += d;
          break;
        case 0xac:
          if (w) r[AX] = this.readWord(S);
          else this.setReg8(0, this.readByte(S));
          r[SI] += d;
          break;
        case 0xae:
          this.sub(w ? r[AX] : r[AX] & 255, w ? this.readWord(D) : this.readByte(D), 0, w);
          r[DI] += d;
      }
      if (!rep || (cmp && this.zf !== (rep === 0xf3 ? 1 : 0))) break;
    }
  }
  step() {
    this.override = -1;
    let rep = 0,
      op = this.fetchByte();
    for (;;) {
      if ((op & 0xe7) === 0x26) {
        this.override = (op >> 3) & 3;
        this.cycles += 2;
      } else if (op === 0xf2 || op === 0xf3) {
        rep = op;
        this.cycles += 2;
      } else if (op === 0xf0) this.cycles += 2;
      else break;
      op = this.fetchByte();
    }
    const r = this.regs,
      s = this.segs,
      w = op & 1;
    let a, b, v;
    if (op < 0x40) {
      const k = op >> 3,
        lo = op & 7;
      if (lo < 4) {
        this.decodeModRM();
        const mem = this.mod !== 3;
        if (lo < 2) {
          v = this.alu(k, this.getRM(w), this.getReg(w), w);
          if (k !== 7) {
            this.setRM(w, v);
            this.cycles += mem ? 16 : 3;
          } else this.cycles += mem ? 9 : 3;
        } else {
          v = this.alu(k, this.getReg(w), this.getRM(w), w);
          if (k !== 7) this.setReg(w, v);
          this.cycles += mem ? 9 : 3;
        }
        return;
      }
      if (lo < 6) {
        this.cycles += 4;
        if (w) {
          v = this.alu(k, r[AX], this.fetchWord(), 1);
          if (k !== 7) r[AX] = v;
        } else {
          v = this.alu(k, r[AX] & 255, this.fetchByte(), 0);
          if (k !== 7) this.setReg8(0, v);
        }
        return;
      }
      if (op < 0x20) {
        if (lo === 6) {
          this.push(s[k]);
          this.cycles += 10;
        } else {
          s[k] = this.pop();
          this.cycles += 8;
        }
        return;
      }
      this.adjust(op);
      return;
    }
    if (op < 0x48) {
      const c = this.cf;
      r[op & 7] = this.add(r[op & 7], 1, 0, 1);
      this.cf = c;
      this.cycles += 2;
      return;
    }
    if (op < 0x50) {
      const c = this.cf;
      r[op & 7] = this.sub(r[op & 7], 1, 0, 1);
      this.cf = c;
      this.cycles += 2;
      return;
    }
    if (op < 0x58) {
      if (op === 0x54) this.push((r[SP] - 2) & 0xffff);
      else this.push(r[op & 7]);
      this.cycles += 11;
      return;
    }
    if (op < 0x60) {
      v = this.pop();
      r[op & 7] = v;
      this.cycles += 8;
      return;
    }
    if (op < 0x80) {
      // conditional jumps (60-6f are aliases on the 8086)
      a = this.fetchSigned();
      if (this.condition(op & 15)) {
        this.ip = (this.ip + a) & 0xffff;
        this.cycles += 16;
      } else this.cycles += 4;
      return;
    }
    if (op >= 0xb0 && op < 0xc0) {
      if (op < 0xb8) this.setReg8(op & 7, this.fetchByte());
      else r[op & 7] = this.fetchWord();
      this.cycles += 4;
      return;
    }
    if (op >= 0x91 && op < 0x98) {
      v = r[AX];
      r[AX] = r[op & 7];
      r[op & 7] = v;
      this.cycles += 3;
      return;
    }
    switch (op) {
      case 0x80:
      case 0x81:
      case 0x82:
      case 0x83:
        this.decodeModRM();
        a = this.getRM(w);
        b = op === 0x81 ? this.fetchWord() : op === 0x83 ? this.fetchSigned() & 0xffff : this.fetchByte();
        v = this.alu(this.reg, a, b, w);
        if (this.reg !== 7) {
          this.setRM(w, v);
          this.cycles += this.mod === 3 ? 4 : 17;
        } else this.cycles += this.mod === 3 ? 4 : 10;
        return;
      case 0x84:
      case 0x85:
        this.decodeModRM();
        this.logic(this.getRM(w) & this.getReg(w), w);
        this.cycles += this.mod === 3 ? 3 : 9;
        return;
      case 0x86:
      case 0x87:
        this.decodeModRM();
        a = this.getRM(w);
        this.setRM(w, this.getReg(w));
        this.setReg(w, a);
        this.cycles += this.mod === 3 ? 4 : 17;
        return;
      case 0x88:
      case 0x89:
        this.decodeModRM();
        this.setRM(w, this.getReg(w));
        this.cycles += this.mod === 3 ? 2 : 9;
        return;
      case 0x8a:
      case 0x8b:
        this.decodeModRM();
        this.setReg(w, this.getRM(w));
        this.cycles += this.mod === 3 ? 2 : 8;
        return;
      case 0x8c:
        this.decodeModRM();
        this.setRM(1, s[this.reg & 3]);
        this.cycles += this.mod === 3 ? 2 : 9;
        return;
      case 0x8d:
        this.decodeModRM();
        r[this.reg] = this.offset;
        this.cycles += 2;
        return;
      case 0x8e:
        this.decodeModRM();
        s[this.reg & 3] = this.getRM(1);
        this.cycles += this.mod === 3 ? 2 : 8;
        return;
      case 0x8f:
        this.decodeModRM();
        this.setRM(1, this.pop());
        this.cycles += 17;
        return;
      case 0x90:
        this.cycles += 3;
        return;
      case 0x98:
        r[AX] = (r[AX] << 24) >> 24;
        this.cycles += 2;
        return;
      case 0x99:
        r[DX] = r[AX] & 0x8000 ? 0xffff : 0;
        this.cycles += 5;
        return;
      case 0x9a:
        a = this.fetchWord();
        b = this.fetchWord();
        this.push(s[CS]);
        this.push(this.ip);
        this.ip = a;
        s[CS] = b;
        this.cycles += 28;
        return;
      case 0x9b:
        this.cycles += 3;
        return;
      case 0x9c:
        this.push(this.getFlags());
        this.cycles += 10;
        return;
      case 0x9d:
        this.setFlags(this.pop());
        this.cycles += 8;
        return;
      case 0x9e:
        v = r[AX] >> 8;
        this.setFlags((this.getFlags() & 0xff00) | v);
        this.cycles += 4;
        return;
      case 0x9f:
        this.setReg8(4, this.getFlags());
        this.cycles += 4;
        return;
      case 0xa0:
      case 0xa1:
      case 0xa2:
      case 0xa3:
        a = (s[this.override >= 0 ? this.override : DS] << 4) + this.fetchWord();
        this.cycles += 10;
        if (op === 0xa0) this.setReg8(0, this.readByte(a));
        else if (op === 0xa1) r[AX] = this.readWord(a);
        else if (op === 0xa2) this.writeByte(a, r[AX]);
        else this.writeWord(a, r[AX]);
        return;
      case 0xa4:
      case 0xa5:
      case 0xa6:
      case 0xa7:
      case 0xaa:
      case 0xab:
      case 0xac:
      case 0xad:
      case 0xae:
      case 0xaf:
        this.string(op, rep);
        return;
      case 0xa8:
        this.logic(r[AX] & this.fetchByte(), 0);
        this.cycles += 4;
        return;
      case 0xa9:
        this.logic(r[AX] & this.fetchWord(), 1);
        this.cycles += 4;
        return;
      case 0xc0:
      case 0xc2:
        a = this.fetchWord();
        this.ip = this.pop();
        r[SP] += a;
        this.cycles += 12;
        return;
      case 0xc1:
      case 0xc3:
        this.ip = this.pop();
        this.cycles += 8;
        return;
      case 0xc4:
      case 0xc5:
        this.decodeModRM();
        r[this.reg] = this.readWord(this.address);
        s[op === 0xc4 ? ES : DS] = this.readWord(this.address + 2);
        this.cycles += 16;
        return;
      case 0xc6:
        this.decodeModRM();
        this.setRM(0, this.fetchByte());
        this.cycles += this.mod === 3 ? 4 : 10;
        return;
      case 0xc7:
        this.decodeModRM();
        this.setRM(1, this.fetchWord());
        this.cycles += this.mod === 3 ? 4 : 10;
        return;
      case 0xc8:
      case 0xca:
        a = this.fetchWord();
        this.ip = this.pop();
        s[CS] = this.pop();
        r[SP] += a;
        this.cycles += 17;
        return;
      case 0xc9:
      case 0xcb:
        this.ip = this.pop();
        s[CS] = this.pop();
        this.cycles += 18;
        return;
      case 0xcc:
        this.interrupt(3);
        return;
      case 0xcd:
        this.interrupt(this.fetchByte());
        return;
      case 0xce:
        if (this.of) this.interrupt(4);
        else this.cycles += 4;
        return;
      case 0xcf:
        this.ip = this.pop();
        s[CS] = this.pop();
        this.setFlags(this.pop());
        this.cycles += 24;
        return;
      case 0xd0:
      case 0xd1:
      case 0xd2:
      case 0xd3: {
        this.decodeModRM();
        const n = op & 2 ? r[CX] & 255 : 1;
        this.setRM(w, this.shift(this.reg, this.getRM(w), n, w));
        this.cycles += (this.mod === 3 ? 2 : 15) + (op & 2 ? 6 + 4 * n : 0);
        return;
      }
      case 0xd4:
        a = this.fetchByte();
        if (!a) {
          this.interrupt(0);
          return;
        }
        v = r[AX] & 255;
        r[AX] = (((v / a) | 0) << 8) | (v % a);
        this.setSZP(r[AX] & 255, 0);
        this.cycles += 83;
        return;
      case 0xd5:
        a = this.fetchByte();
        v = ((r[AX] >> 8) * a + (r[AX] & 255)) & 255;
        r[AX] = v;
        this.setSZP(v, 0);
        this.cycles += 60;
        return;
      case 0xd7:
        this.setReg8(0, this.readByte(this.linear(this.override >= 0 ? this.override : DS, r[BX] + (r[AX] & 255))));
        this.cycles += 11;
        return;
      case 0xe0:
      case 0xe1:
      case 0xe2:
        a = this.fetchSigned();
        r[CX]--;
        if (r[CX] && (op === 0xe2 || this.zf === (op & 1))) {
          this.ip = (this.ip + a) & 0xffff;
          this.cycles += 17;
        } else this.cycles += 5;
        return;
      case 0xe3:
        a = this.fetchSigned();
        if (!r[CX]) {
          this.ip = (this.ip + a) & 0xffff;
          this.cycles += 18;
        } else this.cycles += 6;
        return;
      case 0xe4:
      case 0xe5:
        this.fetchByte();
        if (w) r[AX] = 0;
        else this.setReg8(0, 0);
        this.cycles += 10;
        return;
      case 0xe6:
      case 0xe7:
        this.fetchByte();
        this.cycles += 10;
        return;
      case 0xe8:
        a = this.fetchWord();
        this.push(this.ip);
        this.ip = (this.ip + a) & 0xffff;
        this.cycles += 19;
        return;
      case 0xe9:
        a = this.fetchWord();
        this.ip = (this.ip + a) & 0xffff;
        this.cycles += 15;
        return;
      case 0xea:
        a = this.fetchWord();
        s[CS] = this.fetchWord();
        this.ip = a;
        this.cycles += 15;
        return;
      case 0xeb:
        a = this.fetchSigned();
        this.ip = (this.ip + a) & 0xffff;
        this.cycles += 15;
        return;
      case 0xec:
      case 0xed:
        if (w) r[AX] = 0;
        else this.setReg8(0, 0);
        this.cycles += 8;
        return;
      case 0xee:
      case 0xef:
        this.cycles += 8;
        return;
      case 0xf4:
        this.cycles += 2;
        return;
      case 0xf5:
        this.cf ^= 1;
        this.cycles += 2;
        return;
      case 0xf6:
      case 0xf7:
        this.unaryGroup(w);
        return;
      case 0xf8:
        this.cf = 0;
        this.cycles += 2;
        return;
      case 0xf9:
        this.cf = 1;
        this.cycles += 2;
        return;
      case 0xfa:
        this.iflag = 0;
        this.cycles += 2;
        return;
      case 0xfb:
        this.iflag = 1;
        this.cycles += 2;
        return;
      case 0xfc:
        this.df = 0;
        this.cycles += 2;
        return;
      case 0xfd:
        this.df = 1;
        this.cycles += 2;
        return;
      case 0xfe:
      case 0xff:
        this.jumpGroup(w);
        return;
      default:
        if (op >= 0xd8 && op < 0xe0) {
          this.decodeModRM();
          this.cycles += 8;
          return;
        } // 8087 escape: no coprocessor fitted
        throw new Error('Unhandled opcode ' + op.toString(16));
    }
  }
  unaryGroup(w) {
    const r = this.regs;
    this.decodeModRM();
    const v = this.getRM(w),
      mem = this.mod === 3 ? 0 : 6,
      bits = w ? 16 : 8;
    switch (this.reg) {
      case 0:
      case 1:
        this.logic(v & (w ? this.fetchWord() : this.fetchByte()), w);
        this.cycles += mem ? 11 : 5;
        return;
      case 2:
        this.setRM(w, ~v & (w ? 0xffff : 0xff));
        this.cycles += mem ? 16 : 3;
        return;
      case 3:
        this.setRM(w, this.sub(0, v, 0, w));
        this.cycles += mem ? 16 : 3;
        return;
      case 4:
      case 5: {
        const sg = this.reg === 5;
        let p;
        if (w) {
          p = sg ? ((r[AX] << 16) >> 16) * ((v << 16) >> 16) : r[AX] * v;
          r[AX] = p;
          r[DX] = Math.floor(p / 65536);
          this.cf = this.of = sg ? (p < -32768 || p > 32767 ? 1 : 0) : r[DX] ? 1 : 0;
          this.setSZP(r[AX], 1);
        } else {
          p = sg ? ((r[AX] << 24) >> 24) * ((v << 24) >> 24) : (r[AX] & 255) * v;
          r[AX] = p;
          this.cf = this.of = sg ? (p < -128 || p > 127 ? 1 : 0) : p > 255 ? 1 : 0;
          this.setSZP(r[AX] & 255, 0);
        }
        this.cycles += (sg ? (w ? 141 : 89) : w ? 125 : 73) + mem;
        return;
      }
      default: {
        const sg = this.reg === 7;
        this.cycles += (sg ? (w ? 174 : 106) : w ? 153 : 85) + mem;
        let n = w ? r[DX] * 65536 + r[AX] : r[AX],
          d = v;
        if (sg) {
          if (w) {
            n |= 0;
            d = (d << 16) >> 16;
          } else {
            n = (n << 16) >> 16;
            d = (d << 24) >> 24;
          }
        }
        if (!d) {
          this.interrupt(0);
          return;
        }
        const q = Math.trunc(n / d),
          m = n - q * d,
          lim = 2 ** bits;
        if (sg ? q > lim / 2 - 1 || q < -lim / 2 : q >= lim) {
          this.interrupt(0);
          return;
        }
        if (w) {
          r[AX] = q;
          r[DX] = m;
        } else r[AX] = ((m & 255) << 8) | (q & 255);
      }
    }
  }
  jumpGroup(w) {
    this.decodeModRM();
    const mem = this.mod !== 3;
    let v = this.getRM(w),
      c;
    switch (this.reg) {
      case 0:
        c = this.cf;
        this.setRM(w, this.add(v, 1, 0, w));
        this.cf = c;
        this.cycles += mem ? 15 : 3;
        return;
      case 1:
        c = this.cf;
        this.setRM(w, this.sub(v, 1, 0, w));
        this.cf = c;
        this.cycles += mem ? 15 : 3;
        return;
      case 2:
        this.push(this.ip);
        this.ip = v;
        this.cycles += mem ? 21 : 16;
        return;
      case 3:
        this.push(this.segs[CS]);
        this.push(this.ip);
        this.ip = v;
        this.segs[CS] = this.readWord(this.address + 2);
        this.cycles += 37;
        return;
      case 4:
        this.ip = v;
        this.cycles += mem ? 18 : 11;
        return;
      case 5:
        this.ip = v;
        this.segs[CS] = this.readWord(this.address + 2);
        this.cycles += 24;
        return;
      default:
        this.push(v);
        this.cycles += mem ? 16 : 11;
    }
  }
  adjust(op) {
    // DAA DAS AAA AAS
    const r = this.regs;
    let al = r[AX] & 255;
    const old = al,
      oc = this.cf;
    this.cycles += 4;
    if (op === 0x27 || op === 0x2f) {
      const sg = op === 0x27 ? 1 : -1;
      this.cf = 0;
      if ((al & 15) > 9 || this.af) {
        al += 6 * sg;
        this.cf = oc | (al < 0 || al > 255 ? 1 : 0);
        al &= 255;
        this.af = 1;
      } else this.af = 0;
      if (old > 0x99 || oc) {
        al = (al + 0x60 * sg) & 255;
        this.cf = 1;
      }
      this.setReg8(0, al);
      this.setSZP(al, 0);
      return;
    }
    const sg = op === 0x37 ? 1 : -1;
    if ((al & 15) > 9 || this.af) {
      al = al + 6 * sg;
      this.setReg8(4, (r[AX] >> 8) + sg);
      this.af = this.cf = 1;
    } else this.af = this.cf = 0;
    this.setReg8(0, al & 15);
  }
}
