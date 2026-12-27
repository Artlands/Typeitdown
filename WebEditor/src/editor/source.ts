import { previousGraphemeLength } from './grapheme';
import { EditorState, RangeSetBuilder, StateField, StateEffect } from '@codemirror/state';
import { EditorView, keymap, lineNumbers, highlightActiveLine, highlightActiveLineGutter, Decoration, DecorationSet } from '@codemirror/view';
import { defaultKeymap, history, historyKeymap, indentWithTab } from '@codemirror/commands';
import { markdown } from '@codemirror/lang-markdown';
import { languages } from '@codemirror/language-data';
import { syntaxHighlighting, HighlightStyle } from '@codemirror/language';
import { tags as t } from '@lezer/highlight';
import type { DocumentStats, OutlineItem } from './wysiwyg';

interface SourceSearchSpec {
  query: string;
  caseSensitive: boolean;
  useRegex: boolean;
  currentIndex: number;
  matches: { from: number; to: number }[];
}

const setSourceSearch = StateEffect.define<SourceSearchSpec>();

const sourceSearchField = StateField.define<SourceSearchSpec>({
  create: () => ({ query: '', caseSensitive: false, useRegex: false, currentIndex: 0, matches: [] }),
  update(value, tr) {
    for (const eff of tr.effects) {
      if (eff.is(setSourceSearch)) return eff.value;
    }
    if (tr.docChanged && value.query) {
      const matches = findSourceMatches(tr.newDoc.toString(), value.query, value.caseSensitive, value.useRegex);
      const currentIndex = matches.length === 0 ? 0 : Math.min(value.currentIndex, matches.length - 1);
      return { ...value, matches, currentIndex };
    }
    return value;
  },
  provide: (f) =>
    EditorView.decorations.from(f, (val): DecorationSet => {
      const builder = new RangeSetBuilder<Decoration>();
      val.matches.forEach((m, idx) => {
        builder.add(
          m.from,
          m.to,
          Decoration.mark({
            class: idx === val.currentIndex ? 'search-match search-match-current' : 'search-match',
          })
        );
      });
      return builder.finish();
    }),
});

function findSourceMatches(text: string, query: string, caseSensitive: boolean, useRegex: boolean): { from: number; to: number }[] {
  if (!query) return [];
  let regex: RegExp;
  try {
    const flags = caseSensitive ? 'g' : 'gi';
    const pattern = useRegex ? query : query.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
    regex = new RegExp(pattern, flags);
  } catch {
    return [];
  }
  const results: { from: number; to: number }[] = [];
  let m: RegExpExecArray | null;
  while ((m = regex.exec(text)) !== null) {
    if (m[0].length === 0) {
      regex.lastIndex++;
      continue;
    }
    results.push({ from: m.index, to: m.index + m[0].length });
  }
  return results;
}

const markdownHighlightStyle = HighlightStyle.define([
  { tag: t.heading1, fontWeight: '700', fontSize: '1.22em', color: 'var(--md-heading)' },
  { tag: t.heading2, fontWeight: '700', fontSize: '1.14em', color: 'var(--md-heading)' },
  { tag: t.heading3, fontWeight: '600', fontSize: '1.06em', color: 'var(--md-heading)' },
  { tag: [t.heading4, t.heading5, t.heading6], fontWeight: '600', color: 'var(--md-heading)' },
  { tag: t.strong, fontWeight: '700' },
  { tag: t.emphasis, fontStyle: 'italic' },
  { tag: t.strikethrough, textDecoration: 'line-through', opacity: '0.7' },
  { tag: t.link, color: 'var(--md-link)', textDecoration: 'underline' },
  { tag: t.url, color: 'var(--md-link)', opacity: '0.85' },
  { tag: [t.monospace, t.processingInstruction], color: 'var(--md-code-fg)' },
  { tag: t.quote, color: 'var(--md-muted)', fontStyle: 'italic' },
  { tag: [t.meta, t.punctuation], color: 'var(--md-muted)' },
  { tag: t.keyword, color: 'var(--hljs-keyword)' },
  { tag: t.string, color: 'var(--hljs-string)' },
  { tag: t.comment, color: 'var(--hljs-comment)', fontStyle: 'italic' },
  { tag: t.number, color: 'var(--hljs-number)' },
]);

export interface SourceCallbacks {
  onChange: () => void;
  onOutlineChange: (items: OutlineItem[], activeIndex: number) => void;
  onStatsChange: (stats: DocumentStats) => void;
  onCarriageMove?: (clientX: number | null, column: number, line: number) => void;
}

export class SourceController {
  private view: EditorView;
  private callbacks: SourceCallbacks;
  private headingLines: number[] = [];
  private typewriterEnabled = false;
  private isPointerSelecting = false;
  private dragPointerX = 0;
  private dragPointerY = 0;
  private dragAutoScrollRaf: number | null = null;
  private scrollPendingRaf: number | null = null;
  private scrollAnimRaf: number | null = null;
  private scrollTargetTop: number | null = null;

  private createState(doc: string) {
    return EditorState.create({
      doc,
      extensions: [
        lineNumbers(),
        highlightActiveLine(),
        highlightActiveLineGutter(),
        history(),
        EditorView.lineWrapping,
        markdown({ codeLanguages: languages }),
        syntaxHighlighting(markdownHighlightStyle),
        sourceSearchField,
        keymap.of([...defaultKeymap, ...historyKeymap, indentWithTab]),
        EditorView.updateListener.of((update) => {
          if (update.docChanged) {
            this.callbacks.onChange();
            this.emitOutlineAndStats();
            if (this.typewriterEnabled && !this.isPointerSelecting) {
              this.scheduleTypewriterScroll();
            }
          } else if (update.selectionSet) {
            this.emitOutlineAndStats();
            if (this.typewriterEnabled) {
              if (this.isPointerSelecting) {
                this.emitCarriagePosition();
              } else if (update.state.selection.main.empty) {
                this.scheduleTypewriterScroll();
              } else {
                this.ensureSelectionHeadAbovePlaten();
                this.emitCarriagePosition();
              }
            }
          }
        }),
      ],
    });
  }

  constructor(mountEl: HTMLElement, callbacks: SourceCallbacks) {
    this.callbacks = callbacks;

    this.view = new EditorView({
      state: this.createState(''),
      parent: mountEl,
    });

    const sourceContainer = mountEl.closest('#source-container') as HTMLElement | null;
    sourceContainer?.addEventListener(
      'mousedown',
      (e) => {
        if (e.button !== 0) return;
        this.isPointerSelecting = true;
        this.dragPointerX = e.clientX;
        this.dragPointerY = e.clientY;
        this.cancelScrollAnim();
        if (this.typewriterEnabled) {
          document.body.classList.add('tw-pointer-selecting');
        }
      },
      true
    );
    const onPointerMove = (e: MouseEvent) => {
      if (!this.isPointerSelecting) return;
      this.dragPointerX = e.clientX;
      this.dragPointerY = e.clientY;
      if (this.typewriterEnabled) {
        this.maybeStartDragAutoScroll();
      }
    };
    const endPointerSelect = () => {
      if (!this.isPointerSelecting) return;
      this.isPointerSelecting = false;
      this.stopDragAutoScroll();
      document.body.classList.remove('tw-pointer-selecting');
      if (!this.typewriterEnabled) return;
      if (this.view.state.selection.main.empty) {
        this.scheduleTypewriterScroll();
      } else {
        this.emitCarriagePosition();
      }
    };
    window.addEventListener('mousemove', onPointerMove, true);
    window.addEventListener('mouseup', endPointerSelect, true);
    window.addEventListener('dragend', endPointerSelect, true);
    window.addEventListener('blur', endPointerSelect);
    sourceContainer?.addEventListener('wheel', () => this.cancelScrollAnim(), { passive: true });
  }

  public setTypewriterMode(enabled: boolean) {
    this.typewriterEnabled = enabled;
    if (enabled) {
      requestAnimationFrame(() => {
        this.scrollCursorToCenter();
        this.emitCarriagePosition();
      });
    }
  }

  public emitCarriagePosition() {
    if (!this.typewriterEnabled || !this.callbacks.onCarriageMove) return;
    try {
      const pos = this.view.state.selection.main.head;
      const lineObj = this.view.state.doc.lineAt(pos);
      const col = pos - lineObj.from + 1;

      // Measure exact visual viewport X from DOM caret or CodeMirror coordsAtPos
      let clientX: number | null = null;
      const domAt = this.view.domAtPos(pos);
      if (domAt?.node) {
        try {
          const range = document.createRange();
          range.setStart(domAt.node, domAt.offset);
          range.collapse(true);
          const rect = range.getBoundingClientRect();
          if (rect.height > 0 || rect.left > 0) {
            clientX = rect.left;
          }
        } catch {
          // Fall back to CodeMirror coordsAtPos
        }
      }
      if (clientX === null) {
        const coords = this.view.coordsAtPos(pos);
        clientX = coords ? coords.left : null;
      }

      this.callbacks.onCarriageMove(clientX, col, lineObj.number);
    } catch {
      this.callbacks.onCarriageMove(null, 1, 1);
    }
  }

  public requestMeasure() {
    this.view.requestMeasure();
  }

  private scheduleTypewriterScroll() {
    if (this.scrollPendingRaf !== null) return;
    this.scrollPendingRaf = requestAnimationFrame(() => {
      this.scrollPendingRaf = null;
      this.scrollCursorToCenter(false);
    });
  }

  private cancelScrollAnim() {
    if (this.scrollAnimRaf !== null) {
      cancelAnimationFrame(this.scrollAnimRaf);
      this.scrollAnimRaf = null;
    }
    this.scrollTargetTop = null;
  }

  private animateContainerScrollTo(container: HTMLElement, targetTop: number) {
    this.scrollTargetTop = targetTop;
    if (this.scrollAnimRaf !== null) return;

    const step = () => {
      if (this.scrollTargetTop === null || !this.typewriterEnabled) {
        this.scrollAnimRaf = null;
        return;
      }
      const maxScroll = Math.max(0, container.scrollHeight - container.clientHeight);
      const goal = Math.max(0, Math.min(maxScroll, this.scrollTargetTop));
      const diff = goal - container.scrollTop;
      if (Math.abs(diff) <= 1) {
        container.scrollTop = goal;
        this.scrollAnimRaf = null;
        this.scrollTargetTop = null;
        this.emitCarriagePosition();
        return;
      }
      container.scrollTop += diff * 0.34;
      this.emitCarriagePosition();
      this.scrollAnimRaf = requestAnimationFrame(step);
    };

    this.scrollAnimRaf = requestAnimationFrame(step);
  }

  private stopDragAutoScroll() {
    if (this.dragAutoScrollRaf !== null) {
      cancelAnimationFrame(this.dragAutoScrollRaf);
      this.dragAutoScrollRaf = null;
    }
  }

  private maybeStartDragAutoScroll() {
    if (this.dragAutoScrollRaf !== null || !this.isPointerSelecting || !this.typewriterEnabled) return;
    const container = this.view.dom.closest('#source-container') as HTMLElement | null;
    if (!container) return;

    const getZones = () => {
      const containerRect = container.getBoundingClientRect();
      const twZoom = parseFloat(getComputedStyle(document.body).getPropertyValue('--tw-zoom')) || 1;
      const platen = document.querySelector('.tw-platen-roller') as HTMLElement | null;
      const platenTop = platen ? platen.getBoundingClientRect().top : containerRect.bottom;
      const topZone = containerRect.top + 24;
      const bottomZone = Math.max(topZone + 48, platenTop - Math.round(18 * twZoom));
      return { topZone, bottomZone };
    };

    const { topZone, bottomZone } = getZones();
    if (this.dragPointerY <= bottomZone && this.dragPointerY >= topZone) return;

    const tick = () => {
      if (!this.isPointerSelecting || !this.typewriterEnabled) {
        this.dragAutoScrollRaf = null;
        return;
      }
      const { topZone: tz, bottomZone: bz } = getZones();
      let scrollDelta = 0;
      let sampleY = this.dragPointerY;
      if (this.dragPointerY > bz) {
        const overshoot = this.dragPointerY - bz;
        scrollDelta = Math.min(22, Math.max(4, overshoot * 0.18));
        sampleY = bz - 4;
      } else if (this.dragPointerY < tz) {
        const overshoot = tz - this.dragPointerY;
        scrollDelta = -Math.min(22, Math.max(4, overshoot * 0.18));
        sampleY = tz + 4;
      } else {
        this.dragAutoScrollRaf = null;
        return;
      }

      const maxScroll = Math.max(0, container.scrollHeight - container.clientHeight);
      container.scrollTop = Math.max(0, Math.min(maxScroll, container.scrollTop + scrollDelta));

      try {
        const contentRect = this.view.contentDOM.getBoundingClientRect();
        const sampleX = Math.max(contentRect.left + 8, Math.min(contentRect.right - 8, this.dragPointerX));
        const hitPos = this.view.posAtCoords({ x: sampleX, y: sampleY });
        if (hitPos !== null) {
          const main = this.view.state.selection.main;
          if (hitPos !== main.head) {
            this.view.dispatch({ selection: { anchor: main.anchor, head: hitPos } });
          }
        }
      } catch {
        // Ignore transient coordinate lookups
      }

      this.dragAutoScrollRaf = requestAnimationFrame(tick);
    };

    this.dragAutoScrollRaf = requestAnimationFrame(tick);
  }

  private ensureSelectionHeadAbovePlaten() {
    if (!this.typewriterEnabled) return;
    try {
      const pos = this.view.state.selection.main.head;
      const container = this.view.dom.closest('#source-container') as HTMLElement | null;
      const coords = this.view.coordsAtPos(pos);
      if (!container || !coords) return;
      const containerRect = container.getBoundingClientRect();
      const twZoom = parseFloat(getComputedStyle(document.body).getPropertyValue('--tw-zoom')) || 1;
      const platen = document.querySelector('.tw-platen-roller') as HTMLElement | null;
      const platenTop = platen ? platen.getBoundingClientRect().top : containerRect.bottom;
      const maxBottom = Math.max(containerRect.top + 60, platenTop - Math.round(20 * twZoom));
      if (coords.bottom > maxBottom) {
        const delta = coords.bottom - maxBottom;
        const maxScroll = Math.max(0, container.scrollHeight - container.clientHeight);
        container.scrollTop = Math.min(maxScroll, container.scrollTop + delta);
      } else if (coords.top < containerRect.top + 16) {
        const delta = coords.top - (containerRect.top + 16);
        container.scrollTop = Math.max(0, container.scrollTop + delta);
      }
    } catch {
      // Ignore if layout isn't ready
    }
  }

  public scrollCursorToCenter(instant = false) {
    if (!this.typewriterEnabled || this.isPointerSelecting) return;
    try {
      const pos = this.view.state.selection.main.head;
      const container = this.view.dom.closest('#source-container') as HTMLElement | null;
      const coords = this.view.coordsAtPos(pos);
      if (container && coords) {
        const containerRect = container.getBoundingClientRect();
        const twZoom = parseFloat(getComputedStyle(document.body).getPropertyValue('--tw-zoom')) || 1;
        const platen = document.querySelector('.tw-platen-roller') as HTMLElement | null;
        const platenTop = platen ? platen.getBoundingClientRect().top : containerRect.bottom;
        const desiredViewportBottom = Math.max(containerRect.top + 60, platenTop - Math.round(20 * twZoom));
        const delta = coords.bottom - desiredViewportBottom;
        const maxScroll = Math.max(0, container.scrollHeight - container.clientHeight);
        const clamped = Math.max(0, Math.min(maxScroll, container.scrollTop + delta));
        if (instant) {
          this.cancelScrollAnim();
          if (Math.abs(container.scrollTop - clamped) > 1) {
            container.scrollTop = clamped;
          }
        } else if (Math.abs(container.scrollTop - clamped) > 2) {
          this.animateContainerScrollTo(container, clamped);
        }
      } else {
        this.view.dispatch({
          effects: EditorView.scrollIntoView(pos, { y: 'end', yMargin: 48 }),
        });
      }
    } catch {
      // Ignore if layout isn't ready
    }
    this.emitCarriagePosition();
  }

  public setMarkdown(text: string, caretOffset?: number) {
    // Loading a document must never become an undoable edit of the last one.
    if (caretOffset === undefined || this.getMarkdown() !== text) {
      this.view.setState(this.createState(text));
    }
    if (caretOffset !== undefined) {
      const anchor = Math.max(0, Math.min(this.view.state.doc.length, caretOffset));
      this.view.dispatch({
        selection: { anchor },
        ...(this.typewriterEnabled ? {} : { effects: EditorView.scrollIntoView(anchor, { y: 'center' }) }),
      });
    }
    this.emitOutlineAndStats();
    if (this.typewriterEnabled) requestAnimationFrame(() => this.scrollCursorToCenter(true));
  }

  public getCaretOffset(): number {
    return this.view.state.selection.main.head;
  }

  public getMarkdown(): string {
    return this.view.state.doc.toString();
  }

  public focus() {
    this.view.focus();
  }

  public emitOutlineAndStats() {
    const text = this.view.state.doc.toString();
    const lines = text.split('\n');
    const items: OutlineItem[] = [];
    this.headingLines = [];

    const cursorLine = this.view.state.doc.lineAt(this.view.state.selection.main.head).number;
    let activeIndex = -1;
    let inFence = false;

    for (let i = 0; i < lines.length; i++) {
      const line = lines[i];
      if (/^\s*(`{3,}|~{3,})/.test(line)) {
        inFence = !inFence;
        continue;
      }
      if (inFence) continue;
      const m = line.match(/^(#{1,6})\s+(.+?)\s*#*$/);
      if (m) {
        const idx = items.length;
        items.push({
          index: idx,
          level: m[1].length,
          text: m[2].trim(),
        });
        this.headingLines.push(i + 1);
        if (i + 1 <= cursorLine) {
          activeIndex = idx;
        }
      }
    }

    this.callbacks.onOutlineChange(items, activeIndex);
    this.callbacks.onStatsChange(this.computeStats(text));
  }

  public computeStats(text: string): DocumentStats {
    const trimmed = text.trim();
    const words = trimmed ? trimmed.split(/\s+/).filter(Boolean).length : 0;
    const characters = text.length;
    const charactersNoSpaces = text.replace(/\s/g, '').length;
    const lines = text ? text.split('\n').length : 0;
    const readingTimeMinutes = Math.max(1, Math.ceil(words / 220));
    return { words, characters, charactersNoSpaces, lines, readingTimeMinutes };
  }

  public scrollToHeading(index: number) {
    const lineNum = this.headingLines[index];
    if (!lineNum || lineNum > this.view.state.doc.lines) return;
    const line = this.view.state.doc.line(lineNum);
    this.view.dispatch({
      selection: { anchor: line.from },
      ...(this.typewriterEnabled ? {} : { effects: EditorView.scrollIntoView(line.from, { y: 'start' }) }),
    });
    this.view.focus();
    if (this.typewriterEnabled) {
      requestAnimationFrame(() => this.scrollCursorToCenter());
    }
  }

  public search(query: string, caseSensitive: boolean, useRegex: boolean, index = 0) {
    const text = this.view.state.doc.toString();
    const matches = findSourceMatches(text, query, caseSensitive, useRegex);
    const currentIndex = matches.length === 0 ? 0 : ((index % matches.length) + matches.length) % matches.length;
    const effects: StateEffect<any>[] = [
      setSourceSearch.of({ query, caseSensitive, useRegex, currentIndex, matches }),
    ];
    if (matches.length > 0) {
      effects.push(EditorView.scrollIntoView(matches[currentIndex].from, { y: 'center' }));
    }
    this.view.dispatch({ effects });
    return {
      current: matches.length > 0 ? currentIndex + 1 : 0,
      total: matches.length,
    };
  }

  public searchStep(delta: number) {
    const st = this.view.state.field(sourceSearchField);
    if (!st || st.matches.length === 0) return { current: 0, total: 0 };
    return this.search(st.query, st.caseSensitive, st.useRegex, st.currentIndex + delta);
  }

  public clearSearch() {
    this.search('', false, false, 0);
  }

  public replaceCurrent(replacement: string) {
    const st = this.view.state.field(sourceSearchField);
    if (!st || st.matches.length === 0) return { current: 0, total: 0 };
    const m = st.matches[st.currentIndex];
    this.view.dispatch({
      changes: { from: m.from, to: m.to, insert: replacement },
    });
    return this.search(st.query, st.caseSensitive, st.useRegex, st.currentIndex);
  }

  public replaceAll(replacement: string) {
    const st = this.view.state.field(sourceSearchField);
    if (!st || st.matches.length === 0) return { current: 0, total: 0 };
    const changes = st.matches.map((m) => ({ from: m.from, to: m.to, insert: replacement }));
    this.view.dispatch({ changes });
    return this.search(st.query, st.caseSensitive, st.useRegex, 0);
  }

  public wrapSelection(prefix: string, suffix = prefix) {
    const { from, to } = this.view.state.selection.main;
    const selected = this.view.state.sliceDoc(from, to);
    this.view.dispatch({
      changes: { from, to, insert: `${prefix}${selected}${suffix}` },
      selection: { anchor: from + prefix.length, head: to + prefix.length },
    });
    this.view.focus();
  }

  public insertText(text: string) {
    const { from, to } = this.view.state.selection.main;
    this.view.dispatch({
      changes: { from, to, insert: text },
      selection: { anchor: from + text.length },
    });
    this.view.focus();
  }

  public deleteBackward() {
    const { from, to } = this.view.state.selection.main;
    if (from !== to) {
      this.view.dispatch({ changes: { from, to, insert: '' }, selection: { anchor: from } });
    } else if (from > 0) {
      const line = this.view.state.doc.lineAt(from);
      const length = from === line.from ? 1 : previousGraphemeLength(line.text.slice(0, from - line.from));
      const start = from - length;
      this.view.dispatch({ changes: { from: start, to: from, insert: '' }, selection: { anchor: start } });
    }
    this.view.focus();
  }

  public setLinePrefix(prefix: string, stripHeading = false) {
    const { from, to } = this.view.state.selection.main;
    const startLine = this.view.state.doc.lineAt(from);
    const endLine = this.view.state.doc.lineAt(to);
    const changes: { from: number; to: number; insert: string }[] = [];

    for (let ln = startLine.number; ln <= endLine.number; ln++) {
      const line = this.view.state.doc.line(ln);
      const hadExactPrefix = prefix !== '' && line.text.startsWith(prefix);
      let text = line.text;
      if (stripHeading) {
        text = text.replace(/^#{1,6}\s+/, '');
      }
      const nextText = hadExactPrefix ? (stripHeading ? text : line.text.slice(prefix.length)) : `${prefix}${text}`;
      changes.push({ from: line.from, to: line.to, insert: nextText });
    }
    this.view.dispatch({ changes });
    this.view.focus();
  }

  public setOrderedList() {
    const { from, to } = this.view.state.selection.main;
    const startLine = this.view.state.doc.lineAt(from);
    const endLine = this.view.state.doc.lineAt(to);
    const changes: { from: number; to: number; insert: string }[] = [];

    let idx = 1;
    for (let ln = startLine.number; ln <= endLine.number; ln++) {
      const line = this.view.state.doc.line(ln);
      const stripped = line.text.replace(/^\d+\.\s+/, '');
      const nextText = line.text === stripped ? `${idx}. ${stripped}` : stripped;
      changes.push({ from: line.from, to: line.to, insert: nextText });
      idx++;
    }
    this.view.dispatch({ changes });
    this.view.focus();
  }

  public clearSelectionFormatting() {
    const { from, to } = this.view.state.selection.main;
    if (from === to) return;
    const selected = this.view.state.sliceDoc(from, to);
    const cleaned = selected
      .replace(/\*\*(.+?)\*\*/g, '$1')
      .replace(/__(.+?)__/g, '$1')
      .replace(/~~(.+?)~~/g, '$1')
      .replace(/==(.+?)==/g, '$1')
      .replace(/\*(.+?)\*/g, '$1')
      .replace(/_(.+?)_/g, '$1')
      .replace(/`(.+?)`/g, '$1')
      .replace(/<\/?u>/gi, '');
    this.view.dispatch({
      changes: { from, to, insert: cleaned },
      selection: { anchor: from, head: from + cleaned.length },
    });
    this.view.focus();
  }
}
