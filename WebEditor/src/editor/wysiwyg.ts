import { previousGraphemeLength } from './grapheme';
import { Editor, createDocument } from '@tiptap/core';
import { EditorState, TextSelection } from '@tiptap/pm/state';
import StarterKit from '@tiptap/starter-kit';
import Table from '@tiptap/extension-table';
import TableRow from '@tiptap/extension-table-row';
import TaskList from '@tiptap/extension-task-list';
import TaskItem from '@tiptap/extension-task-item';
import Link from '@tiptap/extension-link';
import Highlight from '@tiptap/extension-highlight';
import Underline from '@tiptap/extension-underline';
import Typography from '@tiptap/extension-typography';
import Placeholder from '@tiptap/extension-placeholder';
import {
  EnhancedCodeBlock,
  AlignedTableCell,
  AlignedTableHeader,
  EnhancedImage,
  MathBlock,
  MathInline,
  FocusModeExtension,
  SearchHighlightExtension,
  RibbonInkMark,
  searchPluginKey,
  lowlight,
} from './extensions';
import {
  markdownToHtml,
  prosemirrorToMarkdown,
  mapPmPosToMarkdownOffset,
  mapMarkdownOffsetToPmPos,
} from './markdown';

export interface OutlineItem {
  index: number;
  level: number;
  text: string;
}

export interface DocumentStats {
  words: number;
  characters: number;
  charactersNoSpaces: number;
  lines: number;
  readingTimeMinutes: number;
}

export interface WysiwygCallbacks {
  onChange: () => void;
  onOutlineChange: (items: OutlineItem[], activeIndex: number) => void;
  onStatsChange: (stats: DocumentStats) => void;
  onOpenExternalUrl: (url: string) => void;
  onCarriageMove?: (clientX: number | null, column: number, line: number) => void;
  onSearchStateChange?: (current: number, total: number) => void;
}

export class WysiwygController {
  public editor: Editor;
  private container: HTMLElement;
  private tableToolbar: HTMLElement;
  private callbacks: WysiwygCallbacks;
  private typewriterEnabled = false;
  private activeRibbonInk: 'black' | 'red' | 'sepia' = 'black';
  private isPointerSelecting = false;
  private dragPointerX = 0;
  private dragPointerY = 0;
  private dragAutoScrollRaf: number | null = null;
  private scrollPendingRaf: number | null = null;
  private scrollAnimRaf: number | null = null;
  private scrollTargetTop: number | null = null;

  constructor(
    mountEl: HTMLElement,
    containerEl: HTMLElement,
    tableToolbarEl: HTMLElement,
    callbacks: WysiwygCallbacks
  ) {
    this.container = containerEl;
    this.tableToolbar = tableToolbarEl;
    this.callbacks = callbacks;

    this.editor = new Editor({
      element: mountEl,
      extensions: [
        StarterKit.configure({
          codeBlock: false,
          heading: { levels: [1, 2, 3, 4, 5, 6] },
        }),
        EnhancedCodeBlock.configure({
          lowlight,
          defaultLanguage: '',
        }),
        Table.configure({
          resizable: true,
        }),
        TableRow,
        AlignedTableHeader,
        AlignedTableCell,
        TaskList,
        TaskItem.configure({
          nested: true,
        }),
        Link.configure({
          openOnClick: false,
          autolink: true,
          HTMLAttributes: {
            rel: 'noopener noreferrer',
          },
        }),
        EnhancedImage.configure({
          allowBase64: true,
        }),
        Highlight,
        Underline,
        Typography,
        Placeholder.configure({
          placeholder: 'Type markdown or start writing…',
        }),
        MathBlock,
        MathInline,
        RibbonInkMark,
        FocusModeExtension,
        SearchHighlightExtension,
      ],
      editorProps: {
        attributes: {
          class: 'typeitdown-prose',
          spellcheck: 'true',
        },
        handleScrollToSelection: () => {
          if (this.typewriterEnabled && !this.isPointerSelecting && this.editor.state.selection.empty) {
            this.scheduleTypewriterScroll();
            return true;
          }
          return false;
        },
        handleClick: (_view, _pos, event) => {
          const target = event.target as HTMLElement | null;
          const link = target?.closest('a');
          if (link && (event.metaKey || event.ctrlKey)) {
            const href = link.getAttribute('href');
            if (href) {
              event.preventDefault();
              this.callbacks.onOpenExternalUrl(href);
              return true;
            }
          }
          return false;
        },
      },
      onUpdate: () => {
        this.callbacks.onChange();
        this.emitOutlineAndStats();
        this.updateTableToolbar();
        if (this.typewriterEnabled && !this.isPointerSelecting) {
          this.scheduleTypewriterScroll();
        }
      },
      onSelectionUpdate: () => {
        this.emitOutlineAndStats();
        this.updateTableToolbar();
        if (this.typewriterEnabled) {
          if (this.isPointerSelecting) {
            this.emitCarriagePosition();
            return;
          }
          if (this.editor.state.selection.empty) {
            this.applyStoredRibbonInk();
            this.scheduleTypewriterScroll();
          } else {
            this.ensureSelectionHeadAbovePlaten();
            this.emitCarriagePosition();
          }
        }
      },
    });

    this.bindTableToolbar();
    this.container.addEventListener(
      'mousedown',
      (e) => {
        if (e.button !== 0) return;
        const target = e.target as HTMLElement | null;
        if (target?.closest('button, input, textarea, select, #table-toolbar')) return;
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
      if (this.editor.state.selection.empty) {
        this.applyStoredRibbonInk();
        this.scheduleTypewriterScroll();
      } else {
        this.emitCarriagePosition();
      }
    };
    window.addEventListener('mousemove', onPointerMove, true);
    window.addEventListener('mouseup', endPointerSelect, true);
    window.addEventListener('dragend', endPointerSelect, true);
    window.addEventListener('blur', endPointerSelect);
    this.container.addEventListener(
      'wheel',
      () => this.cancelScrollAnim(),
      { passive: true }
    );
    this.container.addEventListener(
      'scroll',
      () => {
        this.updateTableToolbar();
        if (this.typewriterEnabled) {
          this.emitCarriagePosition();
        }
      },
      { passive: true }
    );
  }

  private bindTableToolbar() {
    this.tableToolbar.addEventListener('mousedown', (e) => {
      e.preventDefault(); // Keep editor selection inside table
    });

    this.tableToolbar.addEventListener('click', (e) => {
      const btn = (e.target as HTMLElement).closest('button[data-table-action]') as HTMLButtonElement | null;
      if (!btn) return;
      const action = btn.getAttribute('data-table-action');
      const chain = this.editor.chain().focus();

      switch (action) {
        case 'addRowBefore':
          chain.addRowBefore().run();
          break;
        case 'addRowAfter':
          chain.addRowAfter().run();
          break;
        case 'deleteRow':
          chain.deleteRow().run();
          break;
        case 'addColumnBefore':
          chain.addColumnBefore().run();
          break;
        case 'addColumnAfter':
          chain.addColumnAfter().run();
          break;
        case 'deleteColumn':
          chain.deleteColumn().run();
          break;
        case 'alignLeft':
          this.setTableColumnAlignment('left');
          break;
        case 'alignCenter':
          this.setTableColumnAlignment('center');
          break;
        case 'alignRight':
          this.setTableColumnAlignment('right');
          break;
        case 'deleteTable':
          chain.deleteTable().run();
          break;
      }
      this.updateTableToolbar();
    });
  }

  private setTableColumnAlignment(align: 'left' | 'center' | 'right') {
    const { state, view } = this.editor;
    const { $from } = state.selection;

    // Locate enclosing table and current column index
    let tableDepth = -1;
    let rowDepth = -1;
    let cellDepth = -1;
    for (let d = $from.depth; d > 0; d--) {
      const name = $from.node(d).type.name;
      if (cellDepth === -1 && (name === 'tableCell' || name === 'tableHeader')) cellDepth = d;
      if (rowDepth === -1 && name === 'tableRow') rowDepth = d;
      if (name === 'table') {
        tableDepth = d;
        break;
      }
    }
    if (tableDepth === -1 || rowDepth === -1 || cellDepth === -1) return;

    const colIndex = $from.index(rowDepth);
    const tablePos = $from.before(tableDepth);
    const tableNode = $from.node(tableDepth);

    const tr = state.tr;
    let offset = tablePos + 1;
    tableNode.forEach((row) => {
      let cellOffset = offset + 1;
      row.forEach((cell, _o, idx) => {
        if (idx === colIndex) {
          tr.setNodeMarkup(cellOffset, undefined, {
            ...cell.attrs,
            textAlign: align,
          });
        }
        cellOffset += cell.nodeSize;
      });
      offset += row.nodeSize;
    });

    view.dispatch(tr);
  }

  public updateTableToolbar() {
    if (!this.editor.isActive('table')) {
      this.tableToolbar.classList.add('hidden');
      return;
    }

    const { selection } = this.editor.state;
    const domAtPos = this.editor.view.domAtPos(selection.from);
    const el = domAtPos.node instanceof HTMLElement ? domAtPos.node : domAtPos.node.parentElement;
    const tableEl = el?.closest('table');
    if (!tableEl) {
      this.tableToolbar.classList.add('hidden');
      return;
    }

    const containerRect = this.container.getBoundingClientRect();
    const tableRect = tableEl.getBoundingClientRect();
    const top = tableRect.top - containerRect.top + this.container.scrollTop - 38;
    const left = Math.max(16, tableRect.left - containerRect.left + this.container.scrollLeft);

    this.tableToolbar.style.top = `${Math.max(8, top)}px`;
    this.tableToolbar.style.left = `${left}px`;
    this.tableToolbar.classList.remove('hidden');
  }

  public setMarkdown(markdown: string) {
    // A fresh state resets history and plugin positions without replacing the view.
    const doc = createDocument(markdownToHtml(markdown), this.editor.schema);
    this.editor.view.updateState(EditorState.create({ doc, plugins: this.editor.state.plugins }));
    this.emitOutlineAndStats();
    this.updateTableToolbar();
    if (this.typewriterEnabled) this.applyStoredRibbonInk();
  }

  public getMarkdown(): string {
    return prosemirrorToMarkdown(this.editor.state.doc);
  }

  public getMarkdownWithCaretOffset(): { markdown: string; mdOffset: number } {
    const pmPos = this.editor.state.selection.from;
    return mapPmPosToMarkdownOffset(this.editor.state.doc, pmPos);
  }

  public setMarkdownAtSourceOffset(markdown: string, sourceOffset: number) {
    if (this.getMarkdown() !== markdown) this.setMarkdown(markdown);
    else this.emitOutlineAndStats();
    try {
      const doc = this.editor.state.doc;
      const targetPos = mapMarkdownOffsetToPmPos(doc, markdown, sourceOffset);
      const $pos = doc.resolve(Math.max(0, Math.min(doc.content.size, targetPos)));
      const selection = TextSelection.near($pos);
      this.editor.view.dispatch(this.editor.state.tr.setSelection(selection));
      this.editor.commands.focus();
      requestAnimationFrame(() => {
        if (this.typewriterEnabled) {
          this.scrollCursorToCenter();
        } else {
          this.scrollCaretIntoView();
        }
      });
    } catch {
      this.editor.commands.focus();
    }
  }

  private scrollCaretIntoView() {
    try {
      const { from } = this.editor.state.selection;
      const coords = this.editor.view.coordsAtPos(from);
      const containerRect = this.container.getBoundingClientRect();
      const relativeTop = coords.top - containerRect.top + this.container.scrollTop;
      const targetScroll = relativeTop - containerRect.height * 0.42;
      this.container.scrollTo({
        top: Math.max(0, targetScroll),
        behavior: 'auto',
      });
    } catch {
      // Ignore if layout not ready
    }
  }

  public setTypewriterMode(enabled: boolean) {
    this.typewriterEnabled = enabled;
    if (enabled) {
      this.applyStoredRibbonInk();
      requestAnimationFrame(() => {
        this.scrollCursorToCenter();
        this.emitCarriagePosition();
      });
    } else {
      // Clear pending ribbon stored mark when leaving Typewriter Mode
      const markType = this.editor.state.schema.marks.ribbonInk;
      if (markType) {
        this.editor.view.dispatch(this.editor.state.tr.removeStoredMark(markType));
      }
    }
  }

  public setActiveRibbonInk(ink: 'black' | 'red' | 'sepia') {
    this.activeRibbonInk = ink;
    if (this.typewriterEnabled) {
      this.applyStoredRibbonInk();
    }
  }

  private applyStoredRibbonInk() {
    const { state, view } = this.editor;
    const markType = state.schema.marks.ribbonInk;
    if (!markType) return;

    const currentMarks = state.storedMarks ?? state.selection.$from.marks();
    const existing = currentMarks.find((m) => m.type === markType);

    if (this.activeRibbonInk === 'black') {
      if (existing) {
        view.dispatch(state.tr.removeStoredMark(markType));
      }
    } else {
      if (!existing || existing.attrs.color !== this.activeRibbonInk) {
        let tr = state.tr.removeStoredMark(markType);
        tr = tr.addStoredMark(markType.create({ color: this.activeRibbonInk }));
        view.dispatch(tr);
      }
    }
  }

  public emitCarriagePosition() {
    if (!this.typewriterEnabled || !this.callbacks.onCarriageMove) return;
    try {
      const { state, view } = this.editor;
      const { head } = state.selection;
      const coords = view.coordsAtPos(head);
      const textBefore = state.doc.textBetween(0, head, '\n', ' ');
      const lines = textBefore.split('\n');
      const line = lines.length;
      const column = (lines[lines.length - 1]?.length ?? 0) + 1;
      this.callbacks.onCarriageMove(coords.left, column, line);
    } catch {
      this.callbacks.onCarriageMove(null, 1, 1);
    }
  }

  private stopDragAutoScroll() {
    if (this.dragAutoScrollRaf !== null) {
      cancelAnimationFrame(this.dragAutoScrollRaf);
      this.dragAutoScrollRaf = null;
    }
  }

  private getDragEdgeZones() {
    const containerRect = this.container.getBoundingClientRect();
    const twZoom = parseFloat(getComputedStyle(document.body).getPropertyValue('--tw-zoom')) || 1;
    const platen = document.querySelector('.tw-platen-roller') as HTMLElement | null;
    const platenTop = platen ? platen.getBoundingClientRect().top : containerRect.bottom;
    const topZone = containerRect.top + 24;
    const bottomZone = Math.max(topZone + 48, platenTop - Math.round(18 * twZoom));
    return { topZone, bottomZone };
  }

  private maybeStartDragAutoScroll() {
    if (this.dragAutoScrollRaf !== null || !this.isPointerSelecting || !this.typewriterEnabled) return;
    const { topZone, bottomZone } = this.getDragEdgeZones();
    if (this.dragPointerY <= bottomZone && this.dragPointerY >= topZone) return;

    const tick = () => {
      if (!this.isPointerSelecting || !this.typewriterEnabled) {
        this.dragAutoScrollRaf = null;
        return;
      }
      const { topZone: tz, bottomZone: bz } = this.getDragEdgeZones();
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

      const maxScroll = Math.max(0, this.container.scrollHeight - this.container.clientHeight);
      const nextTop = Math.max(0, Math.min(maxScroll, this.container.scrollTop + scrollDelta));
      this.container.scrollTop = nextTop;

      try {
        const proseRect = this.editor.view.dom.getBoundingClientRect();
        const sampleX = Math.max(proseRect.left + 8, Math.min(proseRect.right - 8, this.dragPointerX));
        const hit = this.editor.view.posAtCoords({ left: sampleX, top: sampleY });
        if (hit) {
          const { state } = this.editor;
          if (hit.pos !== state.selection.head) {
            const tr = state.tr.setSelection(TextSelection.create(state.doc, state.selection.anchor, hit.pos));
            this.editor.view.dispatch(tr);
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
      const { head } = this.editor.state.selection;
      const coords = this.editor.view.coordsAtPos(head);
      const containerRect = this.container.getBoundingClientRect();
      const twZoom = parseFloat(getComputedStyle(document.body).getPropertyValue('--tw-zoom')) || 1;
      const platen = document.querySelector('.tw-platen-roller') as HTMLElement | null;
      const platenTop = platen ? platen.getBoundingClientRect().top : containerRect.bottom;
      const maxBottom = Math.max(containerRect.top + 60, platenTop - Math.round(20 * twZoom));
      if (coords.bottom > maxBottom) {
        const delta = coords.bottom - maxBottom;
        const maxScroll = Math.max(0, this.container.scrollHeight - this.container.clientHeight);
        this.container.scrollTop = Math.min(maxScroll, this.container.scrollTop + delta);
      } else if (coords.top < containerRect.top + 16) {
        const delta = coords.top - (containerRect.top + 16);
        this.container.scrollTop = Math.max(0, this.container.scrollTop + delta);
      }
    } catch {
      // Ignore if view isn't mounted yet
    }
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

  private animateContainerScrollTo(targetTop: number) {
    this.scrollTargetTop = targetTop;
    if (this.scrollAnimRaf !== null) return;

    const step = () => {
      if (this.scrollTargetTop === null || !this.typewriterEnabled) {
        this.scrollAnimRaf = null;
        return;
      }
      const maxScroll = Math.max(0, this.container.scrollHeight - this.container.clientHeight);
      const goal = Math.max(0, Math.min(maxScroll, this.scrollTargetTop));
      const diff = goal - this.container.scrollTop;
      if (Math.abs(diff) <= 1) {
        this.container.scrollTop = goal;
        this.scrollAnimRaf = null;
        this.scrollTargetTop = null;
        this.emitCarriagePosition();
        return;
      }
      // Crisp mechanical ease-out (fast initial platen roll, settles cleanly in ~110ms)
      this.container.scrollTop += diff * 0.34;
      this.emitCarriagePosition();
      this.scrollAnimRaf = requestAnimationFrame(step);
    };

    this.scrollAnimRaf = requestAnimationFrame(step);
  }

  public scrollCursorToCenter(instant = false) {
    if (!this.typewriterEnabled || this.isPointerSelecting) return;
    try {
      const { head } = this.editor.state.selection;
      const coords = this.editor.view.coordsAtPos(head);
      const containerRect = this.container.getBoundingClientRect();
      const twZoom = parseFloat(getComputedStyle(document.body).getPropertyValue('--tw-zoom')) || 1;
      const platen = document.querySelector('.tw-platen-roller') as HTMLElement | null;
      const platenTop = platen ? platen.getBoundingClientRect().top : containerRect.bottom;
      // Keep active line baseline cleanly above the zoomed chrome paper-bail ruler
      const desiredViewportBottom = Math.max(containerRect.top + 60, platenTop - Math.round(20 * twZoom));
      const delta = coords.bottom - desiredViewportBottom;
      const maxScroll = Math.max(0, this.container.scrollHeight - this.container.clientHeight);
      const clamped = Math.max(0, Math.min(maxScroll, this.container.scrollTop + delta));
      if (instant) {
        this.cancelScrollAnim();
        if (Math.abs(this.container.scrollTop - clamped) > 1) {
          this.container.scrollTop = clamped;
        }
      } else if (Math.abs(this.container.scrollTop - clamped) > 2) {
        this.animateContainerScrollTo(clamped);
      }
      this.emitCarriagePosition();
    } catch {
      // Ignore if view isn't mounted yet
    }
  }

  public emitOutlineAndStats() {
    const items: OutlineItem[] = [];
    const cursorPos = this.editor.state.selection.from;
    let activeIndex = -1;

    this.editor.state.doc.descendants((node, pos) => {
      if (node.type.name === 'heading') {
        const idx = items.length;
        items.push({
          index: idx,
          level: node.attrs.level || 1,
          text: node.textContent.trim() || 'Untitled Heading',
        });
        if (pos <= cursorPos) {
          activeIndex = idx;
        }
      }
    });

    this.callbacks.onOutlineChange(items, activeIndex);
    this.callbacks.onStatsChange(this.computeStats());
  }

  public computeStats(): DocumentStats {
    const text = this.editor.state.doc.textBetween(0, this.editor.state.doc.content.size, '\n', ' ');
    const trimmed = text.trim();
    const words = trimmed ? trimmed.split(/\s+/).filter(Boolean).length : 0;
    const characters = text.length;
    const charactersNoSpaces = text.replace(/\s/g, '').length;
    const lines = trimmed ? text.split('\n').length : 0;
    const readingTimeMinutes = Math.max(1, Math.ceil(words / 220));
    return { words, characters, charactersNoSpaces, lines, readingTimeMinutes };
  }

  public scrollToHeading(targetIndex: number) {
    let idx = 0;
    let targetPos: number | null = null;
    this.editor.state.doc.descendants((node, pos) => {
      if (targetPos !== null) return false;
      if (node.type.name === 'heading') {
        if (idx === targetIndex) {
          targetPos = pos + 1;
        }
        idx++;
        return false;
      }
    });

    if (targetPos !== null) {
      this.editor.chain().focus().setTextSelection(targetPos).run();
      if (this.typewriterEnabled) {
        requestAnimationFrame(() => this.scrollCursorToCenter());
        return;
      }
      try {
        const dom = this.editor.view.nodeDOM(targetPos - 1) as HTMLElement | null;
        if (dom && typeof dom.scrollIntoView === 'function') {
          dom.scrollIntoView({ behavior: 'smooth', block: 'start' });
        }
      } catch {
        // Fallback ignored
      }
    }
  }

  // Format commands invoked from native macOS Menu Bar
  public runCommand(cmd: string, payload?: any) {
    const chain = this.editor.chain().focus();
    switch (cmd) {
      case 'bold':
        chain.toggleBold().run();
        break;
      case 'italic':
        chain.toggleItalic().run();
        break;
      case 'underline':
        chain.toggleUnderline().run();
        break;
      case 'strike':
        chain.toggleStrike().run();
        break;
      case 'code':
        chain.toggleCode().run();
        break;
      case 'highlight':
        chain.toggleHighlight().run();
        break;
      case 'clearFormat':
        chain.unsetAllMarks().run();
        break;
      case 'paragraph':
        chain.setParagraph().run();
        break;
      case 'heading': {
        const level = Number(payload) as 1 | 2 | 3 | 4 | 5 | 6;
        if (level >= 1 && level <= 6) {
          chain.toggleHeading({ level }).run();
        }
        break;
      }
      case 'bulletList':
        chain.toggleBulletList().run();
        break;
      case 'orderedList':
        chain.toggleOrderedList().run();
        break;
      case 'taskList':
        chain.toggleTaskList().run();
        break;
      case 'blockquote':
        chain.toggleBlockquote().run();
        break;
      case 'codeBlock':
        chain.toggleCodeBlock({ language: payload || 'swift' }).run();
        break;
      case 'mermaidBlock':
        this.insertTopLevelBlock({
          type: 'codeBlock',
          attrs: { language: 'mermaid' },
          content: [
            {
              type: 'text',
              text: 'flowchart LR\n    A[Write Markdown] --> B[Live Preview]\n    B --> C[Export PDF / HTML]',
            },
          ],
        });
        break;
      case 'mathBlock':
        this.insertTopLevelBlock({
          type: 'mathBlock',
          attrs: { latex: 'E = mc^2' },
        });
        break;
      case 'mathInline':
        this.editor
          .chain()
          .focus()
          .insertContent({
            type: 'mathInline',
            attrs: { latex: 'a^2 + b^2 = c^2' },
          })
          .run();
        break;
      case 'table':
        chain.insertTable({ rows: 3, cols: 3, withHeaderRow: true }).run();
        break;
      case 'horizontalRule':
        this.insertTopLevelBlock({ type: 'horizontalRule' });
        break;
      case 'link': {
        const url = String(payload || 'https://');
        if (this.editor.state.selection.empty) {
          this.editor
            .chain()
            .focus()
            .insertContent({
              type: 'text',
              text: 'link text',
              marks: [{ type: 'link', attrs: { href: url } }],
            })
            .run();
        } else {
          chain.setLink({ href: url }).run();
        }
        break;
      }
      case 'image': {
        const src = payload?.src || '';
        const alt = payload?.alt || '';
        if (src) {
          this.editor
            .chain()
            .focus()
            .insertContent({
              type: 'image',
              attrs: { src, rawSrc: src, alt },
            })
            .run();
        }
        break;
      }
      case 'undo':
        chain.undo().run();
        break;
      case 'redo':
        chain.redo().run();
        break;
    }
  }

  private insertTopLevelBlock(content: Record<string, any>) {
    const { $from } = this.editor.state.selection;
    // If cursor is inside a table, insert right after the table so GFM table syntax stays valid
    if (this.editor.isActive('table')) {
      for (let d = $from.depth; d > 0; d--) {
        if ($from.node(d).type.name === 'table') {
          const afterTablePos = $from.after(d);
          this.editor.chain().focus().insertContentAt(afterTablePos, [content, { type: 'paragraph' }]).run();
          return;
        }
      }
    }
    this.editor.chain().focus().insertContent([content, { type: 'paragraph' }]).run();
  }

  // Find & Replace in WYSIWYG mode
  public search(query: string, caseSensitive: boolean, useRegex: boolean, index = 0) {
    const tr = this.editor.state.tr.setMeta(searchPluginKey, {
      query,
      caseSensitive,
      useRegex,
      currentIndex: index,
    });
    this.editor.view.dispatch(tr);
    const st = searchPluginKey.getState(this.editor.state);
    this.scrollActiveSearchMatch();
    return {
      current: st && st.matches.length > 0 ? st.currentIndex + 1 : 0,
      total: st ? st.matches.length : 0,
    };
  }

  public searchStep(delta: number) {
    const st = searchPluginKey.getState(this.editor.state);
    if (!st || st.matches.length === 0) return { current: 0, total: 0 };
    return this.search(st.query, st.caseSensitive, st.useRegex, st.currentIndex + delta);
  }

  public clearSearch() {
    this.search('', false, false, 0);
  }

  public replaceCurrent(replacement: string) {
    const st = searchPluginKey.getState(this.editor.state);
    if (!st || st.matches.length === 0) return { current: 0, total: 0 };
    const match = st.matches[st.currentIndex];
    const tr = this.editor.state.tr.insertText(replacement, match.from, match.to);
    this.editor.view.dispatch(tr);
    return this.search(st.query, st.caseSensitive, st.useRegex, st.currentIndex);
  }

  public replaceAll(replacement: string) {
    const st = searchPluginKey.getState(this.editor.state);
    if (!st || st.matches.length === 0) return { current: 0, total: 0 };
    const tr = this.editor.state.tr;
    // Apply from end to start so positions stay valid
    for (let i = st.matches.length - 1; i >= 0; i--) {
      const m = st.matches[i];
      tr.insertText(replacement, m.from, m.to);
    }
    this.editor.view.dispatch(tr);
    return this.search(st.query, st.caseSensitive, st.useRegex, 0);
  }

  private scrollActiveSearchMatch() {
    requestAnimationFrame(() => {
      const activeEl = this.container.querySelector('.search-match-current');
      if (activeEl) {
        activeEl.scrollIntoView({ behavior: 'smooth', block: 'center' });
      }
    });
  }

  public async getExportBodyHtml(): Promise<string> {
    // Clone rendered DOM and strip interactive editor-only UI (headers, hidden textareas, search highlights, etc.)
    const clone = this.editor.view.dom.cloneNode(true) as HTMLElement;
    clone.querySelectorAll('.code-block-header, .math-block-editor, .math-inline-popover').forEach((el) => el.remove());
    // For mermaid blocks, remove the raw <pre> so only the rendered SVG diagram appears in exported HTML
    clone.querySelectorAll('.code-block-wrapper.is-mermaid pre').forEach((el) => el.remove());
    // Unwrap active search highlights so Find highlights never leak into exported HTML/PDF
    clone.querySelectorAll('.search-match, .search-match-current').forEach((el) => {
      const parent = el.parentNode;
      if (!parent) return;
      while (el.firstChild) {
        parent.insertBefore(el.firstChild, el);
      }
      el.remove();
    });
    // Sync task-list checkbox checked attribute so exported HTML/PDF preserves checkmarks
    clone.querySelectorAll<HTMLElement>('li[data-type="taskItem"]').forEach((li) => {
      const isChecked = li.getAttribute('data-checked') === 'true';
      const checkbox = li.querySelector<HTMLInputElement>('input[type="checkbox"]');
      if (checkbox) {
        if (isChecked) {
          checkbox.setAttribute('checked', 'checked');
        } else {
          checkbox.removeAttribute('checked');
        }
      }
    });
    clone.querySelectorAll('.has-focus-block').forEach((el) => el.classList.remove('has-focus-block'));
    clone.querySelectorAll('[contenteditable]').forEach((el) => el.removeAttribute('contenteditable'));
    // Only the exported copy should contain embedded files. The live editor
    // needs the original Markdown paths for subsequent saves.
    const embedded = new Map<string, string>();
    for (const img of clone.querySelectorAll('img')) {
      const src = img.getAttribute('src') || '';
      img.removeAttribute('data-raw-src');
      if (!/^typeitdown-file:/i.test(src)) continue;
      if (!embedded.has(src)) {
        const response = await fetch(src);
        const blob = await response.blob();
        if (!response.ok || !blob.type.startsWith('image/')) {
          throw new Error('Could not load a local image for export.');
        }
        const data = await new Promise<string>((resolve, reject) => {
          const reader = new FileReader();
          reader.onload = () => resolve(String(reader.result));
          reader.onerror = () => reject(reader.error);
          reader.readAsDataURL(blob);
        });
        embedded.set(src, data);
      }
      img.src = embedded.get(src)!;
    }
    return clone.innerHTML;
  }

  public insertVirtualText(text: string) {
    if (this.typewriterEnabled) {
      this.applyStoredRibbonInk();
    }
    const { state, view } = this.editor;
    const { from, to } = state.selection;
    const marks = state.storedMarks ?? state.selection.$from.marks();
    const tr = state.tr.replaceWith(from, to, state.schema.text(text, marks));
    view.dispatch(tr.scrollIntoView());
    this.editor.commands.focus();
  }

  public insertVirtualNewline() {
    this.editor.chain().focus().splitBlock().run();
    if (this.typewriterEnabled) {
      this.applyStoredRibbonInk();
    }
  }

  public deleteVirtualBackward() {
    this.editor.commands.focus();
    const { state, view } = this.editor;
    const { from, to } = state.selection;
    if (from !== to) {
      view.dispatch(state.tr.delete(from, to).scrollIntoView());
      return;
    }
    if (from <= 1) return;
    if (state.selection.$from.parentOffset === 0) {
      this.editor.commands.joinBackward();
      return;
    }
    const { parent, parentOffset } = state.selection.$from;
    const before = parent.textBetween(0, parentOffset, '', '\uFFFC');
    const length = previousGraphemeLength(before);
    view.dispatch(state.tr.delete(from - length, from).scrollIntoView());
  }

  public focus() {
    this.editor.commands.focus();
  }
}
