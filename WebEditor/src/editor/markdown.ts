import MarkdownIt from 'markdown-it';
import type { Node as PMNode, Mark } from '@tiptap/pm/model';

function escapeHtmlAttr(str: string): string {
  return str
    .replace(/&/g, '&amp;')
    .replace(/"/g, '&quot;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;');
}

function createMarkdownParser(): MarkdownIt {
  const md = new MarkdownIt({
    html: true,
    linkify: true,
    typographer: false,
    breaks: false,
  });

  // Block math rule: $$ ... $$
  md.block.ruler.before('fence', 'math_block', (state, startLine, endLine, silent) => {
    const startPos = state.bMarks[startLine] + state.tShift[startLine];
    const maxPos = state.eMarks[startLine];
    const firstLine = state.src.slice(startPos, maxPos).trim();

    if (!firstLine.startsWith('$$')) return false;

    // Single-line $$...$$
    if (firstLine.length > 4 && firstLine.endsWith('$$')) {
      if (silent) return true;
      const content = firstLine.slice(2, -2).trim();
      const token = state.push('math_block', 'div', 0);
      token.content = content;
      token.map = [startLine, startLine + 1];
      state.line = startLine + 1;
      return true;
    }

    if (firstLine !== '$$') return false;

    let nextLine = startLine + 1;
    let found = false;
    for (; nextLine < endLine; nextLine++) {
      const linePos = state.bMarks[nextLine] + state.tShift[nextLine];
      const lineMax = state.eMarks[nextLine];
      const lineText = state.src.slice(linePos, lineMax).trim();
      if (lineText === '$$') {
        found = true;
        break;
      }
    }

    if (!found) return false;
    if (silent) return true;

    const lines: string[] = [];
    for (let i = startLine + 1; i < nextLine; i++) {
      const lp = state.bMarks[i];
      const lm = state.eMarks[i];
      lines.push(state.src.slice(lp, lm));
    }

    const token = state.push('math_block', 'div', 0);
    token.content = lines.join('\n').trim();
    token.map = [startLine, nextLine + 1];
    state.line = nextLine + 1;
    return true;
  });

  md.renderer.rules.math_block = (tokens, idx) => {
    const latex = tokens[idx].content;
    return `<div data-type="math-block" data-latex="${escapeHtmlAttr(latex)}"></div>\n`;
  };

  // Inline math rule: $...$
  md.inline.ruler.after('escape', 'math_inline', (state, silent) => {
    const start = state.pos;
    if (state.src[start] !== '$') return false;
    // Do not match $$
    if (state.src[start + 1] === '$') return false;
    // Must not start with whitespace
    const nextChar = state.src[start + 1];
    if (!nextChar || /\s/.test(nextChar)) return false;

    let pos = start + 1;
    while (pos < state.posMax) {
      if (state.src[pos] === '\\') {
        pos += 2;
        continue;
      }
      if (state.src[pos] === '$') {
        // Must not be preceded by whitespace and not followed by digit
        const prevChar = state.src[pos - 1];
        const afterChar = state.src[pos + 1];
        if (!/\s/.test(prevChar) && (!afterChar || !/\d/.test(afterChar))) {
          const content = state.src.slice(start + 1, pos);
          if (content.length > 0 && !content.includes('\n')) {
            if (!silent) {
              const token = state.push('math_inline', 'span', 0);
              token.content = content;
            }
            state.pos = pos + 1;
            return true;
          }
        }
        return false;
      }
      pos++;
    }
    return false;
  });

  md.renderer.rules.math_inline = (tokens, idx) => {
    const latex = tokens[idx].content;
    return `<span data-type="math-inline" data-latex="${escapeHtmlAttr(latex)}"></span>`;
  };

  // Highlight ==text==
  md.inline.ruler.before('emphasis', 'mark_highlight', (state, silent) => {
    const start = state.pos;
    if (state.src.slice(start, start + 2) !== '==') return false;
    const end = state.src.indexOf('==', start + 2);
    if (end === -1 || end === start + 2) return false;
    const content = state.src.slice(start + 2, end);
    if (content.includes('\n')) return false;
    if (!silent) {
      const open = state.push('mark_open', 'mark', 1);
      open.markup = '==';
      const text = state.push('text', '', 0);
      text.content = content;
      const close = state.push('mark_close', 'mark', -1);
      close.markup = '==';
    }
    state.pos = end + 2;
    return true;
  });

  // Preserve table cell text-align as data-align attribute for TipTap
  const defaultThOpen = md.renderer.rules.th_open || ((tokens, idx, options, _env, self) => self.renderToken(tokens, idx, options));
  const defaultTdOpen = md.renderer.rules.td_open || ((tokens, idx, options, _env, self) => self.renderToken(tokens, idx, options));

  const patchCellAlign = (tokens: any[], idx: number) => {
    const style = tokens[idx].attrGet('style');
    if (style) {
      const m = style.match(/text-align:\s*(left|center|right)/i);
      if (m) {
        tokens[idx].attrSet('data-align', m[1].toLowerCase());
      }
    }
  };

  md.renderer.rules.th_open = (tokens, idx, options, env, self) => {
    patchCellAlign(tokens, idx);
    return defaultThOpen(tokens, idx, options, env, self);
  };
  md.renderer.rules.td_open = (tokens, idx, options, env, self) => {
    patchCellAlign(tokens, idx);
    return defaultTdOpen(tokens, idx, options, env, self);
  };

  // Transform GFM task lists into TipTap TaskList/TaskItem HTML
  md.core.ruler.after('inline', 'tiptap_task_lists', (state) => {
    const tokens = state.tokens;
    for (let i = 0; i < tokens.length; i++) {
      if (tokens[i].type === 'bullet_list_open') {
        // Check if any immediate list items start with [ ] or [x]
        let hasTask = false;
        let depth = 0;
        const itemIndices: { openIdx: number; checked: boolean; inlineIdx: number }[] = [];

        for (let j = i + 1; j < tokens.length; j++) {
          if (tokens[j].type === 'bullet_list_open' || tokens[j].type === 'ordered_list_open') {
            depth++;
          } else if (tokens[j].type === 'bullet_list_close' || tokens[j].type === 'ordered_list_close') {
            if (depth === 0) break;
            depth--;
          } else if (depth === 0 && tokens[j].type === 'list_item_open') {
            // Find first inline token inside this item
            const paraOpen = tokens[j + 1];
            const inlineTok = tokens[j + 2];
            if (paraOpen?.type === 'paragraph_open' && inlineTok?.type === 'inline') {
              const match = inlineTok.content.match(/^\[([ xX])\](?:\s+|$)/);
              if (match) {
                hasTask = true;
                itemIndices.push({
                  openIdx: j,
                  checked: match[1].toLowerCase() === 'x',
                  inlineIdx: j + 2,
                });
              }
            }
          }
        }

        if (hasTask) {
          tokens[i].attrSet('data-type', 'taskList');
          for (const item of itemIndices) {
            tokens[item.openIdx].attrSet('data-type', 'taskItem');
            tokens[item.openIdx].attrSet('data-checked', item.checked ? 'true' : 'false');
            const inlineTok = tokens[item.inlineIdx];
            inlineTok.content = inlineTok.content.replace(/^\[([ xX])\](?:\s+|$)/, '');
            if (inlineTok.children && inlineTok.children.length > 0) {
              const firstChild = inlineTok.children[0];
              if (firstChild.type === 'text') {
                firstChild.content = firstChild.content.replace(/^\[([ xX])\](?:\s+|$)/, '');
              }
            }
          }
        }
      }
    }
  });

  // Rewrite image src at render time so relative local paths never trigger stray fetches
  const defaultImage =
    md.renderer.rules.image ||
    ((tokens, idx, options, _env, self) => self.renderToken(tokens, idx, options));

  md.renderer.rules.image = (tokens, idx, options, env, self) => {
    const token = tokens[idx];
    const raw = token.attrGet('src') || '';
    token.attrSet('data-raw-src', raw);
    // markdown-it percent-encodes file names. Decode before encoding the
    // entire path as a single query value for the local image handler.
    let path = raw;
    if (!/^[a-z][a-z0-9+.-]*:/i.test(raw)) {
      try { path = decodeURIComponent(raw); } catch { /* Literal percent sign */ }
    }
    token.attrSet('src', resolveImageSrc(path));
    return defaultImage(tokens, idx, options, env, self);
  };

  return md;
}

const mdParser = createMarkdownParser();

export function resolveImageSrc(rawSrc: string): string {
  if (!rawSrc) return '';
  if (/^(https?:|data:|typeitdown-file:|typeitdown-app:|blob:)/i.test(rawSrc)) {
    return rawSrc;
  }
  return `typeitdown-file://local?path=${encodeURIComponent(rawSrc)}`;
}

export function imageMarkdown(alt: string, src: string, title?: string): string {
  const label = alt.replace(/[\\[\]]/g, '\\$&');
  const path = src.replace(/[\s()<>]/g, (ch) => ch === '(' ? '%28' : ch === ')' ? '%29' : encodeURIComponent(ch));
  const caption = title ? ` "${title.replace(/[\\"]/g, '\\$&')}"` : '';
  return `![${label}](${path}${caption})`;
}

export function markdownToHtml(markdown: string): string {
  const html = mdParser.render(markdown);
  // Use inert DOMParser so raw HTML <img> tags are rewritten without pre-fetching against typeitdown-app://
  const parsed = new DOMParser().parseFromString(html, 'text/html');
  // Markdown-it includes the line ending before a closing fence. The serializer
  // writes that separator itself, so remove exactly one on import.
  parsed.body.querySelectorAll('pre > code').forEach((code) => {
    code.textContent = (code.textContent || '').replace(/\n$/, '');
  });
  parsed.body.querySelectorAll('img').forEach((img) => {
    // TipTap images are block nodes. An enclosing paragraph otherwise turns
    // into an extra blank line before each standalone image on import.
    const parent = img.parentElement;
    if (parent?.tagName === 'P' && parent.childNodes.length === 1) parent.replaceWith(img);
    if (!img.hasAttribute('data-raw-src')) {
      const raw = img.getAttribute('src') || '';
      img.setAttribute('data-raw-src', raw);
      img.setAttribute('src', resolveImageSrc(raw));
    }
  });
  return parsed.body.innerHTML;
}

// ============================================================================
// ProseMirror Document -> Clean GFM Markdown Serializer + Position Mapper
// ============================================================================

export interface PosSegment {
  pmFrom: number;
  pmTo: number;
  mdFrom: number;
  mdTo: number;
}

export interface SerializedMarkdownWithMap {
  markdown: string;
  segments: PosSegment[];
}

// Escape literal syntax before wrapping the text in the user's actual marks.
// Keep the original offsets of added backslashes for exact caret mapping.
function escapeText(text: string, lineStart: boolean) {
  const escapes: number[] = [];
  const marker = lineStart ? /^( {0,3}\d{1,9})[.)](?=\s|$)|^ {0,3}(?:[-+](?=\s|$)|-{3,}|#{1,6}(?=\s|$)|>)/.exec(text) : null;
  const markerIndex = marker ? (marker[1]?.length ?? marker[0].search(/\S/)) : -1;
  const rendered = text.replace(/[\\`*_\[\]<$~]|&(?=#?\w+;)|=(?==)|[-+#>.)]/g, (ch, index) => {
    if ('-+#>.)'.includes(ch) && index !== markerIndex) return ch;
    escapes.push(index);
    return '\\' + ch;
  });
  return { rendered, escapes };
}

function serializeMarksWithOffset(text: string, marks: readonly Mark[], lineStart = false) {
  const codeMark = marks.find((m) => m.type.name === 'code');
  let prefix = '';
  let suffix = '';

  if (codeMark) {
    const backticks = text.match(/`+/g);
    const maxLen = backticks ? Math.max(...backticks.map((b) => b.length)) : 0;
    const fence = '`'.repeat(maxLen + 1);
    const pad = text.startsWith('`') || text.endsWith('`') ? ' ' : '';
    prefix = `${fence}${pad}`;
    suffix = `${pad}${fence}`;
  }

  const linkMark = marks.find((m) => m.type.name === 'link');
  const otherMarks = marks.filter((m) => m.type.name !== 'code' && m.type.name !== 'link');

  for (const mark of otherMarks) {
    switch (mark.type.name) {
      case 'bold':
        prefix = `**${prefix}`;
        suffix = `${suffix}**`;
        break;
      case 'italic':
        prefix = `*${prefix}`;
        suffix = `${suffix}*`;
        break;
      case 'strike':
        prefix = `~~${prefix}`;
        suffix = `${suffix}~~`;
        break;
      case 'highlight':
        prefix = `==${prefix}`;
        suffix = `${suffix}==`;
        break;
      case 'underline':
        prefix = `<u>${prefix}`;
        suffix = `${suffix}</u>`;
        break;
      case 'ribbonInk': {
        const ink = mark.attrs.color;
        if (ink === 'red' || ink === 'sepia') {
          prefix = `<span data-tw-ink="${ink}">${prefix}`;
          suffix = `${suffix}</span>`;
        }
        break;
      }
    }
  }

  if (linkMark) {
    const href = linkMark.attrs.href || '';
    prefix = `[${prefix}`;
    suffix = `${suffix}](${href})`;
  }

  const body = codeMark ? { rendered: text, escapes: [] } : escapeText(text, lineStart);
  return { rendered: prefix + body.rendered + suffix, prefixLen: prefix.length, escapes: body.escapes };
}

export function serializeProsemirrorWithMap(doc: PMNode): SerializedMarkdownWithMap {
  let out = '';
  const segments: PosSegment[] = [];

  const append = (s: string) => {
    out += s;
  };

  const emitInline = (node: PMNode, nodeContentStart: number) => {
    let offset = 0;
    let lineStart = true;
    node.forEach((child) => {
      const childPos = nodeContentStart + offset;
      if (child.isText) {
        const text = child.text || '';
        const { rendered, prefixLen, escapes } = serializeMarksWithOffset(text, child.marks, lineStart);
        const textMdStart = out.length + prefixLen;
        append(rendered);
        let start = 0;
        let added = 0;
        for (const index of escapes) {
          if (index > start) {
            segments.push({ pmFrom: childPos + start, pmTo: childPos + index,
              mdFrom: textMdStart + start + added, mdTo: textMdStart + index + added });
          }
          start = index;
          added++;
        }
        segments.push({
          pmFrom: childPos + start,
          pmTo: childPos + text.length,
          mdFrom: textMdStart + start + added,
          mdTo: textMdStart + text.length + added,
        });
      } else if (child.type.name === 'hardBreak') {
        const mdStart = out.length;
        append('  \n');
        segments.push({ pmFrom: childPos, pmTo: childPos + child.nodeSize, mdFrom: mdStart, mdTo: out.length });
      } else if (child.type.name === 'mathInline') {
        const mdStart = out.length;
        append(`$${child.attrs.latex || ''}$`);
        segments.push({ pmFrom: childPos, pmTo: childPos + child.nodeSize, mdFrom: mdStart, mdTo: out.length });
      } else if (child.type.name === 'image') {
        const mdStart = out.length;
        const { alt, rawSrc, src, title } = child.attrs;
        append(imageMarkdown(alt || '', rawSrc || src || '', title));
        segments.push({ pmFrom: childPos, pmTo: childPos + child.nodeSize, mdFrom: mdStart, mdTo: out.length });
      } else {
        emitInline(child, childPos + 1);
      }
      lineStart = child.type.name === 'hardBreak';
      offset += child.nodeSize;
    });

    // Empty paragraph / heading anchor so caret inside an empty block still maps accurately
    if (node.content.size === 0) {
      segments.push({
        pmFrom: nodeContentStart,
        pmTo: nodeContentStart,
        mdFrom: out.length,
        mdTo: out.length,
      });
    }
  };

  const emitTable = (node: PMNode, tablePos: number) => {
    // First pass: measure column widths using plain inline serialization
    const rows: {
      cells: { raw: string; pmContentStart: number; node: PMNode }[];
      aligns: (string | null)[];
    }[] = [];

    let rowOffset = 1;
    node.forEach((row) => {
      if (row.type.name === 'tableRow') {
        const cells: { raw: string; pmContentStart: number; node: PMNode }[] = [];
        const aligns: (string | null)[] = [];
        let cellOffset = 1;
        row.forEach((cell) => {
          const cellPos = tablePos + rowOffset + cellOffset;
          const parts: string[] = [];
          cell.forEach((child) => {
            parts.push(serializeInline(child).replace(/\|/g, '\\|').replace(/\n/g, '<br>'));
          });
          cells.push({
            raw: parts.join('<br>').trim(),
            pmContentStart: cellPos + 1,
            node: cell,
          });
          aligns.push(cell.attrs.textAlign || null);
          cellOffset += cell.nodeSize;
        });
        rows.push({ cells, aligns });
      }
      rowOffset += row.nodeSize;
    });

    if (rows.length === 0) return;

    const colCount = Math.max(...rows.map((r) => r.cells.length));
    const colWidths = Array.from({ length: colCount }, (_, colIdx) =>
      Math.max(3, ...rows.map((r) => (r.cells[colIdx]?.raw || '').length))
    );

    const emitRow = (rowCells: { raw: string; pmContentStart: number; node: PMNode }[]) => {
      append('| ');
      for (let idx = 0; idx < colCount; idx++) {
        if (idx > 0) append(' | ');
        const cellInfo = rowCells[idx];
        const val = cellInfo?.raw || '';
        const mdStart = out.length;
        append(val.padEnd(colWidths[idx], ' '));
        if (cellInfo) {
          const firstChild = cellInfo.node.firstChild;
          const innerStart = firstChild ? cellInfo.pmContentStart + 1 : cellInfo.pmContentStart;
          const innerEnd = firstChild ? innerStart + firstChild.content.size : cellInfo.pmContentStart;
          segments.push({
            pmFrom: innerStart,
            pmTo: innerEnd,
            mdFrom: mdStart,
            mdTo: mdStart + val.length,
          });
        }
      }
      append(' |');
    };

    emitRow(rows[0].cells);
    append('\n');

    const aligns = rows[0].aligns;
    const separator = Array.from({ length: colCount }, (_, idx) => {
      const align = aligns[idx];
      const width = colWidths[idx];
      if (align === 'center') return `:${'-'.repeat(Math.max(1, width - 2))}:`;
      if (align === 'right') return `${'-'.repeat(Math.max(1, width - 1))}:`;
      if (align === 'left') return `:${'-'.repeat(Math.max(1, width - 1))}`;
      return '-'.repeat(width);
    });
    append(`| ${separator.join(' | ')} |`);

    for (let i = 1; i < rows.length; i++) {
      append('\n');
      emitRow(rows[i].cells);
    }
  };

  // Nested blocks need the list or quote prefix on every physical line.
  // Translate the emitted offsets once, including those inside code blocks.
  const emitPrefixedBlock = (child: PMNode, pos: number, prefix: string) => {
    const start = out.length;
    const firstSegment = segments.length;
    emitBlock(child, pos);
    const lines = out.slice(start).split('\n');
    if (lines.length === 1) return;
    const prefixes = lines.map((line, i) => i === 0 ? '' : line ? prefix : prefix.trimEnd());
    out = out.slice(0, start) + lines.map((line, i) => prefixes[i] + line).join('\n');
    let boundary = start + lines[0].length;
    let line = 0;
    let added = 0;
    const shifted = (offset: number) => {
      while (offset > boundary && line + 1 < lines.length) {
        line++;
        boundary += 1 + lines[line].length;
        added += prefixes[line].length;
      }
      return offset + added;
    };
    for (let i = firstSegment; i < segments.length; ++i) {
      const segment = segments[i];
      segment.mdFrom = shifted(segment.mdFrom);
      segment.mdTo = shifted(segment.mdTo);
    }
  };

  const emitListItem = (item: PMNode, itemPos: number, prefix: string, indent: string) => {
    const continuationIndent = indent + ' '.repeat(prefix.length);
    let childOffset = 1;
    item.forEach((child, _o, idx) => {
      const childPos = itemPos + childOffset;
      if (idx > 0) append('\n');
      if (child.type.name === 'bulletList' || child.type.name === 'orderedList' || child.type.name === 'taskList') {
        emitBlock(child, childPos, continuationIndent);
      } else {
        append(idx === 0 ? `${indent}${prefix}` : continuationIndent);
        emitPrefixedBlock(child, childPos, continuationIndent);
      }
      childOffset += child.nodeSize;
    });
  };

  const emitBlock = (node: PMNode, pos: number, indent = '') => {
    switch (node.type.name) {
      case 'heading': {
        const level = node.attrs.level || 1;
        append(`${'#'.repeat(level)} `);
        emitInline(node, pos + 1);
        break;
      }
      case 'paragraph': {
        emitInline(node, pos + 1);
        break;
      }
      case 'blockquote': {
        let childOffset = 1;
        node.forEach((child, _o, idx) => {
          if (idx > 0) append('\n>\n');
          append('> ');
          emitPrefixedBlock(child, pos + childOffset, '> ');
          childOffset += child.nodeSize;
        });
        break;
      }
      case 'bulletList': {
        let itemOffset = 1;
        node.forEach((item, _o, idx) => {
          if (idx > 0) append('\n');
          emitListItem(item, pos + itemOffset, '- ', indent);
          itemOffset += item.nodeSize;
        });
        break;
      }
      case 'orderedList': {
        const start = node.attrs.start || 1;
        let itemOffset = 1;
        let index = start;
        node.forEach((item, _o, idx) => {
          if (idx > 0) append('\n');
          emitListItem(item, pos + itemOffset, `${index}. `, indent);
          itemOffset += item.nodeSize;
          index++;
        });
        break;
      }
      case 'taskList': {
        let itemOffset = 1;
        node.forEach((item, _o, idx) => {
          if (idx > 0) append('\n');
          const check = item.attrs.checked ? '[x]' : '[ ]';
          emitListItem(item, pos + itemOffset, `- ${check} `, indent);
          itemOffset += item.nodeSize;
        });
        break;
      }
      case 'codeBlock': {
        const lang = node.attrs.language || '';
        const text = node.textContent || '';
        const backticks = text.match(/`{3,}/g);
        const maxLen = backticks ? Math.max(...backticks.map((b) => b.length)) : 2;
        const fence = '`'.repeat(Math.max(3, maxLen + 1));
        append(`${fence}${lang}\n`);
        let codePos = pos + 1;
        text.split('\n').forEach((line, index) => {
          if (index) append('\n');
          const start = out.length;
          append(line);
          segments.push({ pmFrom: codePos, pmTo: codePos + line.length, mdFrom: start, mdTo: out.length });
          codePos += line.length + 1;
        });
        append(`\n${fence}`);
        break;
      }
      case 'mathBlock': {
        const latex = (node.attrs.latex || '').trim();
        const mdStart = out.length;
        append(`$$\n${latex}\n$$`);
        segments.push({
          pmFrom: pos,
          pmTo: pos + node.nodeSize,
          mdFrom: mdStart,
          mdTo: out.length,
        });
        break;
      }
      case 'horizontalRule': {
        const mdStart = out.length;
        append('---');
        segments.push({ pmFrom: pos, pmTo: pos + node.nodeSize, mdFrom: mdStart, mdTo: out.length });
        break;
      }
      case 'table': {
        emitTable(node, pos);
        break;
      }
      case 'image': {
        const mdStart = out.length;
        const { alt, rawSrc, src, title } = node.attrs;
        append(imageMarkdown(alt || '', rawSrc || src || '', title));
        segments.push({ pmFrom: pos, pmTo: pos + node.nodeSize, mdFrom: mdStart, mdTo: out.length });
        break;
      }
      default: {
        emitInline(node, pos + 1);
        break;
      }
    }
  };

  let blockOffset = 0;
  doc.forEach((child, _o, idx) => {
    if (idx > 0) append('\n\n');
    emitBlock(child, blockOffset, '');
    blockOffset += child.nodeSize;
  });

  const markdown = out.trimEnd() + '\n';
  for (const seg of segments) {
    seg.mdFrom = Math.min(seg.mdFrom, markdown.length);
    seg.mdTo = Math.min(seg.mdTo, markdown.length);
  }
  return { markdown, segments };
}

/** Maps a ProseMirror caret position to the exact character offset in serialized Markdown. */
export function mapPmPosToMarkdownOffset(doc: PMNode, pmPos: number): { markdown: string; mdOffset: number } {
  const { markdown, segments } = serializeProsemirrorWithMap(doc);
  if (segments.length === 0) return { markdown, mdOffset: 0 };

  // 1. Direct hit inside a segment
  for (const seg of segments) {
    if (pmPos >= seg.pmFrom && pmPos <= seg.pmTo) {
      const pmSpan = seg.pmTo - seg.pmFrom;
      const mdSpan = seg.mdTo - seg.mdFrom;
      if (pmSpan === 0) {
        return { markdown, mdOffset: Math.min(markdown.length, seg.mdFrom) };
      }
      const delta = pmPos - seg.pmFrom;
      const mapped = pmSpan === mdSpan ? seg.mdFrom + delta : seg.mdFrom + Math.round((delta / pmSpan) * mdSpan);
      return { markdown, mdOffset: Math.max(0, Math.min(markdown.length, mapped)) };
    }
  }

  // 2. Nearest preceding segment
  let best = segments[0];
  for (const seg of segments) {
    if (seg.pmFrom <= pmPos) {
      best = seg;
    } else {
      break;
    }
  }
  const offset = pmPos >= best.pmTo ? best.mdTo : best.mdFrom;
  return { markdown, mdOffset: Math.max(0, Math.min(markdown.length, offset)) };
}

/** Maps a Markdown character offset (from Source mode) back to the exact ProseMirror caret position. */
export function mapMarkdownOffsetToPmPos(doc: PMNode, sourceMarkdown: string, sourceOffset: number): number {
  const { markdown: canonicalMd, segments } = serializeProsemirrorWithMap(doc);
  if (segments.length === 0) return Math.min(1, doc.content.size);

  // Adjust sourceOffset if user's raw Markdown differed slightly in length from canonical serialization
  let targetMdOffset = sourceOffset;
  if (sourceMarkdown !== canonicalMd && sourceMarkdown.length > 0) {
    // Try matching the local line/snippet around the cursor in canonicalMd first
    const lineStart = sourceMarkdown.lastIndexOf('\n', Math.max(0, sourceOffset - 1)) + 1;
    let lineEnd = sourceMarkdown.indexOf('\n', sourceOffset);
    if (lineEnd === -1) lineEnd = sourceMarkdown.length;

    const beforeCursor = sourceMarkdown.slice(Math.max(lineStart, sourceOffset - 18), sourceOffset);
    const afterCursor = sourceMarkdown.slice(sourceOffset, Math.min(lineEnd, sourceOffset + 18));
    const combined = beforeCursor + afterCursor;

    let bestMatchOffset: number | null = null;
    if (combined.trim().length >= 3) {
      const ratioPos = Math.round((sourceOffset / sourceMarkdown.length) * canonicalMd.length);
      let searchFrom = 0;
      let bestDist = Infinity;
      while (true) {
        const found = canonicalMd.indexOf(combined, searchFrom);
        if (found === -1) break;
        const candidate = found + beforeCursor.length;
        const dist = Math.abs(candidate - ratioPos);
        if (dist < bestDist) {
          bestDist = dist;
          bestMatchOffset = candidate;
        }
        searchFrom = found + 1;
      }
    }

    if (bestMatchOffset !== null) {
      targetMdOffset = bestMatchOffset;
    } else {
      targetMdOffset = Math.round((sourceOffset / sourceMarkdown.length) * canonicalMd.length);
    }
  }

  targetMdOffset = Math.max(0, Math.min(canonicalMd.length, targetMdOffset));

  // 1. Direct hit inside a segment
  for (const seg of segments) {
    if (targetMdOffset >= seg.mdFrom && targetMdOffset <= seg.mdTo) {
      const pmSpan = seg.pmTo - seg.pmFrom;
      const mdSpan = seg.mdTo - seg.mdFrom;
      if (mdSpan === 0) return clampPmPos(doc, seg.pmFrom);
      const delta = targetMdOffset - seg.mdFrom;
      const mapped = pmSpan === mdSpan ? seg.pmFrom + delta : seg.pmFrom + Math.round((delta / mdSpan) * pmSpan);
      return clampPmPos(doc, mapped);
    }
  }

  // 2. Nearest segment by markdown offset
  let best = segments[0];
  let bestDist = Math.abs(targetMdOffset - best.mdFrom);
  for (const seg of segments) {
    const distFrom = Math.abs(targetMdOffset - seg.mdFrom);
    const distTo = Math.abs(targetMdOffset - seg.mdTo);
    const d = Math.min(distFrom, distTo);
    if (d < bestDist) {
      bestDist = d;
      best = seg;
    }
  }
  const chosen =
    Math.abs(targetMdOffset - best.mdTo) < Math.abs(targetMdOffset - best.mdFrom) ? best.pmTo : best.pmFrom;
  return clampPmPos(doc, chosen);
}

function clampPmPos(doc: PMNode, pos: number): number {
  return Math.max(0, Math.min(doc.content.size, pos));
}

function serializeInline(node: PMNode): string {
  let out = '';
  node.forEach((child) => {
    if (child.isText) {
      out += serializeMarksWithOffset(child.text || '', child.marks).rendered;
    } else if (child.type.name === 'hardBreak') {
      out += '  \n';
    } else if (child.type.name === 'mathInline') {
      out += `$${child.attrs.latex || ''}$`;
    } else if (child.type.name === 'image') {
      const { alt, rawSrc, src, title } = child.attrs;
      out += imageMarkdown(alt || '', rawSrc || src || '', title);
    } else {
      out += serializeInline(child);
    }
  });
  return out;
}

export function prosemirrorToMarkdown(doc: PMNode): string {
  return serializeProsemirrorWithMap(doc).markdown;
}
