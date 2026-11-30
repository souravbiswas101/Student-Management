const zlib = require('node:zlib');

/**
 * Small PDF text reader (no dependencies). It understands the PDFs that
 * Word, Excel, Google Docs, LibreOffice and most "Save as PDF" tools make:
 * compressed streams, object streams, ToUnicode fonts and glyph widths.
 *
 * Returns text lines in reading order. Text that sits far apart on a line
 * (table columns) is separated by a tab, so tables keep their columns.
 * Scanned PDFs (pictures of text) have no text inside and give no lines.
 */

// ---------------- Lexer ----------------

const WS = new Set([0, 9, 10, 12, 13, 32]);
const DELIM = new Set('()<>[]{}/%'.split('').map((c) => c.charCodeAt(0)));

class Lexer {
  constructor(s, pos = 0) {
    this.s = s;
    this.pos = pos;
  }

  skip() {
    const s = this.s;
    for (;;) {
      while (this.pos < s.length && WS.has(s.charCodeAt(this.pos))) this.pos++;
      if (s[this.pos] === '%') {
        while (this.pos < s.length && s[this.pos] !== '\n' && s[this.pos] !== '\r') this.pos++;
      } else return;
    }
  }

  /** Next token, or null at the end. */
  next() {
    this.skip();
    const s = this.s;
    if (this.pos >= s.length) return null;
    const c = s[this.pos];

    if (c === '(') return { str: this.literal() };
    if (c === '<') {
      if (s[this.pos + 1] === '<') { this.pos += 2; return { op: '<<' }; }
      const end = s.indexOf('>', this.pos);
      const hex = s.slice(this.pos + 1, end < 0 ? s.length : end).replace(/[^0-9a-fA-F]/g, '');
      this.pos = end < 0 ? s.length : end + 1;
      let out = '';
      for (let i = 0; i < hex.length; i += 2) out += String.fromCharCode(parseInt((hex.slice(i, i + 2) + '0').slice(0, 2), 16));
      return { str: out, hex: true };
    }
    if (c === '>' && s[this.pos + 1] === '>') { this.pos += 2; return { op: '>>' }; }
    if (c === '[' || c === ']' || c === '{' || c === '}') { this.pos++; return { op: c }; }
    if (c === '/') {
      this.pos++;
      const start = this.pos;
      while (this.pos < s.length && !WS.has(s.charCodeAt(this.pos)) && !DELIM.has(s.charCodeAt(this.pos))) this.pos++;
      return { name: s.slice(start, this.pos).replace(/#([0-9a-fA-F]{2})/g, (_, h) => String.fromCharCode(parseInt(h, 16))) };
    }
    const start = this.pos;
    while (this.pos < s.length && !WS.has(s.charCodeAt(this.pos)) && !DELIM.has(s.charCodeAt(this.pos))) this.pos++;
    if (this.pos === start) { this.pos++; return { op: c }; }
    const word = s.slice(start, this.pos);
    if (/^[+-]?(\d+\.?\d*|\.\d+)$/.test(word)) return Number(word);
    return { op: word };
  }

  literal() {
    const s = this.s;
    let depth = 0;
    let out = '';
    this.pos++; // (
    while (this.pos < s.length) {
      const c = s[this.pos++];
      if (c === '\\') {
        const n = s[this.pos++];
        if (n === 'n') out += '\n';
        else if (n === 'r') out += '\r';
        else if (n === 't') out += '\t';
        else if (n === 'b') out += '\b';
        else if (n === 'f') out += '\f';
        else if (n === '\r') { if (s[this.pos] === '\n') this.pos++; }
        else if (n === '\n') { /* line continuation */ }
        else if (n >= '0' && n <= '7') {
          let oct = n;
          while (oct.length < 3 && s[this.pos] >= '0' && s[this.pos] <= '7') oct += s[this.pos++];
          out += String.fromCharCode(parseInt(oct, 8) & 0xff);
        } else out += n;
      } else if (c === '(') { depth++; out += c; }
      else if (c === ')') { if (depth === 0) break; depth--; out += c; }
      else out += c;
    }
    return out;
  }
}

/** Parses one value (dict, array, ref, number, name, string) from the lexer. */
function parseValue(lx, first = lx.next()) {
  const t = first;
  if (t == null) return null;
  if (typeof t === 'number') {
    // "12 0 R" is a reference.
    const save = lx.pos;
    const t2 = lx.next();
    if (typeof t2 === 'number') {
      const t3 = lx.next();
      if (t3 && t3.op === 'R') return { ref: t };
    }
    lx.pos = save;
    return t;
  }
  if (t.op === '<<') {
    const dict = {};
    for (;;) {
      const k = lx.next();
      if (k == null || k.op === '>>') break;
      if (k.name != null) dict[k.name] = parseValue(lx);
    }
    return dict;
  }
  if (t.op === '[') {
    const arr = [];
    for (;;) {
      const v = lx.next();
      if (v == null || v.op === ']') break;
      arr.push(parseValue(lx, v));
    }
    return arr;
  }
  return t; // name, string, true/false/null
}

// ---------------- Objects & streams ----------------

function decodeStream(dict, raw) {
  let data = raw;
  let filters = dict.Filter;
  if (!filters) return data;
  if (!Array.isArray(filters)) filters = [filters];
  for (const f of filters) {
    const name = f && f.name;
    if (name === 'FlateDecode' || name === 'Fl') {
      try {
        data = zlib.inflateSync(data, { finishFlush: zlib.constants.Z_SYNC_FLUSH });
      } catch {
        data = zlib.inflateRawSync(data.subarray(2), { finishFlush: zlib.constants.Z_SYNC_FLUSH });
      }
      const parms = Array.isArray(dict.DecodeParms) ? dict.DecodeParms[0] : dict.DecodeParms;
      if (parms && parms.Predictor >= 10) data = unPng(data, parms.Columns ?? 1);
    } else if (name === 'ASCIIHexDecode' || name === 'AHx') {
      data = Buffer.from(data.toString('latin1').replace(/[^0-9a-fA-F]/g, ''), 'hex');
    } else {
      throw new Error(`unsupported PDF filter ${name}`);
    }
  }
  return data;
}

/** PNG "Up"/"Sub"… predictors used by xref streams. */
function unPng(data, columns) {
  const rowLen = columns + 1;
  const out = Buffer.alloc(Math.floor(data.length / rowLen) * columns);
  const prev = Buffer.alloc(columns);
  for (let r = 0; r * rowLen < data.length; r++) {
    const type = data[r * rowLen];
    const row = Buffer.from(data.subarray(r * rowLen + 1, r * rowLen + rowLen));
    for (let i = 0; i < row.length; i++) {
      const left = i > 0 ? row[i - 1] : 0;
      if (type === 1) row[i] = (row[i] + left) & 0xff;
      else if (type === 2) row[i] = (row[i] + prev[i]) & 0xff;
      else if (type === 3) row[i] = (row[i] + ((left + prev[i]) >> 1)) & 0xff;
      else if (type === 4) {
        const up = prev[i];
        const ul = i > 0 ? prev[i - 1] : 0;
        const p = left + up - ul;
        const pa = Math.abs(p - left);
        const pb = Math.abs(p - up);
        const pc = Math.abs(p - ul);
        row[i] = (row[i] + (pa <= pb && pa <= pc ? left : pb <= pc ? up : ul)) & 0xff;
      }
    }
    row.copy(prev);
    row.copy(out, r * columns);
  }
  return out;
}

class PdfDoc {
  constructor(buf) {
    this.buf = buf;
    this.s = buf.toString('latin1');
    this.objects = new Map(); // num → { value, stream? }
    this.trailer = {};
    this.scan();
  }

  scan() {
    const s = this.s;
    const re = /(\d+)\s+(\d+)\s+obj\b/g;
    let m;
    while ((m = re.exec(s))) {
      const num = Number(m[1]);
      const lx = new Lexer(s, re.lastIndex);
      let value;
      try {
        value = parseValue(lx);
      } catch {
        continue;
      }
      const entry = { value };
      const save = lx.pos;
      const kw = lx.next();
      if (kw && kw.op === 'stream' && value && typeof value === 'object') {
        let start = lx.pos;
        if (s[start] === '\r') start++;
        if (s[start] === '\n') start++;
        let end = typeof value.Length === 'number' ? start + value.Length : -1;
        if (end < 0 || s.slice(end, end + 30).indexOf('endstream') < 0) {
          end = s.indexOf('endstream', start);
          if (end < 0) end = s.length;
          while (end > start && (s[end - 1] === '\n' || s[end - 1] === '\r')) end--;
        }
        entry.raw = this.buf.subarray(start, end);
        re.lastIndex = end;
      } else {
        lx.pos = save;
      }
      this.objects.set(num, entry);
    }

    // Compressed object streams (PDF 1.5+).
    for (const [, entry] of [...this.objects]) {
      const v = entry.value;
      if (!v || !v.Type || v.Type.name !== 'ObjStm' || !entry.raw) continue;
      let data;
      try {
        data = decodeStream(v, entry.raw).toString('latin1');
      } catch {
        continue;
      }
      const head = new Lexer(data);
      const pairs = [];
      for (let i = 0; i < v.N; i++) pairs.push([head.next(), head.next()]);
      for (const [num, off] of pairs) {
        if (this.objects.has(num)) continue;
        try {
          this.objects.set(num, { value: parseValue(new Lexer(data, v.First + off)) });
        } catch {
          /* skip broken object */
        }
      }
    }

    // Trailer: classic "trailer << >>" or the xref stream's dict.
    const t = s.lastIndexOf('trailer');
    if (t >= 0) this.trailer = parseValue(new Lexer(s, t + 7)) ?? {};
    if (!this.trailer.Root) {
      for (const [, e] of this.objects) {
        if (e.value && e.value.Type && e.value.Type.name === 'XRef' && e.value.Root) this.trailer = e.value;
      }
    }
  }

  get(v) {
    let guard = 0;
    while (v && v.ref != null && guard++ < 20) v = this.objects.get(v.ref)?.value;
    return v;
  }

  streamOf(v) {
    if (v && v.ref != null) {
      const e = this.objects.get(v.ref);
      if (!e || !e.raw) return null;
      return decodeStream(e.value, e.raw);
    }
    return null;
  }

  pages() {
    let root = this.get(this.trailer.Root);
    if (!root) {
      for (const [, e] of this.objects) if (e.value?.Type?.name === 'Catalog') root = e.value;
    }
    const out = [];
    const walk = (node, inherited, depth) => {
      node = this.get(node);
      if (!node || depth > 50) return;
      const res = node.Resources ?? inherited;
      if (node.Kids) for (const k of node.Kids) walk(k, res, depth + 1);
      else out.push({ page: node, resources: this.get(res) ?? {} });
    };
    if (root) walk(root.Pages, null, 0);
    return out;
  }
}

// ---------------- Fonts ----------------

const GLYPHS = {
  space: ' ', period: '.', comma: ',', hyphen: '-', minus: '-', colon: ':', semicolon: ';',
  parenleft: '(', parenright: ')', slash: '/', ampersand: '&', at: '@', underscore: '_',
  quoteright: "'", quoteleft: "'", quotedbl: '"', quotesingle: "'", bullet: '•', endash: '–',
  emdash: '—', zero: '0', one: '1', two: '2', three: '3', four: '4', five: '5', six: '6',
  seven: '7', eight: '8', nine: '9', plus: '+', equal: '=', percent: '%', numbersign: '#',
  bracketleft: '[', bracketright: ']', question: '?', exclam: '!', fi: 'fi', fl: 'fl',
};

const glyphToText = (g) => {
  if (GLYPHS[g]) return GLYPHS[g];
  if (/^[A-Za-z]$/.test(g)) return g;
  const u = g.match(/^uni([0-9A-F]{4})/);
  if (u) return String.fromCharCode(parseInt(u[1], 16));
  return null;
};

function utf16be(bin) {
  let out = '';
  for (let i = 0; i + 1 < bin.length; i += 2) out += String.fromCharCode((bin.charCodeAt(i) << 8) | bin.charCodeAt(i + 1));
  return out;
}

const hexToBin = (h) => {
  let out = '';
  for (let i = 0; i < h.length; i += 2) out += String.fromCharCode(parseInt(h.slice(i, i + 2), 16));
  return out;
};

function parseCMap(text) {
  const map = new Map();
  let bytes = 0;
  for (const m of text.matchAll(/begincodespacerange([\s\S]*?)endcodespacerange/g)) {
    const h = m[1].match(/<([0-9a-fA-F]+)>/);
    if (h) bytes = Math.max(bytes, h[1].length / 2);
  }
  for (const m of text.matchAll(/beginbfchar([\s\S]*?)endbfchar/g)) {
    for (const p of m[1].matchAll(/<([0-9a-fA-F]+)>\s*<([0-9a-fA-F]*)>/g)) {
      map.set(parseInt(p[1], 16), utf16be(hexToBin(p[2])));
      bytes = bytes || p[1].length / 2;
    }
  }
  for (const m of text.matchAll(/beginbfrange([\s\S]*?)endbfrange/g)) {
    for (const p of m[1].matchAll(/<([0-9a-fA-F]+)>\s*<([0-9a-fA-F]+)>\s*(<[0-9a-fA-F]*>|\[[^\]]*\])/g)) {
      const lo = parseInt(p[1], 16);
      const hi = parseInt(p[2], 16);
      bytes = bytes || p[1].length / 2;
      if (p[3].startsWith('[')) {
        const items = [...p[3].matchAll(/<([0-9a-fA-F]*)>/g)];
        items.forEach((it, i) => map.set(lo + i, utf16be(hexToBin(it[1]))));
      } else {
        const base = hexToBin(p[3].slice(1, -1));
        for (let c = lo; c <= hi && c - lo < 65536; c++) {
          // Increase the last character for each code in the range.
          const last = base.length >= 2 ? (base.charCodeAt(base.length - 2) << 8) | base.charCodeAt(base.length - 1) : 0;
          const head = utf16be(base.slice(0, -2));
          map.set(c, head + String.fromCharCode(last + (c - lo)));
        }
      }
    }
  }
  return { map, bytes };
}

function loadFont(doc, ref) {
  const f = doc.get(ref) ?? {};
  const type0 = f.Subtype?.name === 'Type0';
  const font = { bytes: type0 ? 2 : 1, uni: null, enc: null, width: () => 500 };

  try {
    const cm = doc.streamOf(f.ToUnicode);
    if (cm) {
      const { map, bytes } = parseCMap(cm.toString('latin1'));
      font.uni = map;
      if (type0 && bytes) font.bytes = bytes;
    }
  } catch {
    /* no unicode map */
  }

  if (type0) {
    const desc = doc.get((doc.get(f.DescendantFonts) ?? [])[0]) ?? {};
    const dw = desc.DW ?? 1000;
    const widths = new Map();
    const w = doc.get(desc.W) ?? [];
    for (let i = 0; i < w.length;) {
      const c = doc.get(w[i]);
      const next = doc.get(w[i + 1]);
      if (Array.isArray(next)) {
        next.forEach((x, j) => widths.set(c + j, doc.get(x)));
        i += 2;
      } else {
        const ww = doc.get(w[i + 2]);
        for (let k = c; k <= next && k - c < 65536; k++) widths.set(k, ww);
        i += 3;
      }
    }
    font.width = (code) => widths.get(code) ?? dw;
  } else {
    const first = f.FirstChar ?? 0;
    const widths = doc.get(f.Widths) ?? [];
    const missing = doc.get(doc.get(f.FontDescriptor)?.MissingWidth) ?? 500;
    font.width = (code) => doc.get(widths[code - first]) ?? missing;
    const enc = doc.get(f.Encoding);
    if (enc && enc.Differences) {
      font.enc = new Map();
      let code = 0;
      for (const d of enc.Differences) {
        if (typeof d === 'number') code = d;
        else if (d && d.name != null) font.enc.set(code++, glyphToText(d.name));
      }
    }
  }
  return font;
}

function decodeText(font, bin) {
  const out = [];
  for (let i = 0; i < bin.length; i += font.bytes) {
    let code = 0;
    for (let b = 0; b < font.bytes; b++) code = (code << 8) | (bin.charCodeAt(i + b) || 0);
    let ch = font.uni?.get(code);
    if (ch == null && font.enc?.has(code)) ch = font.enc.get(code);
    if (ch == null) ch = font.bytes === 1 ? String.fromCharCode(code) : '';
    out.push({ code, ch });
  }
  return out;
}

// ---------------- Content streams ----------------

const mul = (a, b) => [
  a[0] * b[0] + a[1] * b[2], a[0] * b[1] + a[1] * b[3],
  a[2] * b[0] + a[3] * b[2], a[2] * b[1] + a[3] * b[3],
  a[4] * b[0] + a[5] * b[2] + b[4], a[4] * b[1] + a[5] * b[3] + b[5],
];

function runContent(doc, content, resources, ctm0, items, depth = 0) {
  if (depth > 5) return;
  const fontCache = new Map();
  const fonts = doc.get(resources.Font) ?? {};
  const xobjects = doc.get(resources.XObject) ?? {};
  const lx = new Lexer(content);
  const stack = [];
  const gstack = [];
  let ctm = ctm0;
  let tm = [1, 0, 0, 1, 0, 0];
  let tlm = tm;
  let font = { bytes: 1, uni: null, enc: null, width: () => 500 };
  let size = 12;
  let tc = 0;
  let tw = 0;
  let th = 1;
  let tl = 0;
  let rise = 0;

  const show = (bin) => {
    const glyphs = decodeText(font, bin);
    const m = mul([size * th, 0, 0, size, 0, rise], mul(tm, ctm));
    const x = m[4];
    const y = m[5];
    let text = '';
    let adv = 0;
    for (const g of glyphs) {
      text += g.ch;
      adv += (font.width(g.code) / 1000) * size + tc + (font.bytes === 1 && g.code === 32 ? tw : 0);
    }
    adv *= th;
    tm = mul([1, 0, 0, 1, adv, 0], tm);
    const scale = Math.hypot(ctm[0], ctm[1]) || 1;
    const fontPx = Math.abs(size * (Math.hypot(tm[2], tm[3]) || 1) * scale);
    if (text.trim() !== '') items.push({ x, y, end: x + adv * scale * (Math.hypot(tm[0], tm[1]) || 1), text, size: fontPx || 10 });
    else if (items.length) {
      // A shown space still moves the pen; remember it as a gap marker.
      items.push({ x, y, end: x + adv * scale, text: ' ', size: fontPx || 10 });
    }
  };

  for (;;) {
    const t = lx.next();
    if (t == null) break;
    if (typeof t === 'number' || t.str != null || t.name != null) { stack.push(t); continue; }
    if (t.op === '[' || t.op === '<<') { stack.push(parseValue(lx, t)); continue; }
    const op = t.op;
    const n = (i) => (typeof stack[i] === 'number' ? stack[i] : 0);
    switch (op) {
      case 'q': gstack.push(ctm); break;
      case 'Q': ctm = gstack.pop() ?? ctm; break;
      case 'cm': if (stack.length >= 6) ctm = mul(stack.slice(-6).map((v) => (typeof v === 'number' ? v : 0)), ctm); break;
      case 'BT': tm = [1, 0, 0, 1, 0, 0]; tlm = tm; break;
      case 'Tf': {
        const name = stack[stack.length - 2]?.name;
        size = n(stack.length - 1);
        if (name != null) {
          if (!fontCache.has(name)) fontCache.set(name, loadFont(doc, fonts[name]));
          font = fontCache.get(name);
        }
        break;
      }
      case 'Tc': tc = n(stack.length - 1); break;
      case 'Tw': tw = n(stack.length - 1); break;
      case 'Tz': th = n(stack.length - 1) / 100; break;
      case 'TL': tl = n(stack.length - 1); break;
      case 'Ts': rise = n(stack.length - 1); break;
      case 'Td': tlm = mul([1, 0, 0, 1, n(stack.length - 2), n(stack.length - 1)], tlm); tm = tlm; break;
      case 'TD': tl = -n(stack.length - 1); tlm = mul([1, 0, 0, 1, n(stack.length - 2), n(stack.length - 1)], tlm); tm = tlm; break;
      case 'Tm': if (stack.length >= 6) { tlm = stack.slice(-6).map((v) => (typeof v === 'number' ? v : 0)); tm = tlm; } break;
      case 'T*': tlm = mul([1, 0, 0, 1, 0, -tl], tlm); tm = tlm; break;
      case 'Tj': if (stack.length && stack[stack.length - 1].str != null) show(stack[stack.length - 1].str); break;
      case "'":
        tlm = mul([1, 0, 0, 1, 0, -tl], tlm); tm = tlm;
        if (stack.length && stack[stack.length - 1].str != null) show(stack[stack.length - 1].str);
        break;
      case '"':
        tw = n(stack.length - 3); tc = n(stack.length - 2);
        tlm = mul([1, 0, 0, 1, 0, -tl], tlm); tm = tlm;
        if (stack.length && stack[stack.length - 1].str != null) show(stack[stack.length - 1].str);
        break;
      case 'TJ': {
        const arr = stack[stack.length - 1];
        if (Array.isArray(arr)) {
          for (const el of arr) {
            if (typeof el === 'number') tm = mul([1, 0, 0, 1, (-el / 1000) * size * th, 0], tm);
            else if (el && el.str != null) show(el.str);
          }
        }
        break;
      }
      case 'Do': {
        const name = stack[stack.length - 1]?.name;
        const ref = name != null ? xobjects[name] : null;
        const xo = doc.get(ref);
        if (xo && xo.Subtype?.name === 'Form') {
          try {
            const data = doc.streamOf(ref);
            const m = Array.isArray(xo.Matrix) ? xo.Matrix : [1, 0, 0, 1, 0, 0];
            if (data) runContent(doc, data.toString('latin1'), doc.get(xo.Resources) ?? resources, mul(m, ctm), items, depth + 1);
          } catch {
            /* skip unreadable form */
          }
        }
        break;
      }
      case 'BI': {
        // Inline image: skip to EI.
        const end = lx.s.indexOf('EI', lx.pos);
        lx.pos = end < 0 ? lx.s.length : end + 2;
        break;
      }
      default: break;
    }
    stack.length = 0;
  }
}

/** Groups positioned text into lines; big gaps become tabs. */
function toLines(items) {
  const real = items.filter((i) => i.text.trim() !== '');
  if (real.length === 0) return [];
  const sorted = [...real].sort((a, b) => b.y - a.y || a.x - b.x);
  const rows = [];
  for (const it of sorted) {
    const row = rows[rows.length - 1];
    if (row && Math.abs(row.y - it.y) <= Math.max(2, Math.min(row.size, it.size) * 0.45)) row.items.push(it);
    else rows.push({ y: it.y, size: it.size, items: [it] });
  }
  return rows.map((row) => {
    row.items.sort((a, b) => a.x - b.x);
    let line = '';
    let prevEnd = null;
    for (const it of row.items) {
      if (prevEnd != null) {
        const gap = it.x - prevEnd;
        if (gap > it.size * 1.6) line += '\t';
        else if (gap > it.size * 0.18 && !line.endsWith(' ') && !it.text.startsWith(' ')) line += ' ';
      }
      line += it.text;
      prevEnd = Math.max(prevEnd ?? -Infinity, it.end);
    }
    return line.replace(/[ ]+\t/g, '\t').replace(/\t[ ]+/g, '\t').replace(/ {2,}/g, ' ').trim();
  });
}

function readPdf(buf) {
  if (buf.toString('latin1', 0, 1024).indexOf('%PDF') < 0) throw new Error('not a PDF file');
  const doc = new PdfDoc(buf);
  if (doc.trailer.Encrypt) throw new Error('This PDF is password-protected. Remove the password and try again.');
  const lines = [];
  for (const { page, resources } of doc.pages()) {
    const parts = Array.isArray(doc.get(page.Contents)) ? doc.get(page.Contents) : [page.Contents];
    let content = '';
    for (const p of parts) {
      try {
        const data = doc.streamOf(p);
        if (data) content += `${data.toString('latin1')}\n`;
      } catch {
        /* skip unreadable part */
      }
    }
    const items = [];
    runContent(doc, content, resources, [1, 0, 0, 1, 0, 0], items);
    lines.push(...toLines(items), '');
  }
  return lines;
}

module.exports = { readPdf };
