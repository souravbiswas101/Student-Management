const { readZip } = require('./zip');

const decodeXml = (s) =>
  s
    .replace(/&lt;/g, '<')
    .replace(/&gt;/g, '>')
    .replace(/&quot;/g, '"')
    .replace(/&apos;/g, "'")
    .replace(/&#x([0-9a-f]+);/gi, (_, h) => String.fromCodePoint(parseInt(h, 16)))
    .replace(/&#(\d+);/g, (_, d) => String.fromCodePoint(Number(d)))
    .replace(/&amp;/g, '&');

/** All text inside <t …>…</t> (or <w:t>) tags of an XML fragment. */
const textOf = (xml, tag = 't') => {
  const re = new RegExp(`<${tag}(?:\\s[^>]*)?>([\\s\\S]*?)</${tag}>`, 'g');
  let out = '';
  for (const m of xml.matchAll(re)) out += decodeXml(m[1]);
  return out;
};

const colIndex = (ref) => {
  let n = 0;
  for (const ch of ref.replace(/\d+$/, '')) n = n * 26 + (ch.charCodeAt(0) - 64);
  return n - 1;
};

/** Excel .xlsx → rows of cell strings (first sheet that has data). */
function readXlsx(buf) {
  const zip = readZip(buf);
  const read = (name) => (zip.has(name) ? zip.get(name)().toString('utf8') : null);

  const shared = [];
  const sst = read('xl/sharedStrings.xml');
  if (sst) for (const m of sst.matchAll(/<si>([\s\S]*?)<\/si>/g)) shared.push(textOf(m[1]));

  // Sheet order comes from workbook.xml + its relationships.
  const sheets = [];
  const wb = read('xl/workbook.xml') ?? '';
  const rels = read('xl/_rels/workbook.xml.rels') ?? '';
  for (const m of wb.matchAll(/<sheet\b[^>]*r:id="([^"]+)"/g)) {
    const rel = rels.match(new RegExp(`<Relationship\\b[^>]*Id="${m[1]}"[^>]*Target="([^"]+)"`))
      ?? rels.match(new RegExp(`<Relationship\\b[^>]*Target="([^"]+)"[^>]*Id="${m[1]}"`));
    if (rel) sheets.push(`xl/${rel[1].replace(/^\/?xl\//, '')}`);
  }
  if (sheets.length === 0) sheets.push(...[...zip.keys()].filter((k) => /^xl\/worksheets\/.*\.xml$/.test(k)).sort());

  for (const sheet of sheets) {
    const xml = read(sheet);
    if (!xml) continue;
    const rows = [];
    for (const rm of xml.matchAll(/<row\b[^>]*>([\s\S]*?)<\/row>/g)) {
      const row = [];
      for (const cm of rm[1].matchAll(/<c\b([^>]*?)(?:\/>|>([\s\S]*?)<\/c>)/g)) {
        const attrs = cm[1];
        const body = cm[2] ?? '';
        const ref = attrs.match(/\br="([A-Z]+\d+)"/)?.[1];
        const type = attrs.match(/\bt="(\w+)"/)?.[1];
        const v = body.match(/<v>([\s\S]*?)<\/v>/)?.[1];
        let value = '';
        if (type === 's' && v != null) value = shared[Number(v)] ?? '';
        else if (type === 'inlineStr') value = textOf(body);
        else if (v != null) value = decodeXml(v);
        const idx = ref ? colIndex(ref) : row.length;
        while (row.length < idx) row.push('');
        row[idx] = value.trim();
      }
      if (row.some((c) => c !== '')) rows.push(row);
    }
    if (rows.length) return rows;
  }
  return [];
}

/**
 * Word .docx → text lines. Each table row becomes one line with cells
 * joined by a tab, so tables keep their columns.
 */
function readDocx(buf) {
  const zip = readZip(buf);
  if (!zip.has('word/document.xml')) throw new Error('not a Word file');
  const xml = zip.get('word/document.xml')().toString('utf8');
  const body = xml.match(/<w:body>([\s\S]*)<\/w:body>/)?.[1] ?? xml;
  const lines = [];
  // Top-level tables and paragraphs, in document order.
  for (const m of body.matchAll(/<w:tbl\b[\s\S]*?<\/w:tbl>|<w:p\b[\s\S]*?<\/w:p>/g)) {
    const part = m[0];
    if (part.startsWith('<w:tbl')) {
      for (const tr of part.matchAll(/<w:tr\b[\s\S]*?<\/w:tr>/g)) {
        const cells = [...tr[0].matchAll(/<w:tc\b[^>]*>([\s\S]*?)<\/w:tc>/g)].map((tc) =>
          [...tc[1].matchAll(/<w:p\b[\s\S]*?<\/w:p>/g)].map((p) => textOf(p[0], 'w:t')).join(' ').trim(),
        );
        if (cells.some(Boolean)) lines.push(cells.join('\t'));
      }
    } else {
      const text = textOf(part.replace(/<w:tab\/>/g, '<w:t>\t</w:t>'), 'w:t');
      lines.push(text);
    }
  }
  return lines;
}

module.exports = { readXlsx, readDocx };
