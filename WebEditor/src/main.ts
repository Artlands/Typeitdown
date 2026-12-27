import 'katex/dist/katex.min.css';
import './styles/themes.css';
import { WysiwygController, type DocumentStats, type OutlineItem } from './editor/wysiwyg';
import { SourceController } from './editor/source';
import { TypewriterStageController, type TypewriterModelId } from './editor/typewriterStage';
import { imageMarkdown } from './editor/markdown';
import { configureMermaid } from './editor/extensions';

declare global {
  interface Window {
    webkit?: {
      messageHandlers?: {
        typeitdown?: {
          postMessage: (msg: any) => void;
        };
      };
    };
    typeitdown: TypeitdownBridge;
  }
}

type ThemeName = 'light' | 'dark' | 'newsprint' | 'github';

function postToNative(type: string, payload: Record<string, any> = {}) {
  try {
    window.webkit?.messageHandlers?.typeitdown?.postMessage({ type, ...payload });
  } catch {
    // Running outside WKWebView (e.g., dev browser)
  }
}

class TypeitdownBridge {
  private wysiwyg: WysiwygController;
  private source: SourceController;
  private typewriterStage: TypewriterStageController;
  private wysiwygContainer: HTMLElement;
  private sourceContainer: HTMLElement;
  private isSourceMode = false;
  private currentTheme: ThemeName = 'github';
  private documentID: string | null = null;
  private changeDebounce: number | null = null;
  private suppressScrollRatchetUntil = 0;
  private lastSearch = { query: '', caseSensitive: false, useRegex: false };
  private dprMediaQuery: MediaQueryList | null = null;
  private dprChangeListener: (() => void) | null = null;

  constructor() {
    this.wysiwygContainer = document.getElementById('wysiwyg-container')!;
    this.sourceContainer = document.getElementById('source-container')!;
    this.attachAutoHideScrollbar(this.wysiwygContainer);
    this.attachAutoHideScrollbar(this.sourceContainer);
    const wysiwygMount = document.getElementById('wysiwyg-editor')!;
    const sourceMount = document.getElementById('source-editor')!;
    const tableToolbar = document.getElementById('table-toolbar')!;

    this.typewriterStage = new TypewriterStageController({
      onRibbonChange: (ink) => {
        this.wysiwyg?.setActiveRibbonInk(ink);
      },
      onModelChange: (model) => {
        postToNative('typewriterModelChanged', { model });
      },
      onVirtualKey: (action) => {
        if (this.isSourceMode) {
          if (action.type === 'enter') this.source.insertText('\n');
          else if (action.type === 'backspace') this.source.deleteBackward();
          else if (action.type === 'tab') this.source.insertText('  ');
          else if (action.type === 'text') this.source.insertText(action.text);
        } else {
          if (action.type === 'enter') this.wysiwyg.insertVirtualNewline();
          else if (action.type === 'backspace') this.wysiwyg.deleteVirtualBackward();
          else if (action.type === 'tab') this.wysiwyg.insertVirtualText('  ');
          else if (action.type === 'text') this.wysiwyg.insertVirtualText(action.text);
        }
      },
      onLayoutChange: () => {
        this.suppressScrollRatchetUntil = performance.now() + 260;
        this.recenterTypewriter(true);
        this.syncCarriage();
      },
      onPaperRoll: (deltaY) => {
        const scroller = this.isSourceMode ? this.sourceContainer : this.wysiwygContainer;
        const maxScroll = Math.max(0, scroller.scrollHeight - scroller.clientHeight);
        scroller.scrollTop = Math.max(0, Math.min(maxScroll, scroller.scrollTop + deltaY));
      },
    });

    this.wysiwyg = new WysiwygController(wysiwygMount, this.wysiwygContainer, tableToolbar, {
      onChange: () => this.scheduleNativeContentSync(),
      onOutlineChange: (items: OutlineItem[], activeIndex: number) => {
        if (!this.isSourceMode) {
          postToNative('outlineChanged', { items, activeIndex });
        }
      },
      onStatsChange: (stats: DocumentStats) => {
        if (!this.isSourceMode) {
          postToNative('statsChanged', { stats });
        }
      },
      onOpenExternalUrl: (url: string) => {
        postToNative('openExternalUrl', { url });
      },
      onCarriageMove: (clientX, col, line) => {
        if (!this.isSourceMode) {
          this.typewriterStage.updateCarriagePosition(clientX, col, line);
        }
      },
    });

    this.source = new SourceController(sourceMount, {
      onChange: () => this.scheduleNativeContentSync(),
      onOutlineChange: (items: OutlineItem[], activeIndex: number) => {
        if (this.isSourceMode) {
          postToNative('outlineChanged', { items, activeIndex });
        }
      },
      onStatsChange: (stats: DocumentStats) => {
        if (this.isSourceMode) {
          postToNative('statsChanged', { stats });
        }
      },
      onCarriageMove: (clientX, col, line) => {
        if (this.isSourceMode) {
          this.typewriterStage.updateCarriagePosition(clientX, col, line);
        }
      },
    });

    // Listen for keyboard shortcuts inside webview that should trigger native actions
    window.addEventListener('keydown', (e) => {
      if ((e.metaKey || e.ctrlKey) && e.key === '/') {
        e.preventDefault();
        postToNative('toggleSourceMode');
      } else if (e.metaKey && !e.ctrlKey && !e.shiftKey && e.key.toLowerCase() === 'f') {
        e.preventDefault();
        postToNative('openFind', { showReplace: e.altKey });
      } else if (e.metaKey && !e.ctrlKey && !e.altKey && (e.key === '=' || e.key === '+')) {
        e.preventDefault();
        postToNative('zoomIn');
      } else if (e.metaKey && !e.ctrlKey && !e.altKey && e.key === '-') {
        e.preventDefault();
        postToNative('zoomOut');
      } else if (e.metaKey && e.ctrlKey && !e.altKey && e.key === '0') {
        e.preventDefault();
        postToNative('resetZoom');
      } else if (e.key === 'Escape') {
        postToNative('escapePressed');
      }
    });

    // Keep typewriter type-guide glued to caret and animate platen knobs on paper scroll
    this.wysiwygContainer.addEventListener(
      'scroll',
      () => {
        if (!this.isSourceMode) {
          this.typewriterStage.syncPaperScroll(
            this.wysiwygContainer.scrollTop,
            performance.now() > this.suppressScrollRatchetUntil
          );
        }
      },
      { passive: true }
    );
    this.sourceContainer.addEventListener(
      'scroll',
      () => {
        if (this.isSourceMode) {
          this.typewriterStage.syncPaperScroll(
            this.sourceContainer.scrollTop,
            performance.now() > this.suppressScrollRatchetUntil
          );
        }
        this.syncCarriage();
      },
      { passive: true }
    );
    window.addEventListener('resize', () => {
      this.typewriterStage.updateMachineZoom();
      this.recenterTypewriter(true);
      this.syncCarriage();
    });
    const shell = document.getElementById('app-shell');
    if (shell && typeof ResizeObserver !== 'undefined') {
      const ro = new ResizeObserver(() => {
        this.typewriterStage.updateMachineZoom();
        this.recenterTypewriter(true);
        this.syncCarriage();
      });
      ro.observe(shell);
    }

    // Track display scale (Retina <-> external 1x monitor) changes dynamically
    this.typewriterStage.refreshDisplayMetrics();
    this.observeDevicePixelRatio();

    // Notify Swift that the web editor is ready
    postToNative('ready');
  }

  private observeDevicePixelRatio() {
    if (this.dprMediaQuery && this.dprChangeListener) {
      this.dprMediaQuery.removeEventListener('change', this.dprChangeListener);
    }
    if (typeof window.matchMedia !== 'function') return;
    const mq = window.matchMedia(`(resolution: ${window.devicePixelRatio || 1}dppx)`);
    const onChange = () => {
      this.handleDisplayScaleChange();
      this.observeDevicePixelRatio();
    };
    this.dprMediaQuery = mq;
    this.dprChangeListener = onChange;
    mq.addEventListener('change', onChange, { once: true });
  }

  public handleDisplayScaleChange() {
    this.typewriterStage.refreshDisplayMetrics();
    this.source.requestMeasure();
    requestAnimationFrame(() => {
      this.recenterTypewriter(true);
      this.wysiwyg.updateTableToolbar();
      this.syncCarriage();
    });
  }

  public syncCarriage() {
    if (this.isSourceMode) {
      this.source.emitCarriagePosition();
    } else {
      this.wysiwyg.emitCarriagePosition();
    }
  }

  private recenterTypewriter(instant = false) {
    if (this.isSourceMode) {
      this.source.scrollCursorToCenter(instant);
    } else {
      this.wysiwyg.scrollCursorToCenter(instant);
    }
  }

  private scheduleNativeContentSync() {
    postToNative('dirtyChanged', { documentID: this.documentID });
    if (this.changeDebounce !== null) window.clearTimeout(this.changeDebounce);
    this.changeDebounce = window.setTimeout(() => {
      postToNative('contentChanged', { documentID: this.documentID, markdown: this.getMarkdown() });
    }, 250);
  }

  public loadMarkdown(markdown: string, documentID: string) {
    this.documentID = null;
    if (this.changeDebounce !== null) {
      window.clearTimeout(this.changeDebounce);
      this.changeDebounce = null;
    }
    if (this.isSourceMode) {
      this.wysiwyg.setMarkdown('');
      this.source.setMarkdown(markdown);
    } else {
      this.source.setMarkdown('');
      this.wysiwyg.setMarkdown(markdown);
    }
    this.documentID = documentID;
    this.suppressScrollRatchetUntil = performance.now() + 400;
    this.wysiwygContainer.scrollTop = 0;
    this.sourceContainer.scrollTop = 0;
    this.typewriterStage.resetScrollAnchor(0);
    if (this.lastSearch.query) {
      this.find(this.lastSearch.query, this.lastSearch.caseSensitive, this.lastSearch.useRegex);
    }
    const activeScroller = this.isSourceMode ? this.sourceContainer : this.wysiwygContainer;
    this.typewriterStage.resetScrollAnchor(activeScroller.scrollTop);
    requestAnimationFrame(() => {
      this.recenterTypewriter(true);
      this.typewriterStage.resetScrollAnchor(activeScroller.scrollTop);
      this.syncCarriage();
    });
  }

  public getDocumentMarkdown(documentID: string): string | null {
    return this.documentID === documentID ? this.getMarkdown() : null;
  }

  public getMarkdown(): string {
    return this.isSourceMode ? this.source.getMarkdown() : this.wysiwyg.getMarkdown();
  }

  public setSourceMode(enabled: boolean) {
    if (this.isSourceMode === enabled) return;
    this.suppressScrollRatchetUntil = performance.now() + 350;
    if (enabled) {
      const { markdown, mdOffset } = this.wysiwyg.getMarkdownWithCaretOffset();
      this.isSourceMode = true;
      this.wysiwygContainer.classList.add('hidden');
      this.sourceContainer.classList.remove('hidden');
      this.source.setMarkdown(markdown, mdOffset);
      this.source.focus();
    } else {
      const md = this.source.getMarkdown();
      const sourceOffset = this.source.getCaretOffset();
      this.isSourceMode = false;
      this.sourceContainer.classList.add('hidden');
      this.wysiwygContainer.classList.remove('hidden');
      this.wysiwyg.setMarkdownAtSourceOffset(md, sourceOffset);
    }
    const activeScroller = this.isSourceMode ? this.sourceContainer : this.wysiwygContainer;
    this.typewriterStage.resetScrollAnchor(activeScroller.scrollTop);
    requestAnimationFrame(() => {
      this.recenterTypewriter(true);
      this.typewriterStage.resetScrollAnchor(activeScroller.scrollTop);
      this.syncCarriage();
    });
    if (this.lastSearch.query) {
      this.find(this.lastSearch.query, this.lastSearch.caseSensitive, this.lastSearch.useRegex);
    }
  }

  public setTheme(theme: ThemeName) {
    this.currentTheme = theme;
    document.documentElement.setAttribute('data-theme', theme);
    configureMermaid(theme === 'dark');
    window.dispatchEvent(new CustomEvent('typeitdown-theme-change', { detail: { theme } }));
  }

  public setFocusMode(enabled: boolean) {
    document.body.classList.toggle('focus-mode', enabled);
  }

  public setTypewriterMode(enabled: boolean) {
    this.suppressScrollRatchetUntil = performance.now() + 350;
    this.typewriterStage.setEnabled(enabled);
    this.wysiwyg.setActiveRibbonInk(this.typewriterStage.getRibbon());
    this.wysiwyg.setTypewriterMode(enabled);
    this.source.setTypewriterMode(enabled);
    if (enabled) {
      const scroller = this.isSourceMode ? this.sourceContainer : this.wysiwygContainer;
      this.typewriterStage.resetScrollAnchor(scroller.scrollTop);
      requestAnimationFrame(() => this.syncCarriage());
    }
  }

  public setTypewriterModel(model: TypewriterModelId) {
    if (model === 'classic' || model === 'valentine' || model === 'brass') {
      this.typewriterStage.setModel(model, false);
    }
  }

  private attachAutoHideScrollbar(el: HTMLElement) {
    let hideTimer: number | null = null;
    let hoveringScrollbarEdge = false;

    const showScrollbar = () => {
      el.classList.add('is-scrolling');
      if (hideTimer !== null) window.clearTimeout(hideTimer);
      hideTimer = window.setTimeout(() => {
        if (!hoveringScrollbarEdge) {
          el.classList.remove('is-scrolling');
        }
        hideTimer = null;
      }, 900);
    };

    el.addEventListener('scroll', showScrollbar, { passive: true });
    el.addEventListener(
      'mousemove',
      (e: MouseEvent) => {
        const rect = el.getBoundingClientRect();
        const hasVScroll = el.scrollHeight > el.clientHeight + 1;
        const hasHScroll = el.scrollWidth > el.clientWidth + 1;
        const nearRight = hasVScroll && rect.right - e.clientX <= 14;
        const nearBottom = hasHScroll && rect.bottom - e.clientY <= 14;
        const nearEdge = nearRight || nearBottom;
        if (nearEdge !== hoveringScrollbarEdge) {
          hoveringScrollbarEdge = nearEdge;
          if (nearEdge) {
            el.classList.add('is-scrolling');
          } else if (hideTimer === null) {
            el.classList.remove('is-scrolling');
          }
        }
      },
      { passive: true }
    );
    el.addEventListener('mouseleave', () => {
      hoveringScrollbarEdge = false;
      if (hideTimer === null) {
        el.classList.remove('is-scrolling');
      }
    });
  }

  public setCheatsheetLayout(visible: boolean, side: 'left' | 'right' = 'right') {
    document.body.classList.toggle('tw-has-note', visible);
    document.body.classList.toggle('tw-note-left', visible && side === 'left');
    document.body.classList.toggle('tw-note-right', visible && side === 'right');
    this.typewriterStage.setNoteInset(visible ? 286 : 0);
    this.source.requestMeasure();
    requestAnimationFrame(() => {
      this.recenterTypewriter(true);
      this.wysiwyg.updateTableToolbar();
      this.syncCarriage();
      requestAnimationFrame(() => {
        this.recenterTypewriter(true);
        this.wysiwyg.updateTableToolbar();
        this.syncCarriage();
      });
    });
  }

  public setFontScale(scale: number) {
    const clamped = Math.max(0.7, Math.min(2.0, scale));
    document.documentElement.style.setProperty('--editor-zoom', String(clamped));
    this.typewriterStage.setZoom(clamped);
    this.source.requestMeasure();
    requestAnimationFrame(() => {
      this.recenterTypewriter(true);
      this.syncCarriage();
      // Second frame catches any scrollbar width adjustment after zoom
      requestAnimationFrame(() => {
        this.recenterTypewriter(true);
        this.syncCarriage();
      });
    });
  }

  public scrollToHeading(index: number) {
    if (this.isSourceMode) {
      this.source.scrollToHeading(index);
    } else {
      this.wysiwyg.scrollToHeading(index);
    }
  }

  public runFormatCommand(cmd: string, payload?: any) {
    if (this.isSourceMode) {
      switch (cmd) {
        case 'bold':
          this.source.wrapSelection('**');
          break;
        case 'italic':
          this.source.wrapSelection('*');
          break;
        case 'underline':
          this.source.wrapSelection('<u>', '</u>');
          break;
        case 'strike':
          this.source.wrapSelection('~~');
          break;
        case 'code':
          this.source.wrapSelection('`');
          break;
        case 'highlight':
          this.source.wrapSelection('==');
          break;
        case 'clearFormat':
          this.source.clearSelectionFormatting();
          break;
        case 'paragraph':
          this.source.setLinePrefix('', true);
          break;
        case 'heading': {
          const level = Number(payload);
          if (level >= 1 && level <= 6) {
            this.source.setLinePrefix(`${'#'.repeat(level)} `, true);
          }
          break;
        }
        case 'blockquote':
          this.source.setLinePrefix('> ');
          break;
        case 'bulletList':
          this.source.setLinePrefix('- ');
          break;
        case 'orderedList':
          this.source.setOrderedList();
          break;
        case 'taskList':
          this.source.setLinePrefix('- [ ] ');
          break;
        case 'link': {
          const url = String(payload || 'https://');
          this.source.wrapSelection('[', `](${url})`);
          break;
        }
        case 'image': {
          const src = payload?.src || '';
          const alt = payload?.alt || '';
          if (src) {
            this.source.insertText(imageMarkdown(alt, src));
          }
          break;
        }
        case 'mathInline':
          this.source.wrapSelection('$');
          break;
        case 'mathBlock':
          this.source.wrapSelection('\n$$\n', '\n$$\n');
          break;
        case 'codeBlock':
          this.source.wrapSelection(`\n\`\`\`${payload || 'swift'}\n`, '\n```\n');
          break;
        case 'mermaidBlock':
          this.source.wrapSelection('\n```mermaid\nflowchart LR\n    A --> B\n', '\n```\n');
          break;
        case 'table':
          this.source.wrapSelection('\n| Column 1 | Column 2 | Column 3 |\n| --- | --- | --- |\n| Cell | Cell | Cell |\n', '');
          break;
        case 'horizontalRule':
          this.source.wrapSelection('\n---\n', '');
          break;
      }
      return;
    }
    this.wysiwyg.runCommand(cmd, payload);
  }

  public find(query: string, caseSensitive: boolean, useRegex: boolean) {
    this.lastSearch = { query, caseSensitive, useRegex };
    const result = this.isSourceMode
      ? this.source.search(query, caseSensitive, useRegex, 0)
      : this.wysiwyg.search(query, caseSensitive, useRegex, 0);
    postToNative('searchResult', result);
    return result;
  }

  public findNext() {
    const result = this.isSourceMode ? this.source.searchStep(1) : this.wysiwyg.searchStep(1);
    postToNative('searchResult', result);
    return result;
  }

  public findPrevious() {
    const result = this.isSourceMode ? this.source.searchStep(-1) : this.wysiwyg.searchStep(-1);
    postToNative('searchResult', result);
    return result;
  }

  public replaceCurrent(replacement: string) {
    const result = this.isSourceMode
      ? this.source.replaceCurrent(replacement)
      : this.wysiwyg.replaceCurrent(replacement);
    postToNative('searchResult', result);
    return result;
  }

  public replaceAll(replacement: string) {
    const result = this.isSourceMode
      ? this.source.replaceAll(replacement)
      : this.wysiwyg.replaceAll(replacement);
    postToNative('searchResult', result);
    return result;
  }

  public clearFind() {
    this.lastSearch = { query: '', caseSensitive: false, useRegex: false };
    this.wysiwyg.clearSearch();
    this.source.clearSearch();
    postToNative('searchResult', { current: 0, total: 0 });
  }

  public async getStandaloneHtmlAsync(title: string): Promise<string> {
    if (this.isSourceMode) {
      this.wysiwyg.setMarkdown(this.source.getMarkdown());
      // Wait briefly for any Mermaid diagrams to finish async SVG rendering
      await new Promise((resolve) => window.setTimeout(resolve, 400));
    }
    const bodyHtml = await this.wysiwyg.getExportBodyHtml();
    // Collect active stylesheets (theme CSS + KaTeX CSS) for offline standalone export
    let collectedCss = '';
    for (const sheet of Array.from(document.styleSheets)) {
      try {
        for (const rule of Array.from(sheet.cssRules)) {
          collectedCss += rule.cssText + '\n';
        }
      } catch {
        // Ignore cross-origin sheets if any
      }
    }

    const isTw = this.typewriterStage.isEnabled();
    const twModel = this.typewriterStage.getModel();
    const bodyAttrs = isTw
      ? `class="typewriter-mode tw-export" data-tw-model="${twModel}"`
      : '';
    const extraCss = isTw
      ? `
    * { -webkit-print-color-adjust: exact !important; print-color-adjust: exact !important; }
    html, body.typewriter-mode.tw-export {
      overflow: auto !important;
      height: auto !important;
      min-height: 100%;
    }
    body.typewriter-mode.tw-export .export-page {
      width: 720px;
      max-width: calc(100% - 32px);
      margin: 36px auto 56px;
      padding: 52px 62px 64px 72px;
      background-color: var(--tw-paper-bg);
      background-image:
        linear-gradient(90deg, transparent 0, transparent 54px, var(--tw-margin-rule) 54px, var(--tw-margin-rule) 55px, transparent 55px),
        var(--tw-paper-grain);
      background-size: 100% 100%, 180px 180px;
      background-repeat: no-repeat, repeat;
      color: var(--tw-ink);
      font-family: var(--tw-font);
      border: 1px solid var(--tw-paper-edge);
      box-shadow: 0 12px 42px rgba(0, 0, 0, 0.55);
    }
    @media print {
      html, body.typewriter-mode.tw-export {
        background: transparent !important;
        color: var(--tw-ink) !important;
      }
      body.typewriter-mode.tw-export .export-page {
        width: auto !important;
        max-width: none !important;
        margin: 0 !important;
        padding: 0 !important;
        background: transparent !important;
        border: none !important;
        box-shadow: none !important;
      }
    }`
      : `
    body { overflow: auto !important; height: auto !important; }
    .export-page { max-width: 820px; margin: 0 auto; padding: 48px 36px 80px; }`;

    const safeTitle = title.replace(/[<>&"]/g, (c) => ({ '<': '&lt;', '>': '&gt;', '&': '&amp;', '"': '&quot;' }[c] || c));
    return `<!DOCTYPE html>
<html lang="en" data-theme="${this.currentTheme}">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>${safeTitle}</title>
  <style>
${collectedCss}
${extraCss}
  </style>
</head>
<body ${bodyAttrs}>
  <article class="export-page typeitdown-prose">
    ${bodyHtml}
  </article>
</body>
</html>`;
  }
}

window.typeitdown = new TypeitdownBridge();
