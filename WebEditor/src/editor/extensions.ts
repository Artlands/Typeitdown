import { Node, Mark, mergeAttributes, InputRule, Extension } from '@tiptap/core';
import { Plugin, PluginKey } from '@tiptap/pm/state';
import { Decoration, DecorationSet } from '@tiptap/pm/view';
import CodeBlockLowlight from '@tiptap/extension-code-block-lowlight';
import TableCell from '@tiptap/extension-table-cell';
import TableHeader from '@tiptap/extension-table-header';
import Image from '@tiptap/extension-image';
import { common, createLowlight } from 'lowlight';
import katex from 'katex';
import mermaid from 'mermaid';
import { resolveImageSrc } from './markdown';

// Initialize lowlight with common languages (includes swift, ts, js, python, rust, go, sql, bash, json, xml, css, etc.)
export const lowlight = createLowlight(common);

// Initialize mermaid
let mermaidInitialized = false;
let mermaidCounter = 0;

export function configureMermaid(isDark: boolean) {
  mermaid.initialize({
    startOnLoad: false,
    theme: isDark ? 'dark' : 'default',
    securityLevel: 'loose',
    fontFamily: '-apple-system, BlinkMacSystemFont, "SF Pro Text", "Helvetica Neue", sans-serif',
  });
  mermaidInitialized = true;
}

configureMermaid(false);

// ============================================================================
// 1. Block Math ($$ ... $$) with Typora-style live edit & preview
// ============================================================================

export const MathBlock = Node.create({
  name: 'mathBlock',
  group: 'block',
  atom: true,
  selectable: true,
  draggable: true,

  addAttributes() {
    return {
      latex: {
        default: '',
        parseHTML: (el) => el.getAttribute('data-latex') || el.textContent || '',
        renderHTML: (attrs) => ({ 'data-latex': attrs.latex }),
      },
    };
  },

  parseHTML() {
    return [{ tag: 'div[data-type="math-block"]' }];
  },

  renderHTML({ HTMLAttributes }) {
    return ['div', mergeAttributes(HTMLAttributes, { 'data-type': 'math-block', class: 'math-block-node' })];
  },

  addInputRules() {
    return [
      new InputRule({
        find: /^\$\$\s$/,
        handler: ({ state, range }) => {
          const { tr } = state;
          const node = this.type.create({ latex: '' });
          tr.replaceWith(range.from - 1, range.to, node);
        },
      }),
    ];
  },

  addNodeView() {
    return ({ node, getPos, editor }) => {
      const dom = document.createElement('div');
      dom.className = 'math-block-wrapper';
      dom.setAttribute('data-type', 'math-block');

      const editorBox = document.createElement('div');
      editorBox.className = 'math-block-editor hidden';

      const openDelim = document.createElement('div');
      openDelim.className = 'math-delim';
      openDelim.textContent = '$$';

      const textarea = document.createElement('textarea');
      textarea.className = 'math-textarea';
      textarea.placeholder = 'Enter LaTeX equation, e.g. \\int_{-\\infty}^{\\infty} e^{-x^2} dx = \\sqrt{\\pi}';
      textarea.rows = 2;
      textarea.spellcheck = false;

      const closeDelim = document.createElement('div');
      closeDelim.className = 'math-delim';
      closeDelim.textContent = '$$';

      editorBox.appendChild(openDelim);
      editorBox.appendChild(textarea);
      editorBox.appendChild(closeDelim);

      const preview = document.createElement('div');
      preview.className = 'math-block-preview';

      dom.appendChild(editorBox);
      dom.appendChild(preview);

      let currentNode = node;
      let currentLatex = node.attrs.latex || '';
      let isEditing = currentLatex.trim() === '';

      const renderPreview = (latex: string) => {
        if (!latex.trim()) {
          preview.innerHTML = '<span class="math-empty">Empty Math Block (click to edit)</span>';
          return;
        }
        try {
          katex.render(latex, preview, {
            displayMode: true,
            throwOnError: false,
            strict: false,
          });
        } catch (err) {
          preview.textContent = '';
          const errEl = document.createElement('span');
          errEl.className = 'math-error';
          errEl.textContent = String(err);
          preview.appendChild(errEl);
        }
      };

      const autoResize = () => {
        textarea.style.height = 'auto';
        textarea.style.height = `${Math.max(44, textarea.scrollHeight)}px`;
      };

      const setEditing = (editing: boolean) => {
        isEditing = editing;
        if (editing) {
          editorBox.classList.remove('hidden');
          dom.classList.add('is-editing');
          textarea.value = currentLatex;
          autoResize();
          requestAnimationFrame(() => textarea.focus());
        } else {
          editorBox.classList.add('hidden');
          dom.classList.remove('is-editing');
        }
      };

      const commitValue = (val: string) => {
        currentLatex = val;
        renderPreview(val);
        if (typeof getPos === 'function') {
          const pos = getPos();
          if (typeof pos === 'number') {
            editor.view.dispatch(
              editor.view.state.tr.setNodeMarkup(pos, undefined, {
                ...currentNode.attrs,
                latex: val,
              })
            );
          }
        }
      };

      textarea.addEventListener('input', () => {
        autoResize();
        commitValue(textarea.value);
      });

      textarea.addEventListener('keydown', (e) => {
        e.stopPropagation();
        if (e.key === 'Escape' || (e.key === 'Enter' && (e.metaKey || e.ctrlKey))) {
          e.preventDefault();
          setEditing(false);
          editor.commands.focus();
        }
      });

      textarea.addEventListener('blur', () => {
        setTimeout(() => {
          if (document.activeElement !== textarea) {
            setEditing(false);
          }
        }, 120);
      });

      preview.addEventListener('mousedown', (e) => {
        e.preventDefault();
        e.stopPropagation();
      });

      preview.addEventListener('click', (e) => {
        e.stopPropagation();
        setEditing(true);
      });

      renderPreview(currentLatex);
      if (isEditing) {
        setEditing(true);
      }

      return {
        dom,
        ignoreMutation: () => true,
        stopEvent: (event) => {
          const target = event.target as globalThis.Node | null;
          return !!(target && (editorBox.contains(target) || preview.contains(target)));
        },
        update: (updatedNode) => {
          if (updatedNode.type.name !== 'mathBlock') return false;
          currentNode = updatedNode;
          const nextLatex = updatedNode.attrs.latex || '';
          if (nextLatex !== currentLatex) {
            currentLatex = nextLatex;
            if (isEditing && document.activeElement !== textarea) {
              textarea.value = currentLatex;
            }
            renderPreview(currentLatex);
          }
          return true;
        },
      };
    };
  },
});

// ============================================================================
// 2. Inline Math ($...$) with KaTeX + click-to-edit popover
// ============================================================================

export const MathInline = Node.create({
  name: 'mathInline',
  group: 'inline',
  inline: true,
  atom: true,
  selectable: true,

  addAttributes() {
    return {
      latex: {
        default: '',
        parseHTML: (el) => el.getAttribute('data-latex') || el.textContent || '',
        renderHTML: (attrs) => ({ 'data-latex': attrs.latex }),
      },
    };
  },

  parseHTML() {
    return [{ tag: 'span[data-type="math-inline"]' }];
  },

  renderHTML({ HTMLAttributes }) {
    return ['span', mergeAttributes(HTMLAttributes, { 'data-type': 'math-inline', class: 'math-inline-node' })];
  },

  addInputRules() {
    return [
      new InputRule({
        find: /(?<!\$)\$([^$\n]+?)\$$/,
        handler: ({ state, range, match }) => {
          const latex = match[1];
          if (!latex || latex.startsWith(' ') || latex.endsWith(' ')) return;
          const { tr } = state;
          tr.replaceWith(range.from, range.to, this.type.create({ latex }));
        },
      }),
    ];
  },

  addNodeView() {
    return ({ node, getPos, editor }) => {
      const dom = document.createElement('span');
      dom.className = 'math-inline-wrapper';
      dom.setAttribute('data-type', 'math-inline');

      const preview = document.createElement('span');
      preview.className = 'math-inline-preview';
      dom.appendChild(preview);

      let currentNode = node;
      let currentLatex = node.attrs.latex || '';
      let popover: HTMLDivElement | null = null;

      const render = (latex: string) => {
        if (!latex.trim()) {
          preview.textContent = '$?$';
          return;
        }
        try {
          katex.render(latex, preview, {
            displayMode: false,
            throwOnError: false,
            strict: false,
          });
        } catch {
          preview.textContent = `$${latex}$`;
        }
      };

      const closePopover = () => {
        if (popover) {
          popover.remove();
          popover = null;
        }
      };

      const openPopover = () => {
        closePopover();
        popover = document.createElement('div');
        popover.className = 'math-inline-popover';

        const prefix = document.createElement('span');
        prefix.className = 'math-delim-inline';
        prefix.textContent = '$';

        const input = document.createElement('input');
        input.type = 'text';
        input.className = 'math-inline-input';
        input.value = currentLatex;
        input.spellcheck = false;

        const suffix = document.createElement('span');
        suffix.className = 'math-delim-inline';
        suffix.textContent = '$';

        popover.appendChild(prefix);
        popover.appendChild(input);
        popover.appendChild(suffix);
        dom.appendChild(popover);

        input.addEventListener('input', () => {
          currentLatex = input.value;
          render(currentLatex);
          if (typeof getPos === 'function') {
            const pos = getPos();
            if (typeof pos === 'number') {
              editor.view.dispatch(
                editor.view.state.tr.setNodeMarkup(pos, undefined, {
                  ...currentNode.attrs,
                  latex: currentLatex,
                })
              );
            }
          }
        });

        input.addEventListener('keydown', (e) => {
          e.stopPropagation();
          if (e.key === 'Enter' || e.key === 'Escape') {
            e.preventDefault();
            closePopover();
            editor.commands.focus();
          }
        });

        input.addEventListener('blur', () => {
          setTimeout(closePopover, 120);
        });

        requestAnimationFrame(() => {
          input.focus();
          input.select();
        });
      };

      preview.addEventListener('mousedown', (e) => {
        e.preventDefault();
        e.stopPropagation();
      });

      preview.addEventListener('click', (e) => {
        e.stopPropagation();
        openPopover();
      });

      render(currentLatex);

      return {
        dom,
        ignoreMutation: () => true,
        stopEvent: (event) => {
          const target = event.target as globalThis.Node | null;
          return !!(target && (preview.contains(target) || (popover && popover.contains(target))));
        },
        update: (updatedNode) => {
          if (updatedNode.type.name !== 'mathInline') return false;
          currentNode = updatedNode;
          const nextLatex = updatedNode.attrs.latex || '';
          if (nextLatex !== currentLatex) {
            currentLatex = nextLatex;
            render(currentLatex);
          }
          return true;
        },
        destroy: () => {
          closePopover();
        },
      };
    };
  },
});

// ============================================================================
// 3. Enhanced Code Block (Lowlight + Language Selector + Copy + Live Mermaid)
// ============================================================================

const COMMON_LANGUAGES = [
  '', 'plaintext', 'swift', 'typescript', 'javascript', 'python', 'rust', 'go',
  'bash', 'json', 'yaml', 'html', 'css', 'sql', 'c', 'cpp', 'java', 'kotlin',
  'ruby', 'markdown', 'mermaid',
];

export const EnhancedCodeBlock = CodeBlockLowlight.extend({
  addNodeView() {
    return ({ node, getPos, editor }) => {
      const dom = document.createElement('div');
      dom.className = 'code-block-wrapper';

      const header = document.createElement('div');
      header.className = 'code-block-header';
      header.contentEditable = 'false';

      const langSelect = document.createElement('select');
      langSelect.className = 'code-lang-select';
      langSelect.title = 'Code language';

      const populateLanguages = (current: string) => {
        langSelect.innerHTML = '';
        const list = COMMON_LANGUAGES.includes(current) ? COMMON_LANGUAGES : [current, ...COMMON_LANGUAGES];
        for (const lang of list) {
          const opt = document.createElement('option');
          opt.value = lang;
          opt.textContent = lang || 'plain text';
          if (lang === current) opt.selected = true;
          langSelect.appendChild(opt);
        }
      };

      const actions = document.createElement('div');
      actions.className = 'code-block-actions';

      const togglePreviewBtn = document.createElement('button');
      togglePreviewBtn.className = 'code-action-btn hidden';
      togglePreviewBtn.type = 'button';
      togglePreviewBtn.textContent = 'Edit Source';

      const copyBtn = document.createElement('button');
      copyBtn.className = 'code-action-btn';
      copyBtn.type = 'button';
      copyBtn.textContent = 'Copy';

      actions.appendChild(togglePreviewBtn);
      actions.appendChild(copyBtn);
      header.appendChild(langSelect);
      header.appendChild(actions);

      const pre = document.createElement('pre');
      pre.className = 'code-block-pre';
      const code = document.createElement('code');
      pre.appendChild(code);

      const mermaidPreview = document.createElement('div');
      mermaidPreview.className = 'mermaid-preview hidden';
      mermaidPreview.contentEditable = 'false';

      dom.appendChild(header);
      dom.appendChild(pre);
      dom.appendChild(mermaidPreview);

      let currentNode = node;
      let showMermaidSource = false;
      let renderTimer: number | null = null;
      let lastRenderedKey = '';
      let isRendering = false;
      let pendingRender = false;
      let destroyed = false;

      const updateMermaidVisibility = () => {
        const isMermaid = (currentNode.attrs.language || '').toLowerCase() === 'mermaid';
        dom.classList.toggle('is-mermaid', isMermaid);
        if (!isMermaid) {
          mermaidPreview.classList.add('hidden');
          togglePreviewBtn.classList.add('hidden');
          pre.classList.remove('hidden');
          return;
        }
        mermaidPreview.classList.remove('hidden');
        togglePreviewBtn.classList.remove('hidden');
        togglePreviewBtn.textContent = showMermaidSource ? 'Hide Source' : 'Edit Source';
        pre.classList.toggle('hidden', !showMermaidSource);
      };

      const renderMermaid = async (force = false) => {
        if (destroyed) return;
        const isMermaid = (currentNode.attrs.language || '').toLowerCase() === 'mermaid';
        if (!isMermaid) return;
        const src = currentNode.textContent.trim();
        const theme = document.documentElement.getAttribute('data-theme') || 'github';
        const renderKey = `${theme}::${src}`;
        if (!force && renderKey === lastRenderedKey) return;
        if (isRendering) {
          pendingRender = true;
          return;
        }
        if (!src) {
          lastRenderedKey = renderKey;
          mermaidPreview.innerHTML = '<div class="mermaid-empty">Empty Mermaid diagram — click "Edit Source" to add diagram code.</div>';
          return;
        }
        if (!mermaidInitialized) {
          configureMermaid(theme === 'dark');
        }
        isRendering = true;
        try {
          const id = `mermaid-svg-${++mermaidCounter}`;
          const { svg } = await mermaid.render(id, src);
          if (destroyed) return;
          lastRenderedKey = renderKey;
          mermaidPreview.innerHTML = svg;
        } catch (err: any) {
          if (destroyed) return;
          mermaidPreview.textContent = '';
          const errDiv = document.createElement('div');
          errDiv.className = 'mermaid-error';
          errDiv.textContent = `Mermaid syntax error: ${String(err?.message || err)}`;
          mermaidPreview.appendChild(errDiv);
        } finally {
          isRendering = false;
          if (!destroyed && pendingRender) {
            pendingRender = false;
            renderMermaid(true);
          }
        }
      };

      const scheduleMermaidRender = () => {
        if (renderTimer !== null) window.clearTimeout(renderTimer);
        renderTimer = window.setTimeout(() => {
          renderMermaid();
        }, 180);
      };

      // Re-render mermaid when theme changes
      const onThemeChanged = () => {
        if ((currentNode.attrs.language || '').toLowerCase() === 'mermaid') {
          renderMermaid(true);
        }
      };
      window.addEventListener('typeitdown-theme-change', onThemeChanged);

      langSelect.addEventListener('change', () => {
        const nextLang = langSelect.value;
        if (typeof getPos === 'function') {
          const pos = getPos();
          if (typeof pos === 'number') {
            editor.view.dispatch(
              editor.view.state.tr.setNodeMarkup(pos, undefined, {
                ...currentNode.attrs,
                language: nextLang,
              })
            );
          }
        }
      });

      togglePreviewBtn.addEventListener('click', (e) => {
        e.preventDefault();
        e.stopPropagation();
        showMermaidSource = !showMermaidSource;
        updateMermaidVisibility();
      });

      mermaidPreview.addEventListener('dblclick', (e) => {
        e.stopPropagation();
        showMermaidSource = !showMermaidSource;
        updateMermaidVisibility();
      });

      copyBtn.addEventListener('click', async (e) => {
        e.preventDefault();
        e.stopPropagation();
        try {
          await navigator.clipboard.writeText(currentNode.textContent);
          copyBtn.textContent = 'Copied!';
          setTimeout(() => {
            copyBtn.textContent = 'Copy';
          }, 1400);
        } catch {
          // Fallback ignored
        }
      });

      populateLanguages(currentNode.attrs.language || '');
      updateMermaidVisibility();
      if ((currentNode.attrs.language || '').toLowerCase() === 'mermaid') {
        window.setTimeout(() => renderMermaid(), 0);
      }

      return {
        dom,
        contentDOM: code,
        ignoreMutation: (mutation) => {
          return !code.contains(mutation.target);
        },
        stopEvent: (event) => {
          const target = event.target as globalThis.Node | null;
          return !!(target && (header.contains(target) || mermaidPreview.contains(target)));
        },
        update: (updatedNode) => {
          if (updatedNode.type.name !== 'codeBlock') return false;
          const langChanged = updatedNode.attrs.language !== currentNode.attrs.language;
          const textChanged = updatedNode.textContent !== currentNode.textContent;
          currentNode = updatedNode;
          if (langChanged) {
            populateLanguages(currentNode.attrs.language || '');
            updateMermaidVisibility();
          }
          if ((langChanged || textChanged) && (currentNode.attrs.language || '').toLowerCase() === 'mermaid') {
            scheduleMermaidRender();
          }
          return true;
        },
        destroy: () => {
          destroyed = true;
          if (renderTimer !== null) window.clearTimeout(renderTimer);
          window.removeEventListener('typeitdown-theme-change', onThemeChanged);
        },
      };
    };
  },
});

// ============================================================================
// 4. Table Cell / Header with textAlign support
// ============================================================================

const textAlignAttribute = {
  textAlign: {
    default: null,
    parseHTML: (element: HTMLElement) =>
      element.getAttribute('data-align') || element.style.textAlign || null,
    renderHTML: (attributes: Record<string, any>) => {
      if (!attributes.textAlign) return {};
      return {
        'data-align': attributes.textAlign,
        style: `text-align: ${attributes.textAlign}`,
      };
    },
  },
};

export const AlignedTableCell = TableCell.extend({
  addAttributes() {
    return {
      ...this.parent?.(),
      ...textAlignAttribute,
    };
  },
});

export const AlignedTableHeader = TableHeader.extend({
  addAttributes() {
    return {
      ...this.parent?.(),
      ...textAlignAttribute,
    };
  },
});

// ============================================================================
// 5. Enhanced Image preserving rawSrc for local Markdown paths
// ============================================================================

export const EnhancedImage = Image.extend({
  addAttributes() {
    return {
      ...this.parent?.(),
      rawSrc: {
        default: null,
        parseHTML: (el) => el.getAttribute('data-raw-src') || el.getAttribute('src'),
        renderHTML: (attrs) => (attrs.rawSrc ? { 'data-raw-src': attrs.rawSrc } : {}),
      },
      src: {
        default: null,
        parseHTML: (el) => {
          const raw = el.getAttribute('data-raw-src') || el.getAttribute('src') || '';
          return resolveImageSrc(raw);
        },
        renderHTML: (attrs) => ({
          src: resolveImageSrc(attrs.rawSrc || attrs.src || ''),
        }),
      },
    };
  },
});

// ============================================================================
// 6. Focus Mode Active-Block Decoration Plugin
// ============================================================================

const focusModeKey = new PluginKey('focusModeActiveBlock');

export const FocusModeExtension = Extension.create({
  name: 'focusMode',

  addProseMirrorPlugins() {
    return [
      new Plugin({
        key: focusModeKey,
        props: {
          decorations(state) {
            const { $from } = state.selection;
            if ($from.depth === 0) return DecorationSet.empty;
            const topPos = $from.before(1);
            const topNode = state.doc.nodeAt(topPos);
            if (!topNode) return DecorationSet.empty;
            const deco = Decoration.node(topPos, topPos + topNode.nodeSize, {
              class: 'has-focus-block',
            });
            return DecorationSet.create(state.doc, [deco]);
          },
        },
      }),
    ];
  },
});

// ============================================================================
// 8. Typewriter Ribbon Ink Mark (only affects newly typed text!)
// ============================================================================

export const RibbonInkMark = Mark.create({
  name: 'ribbonInk',

  addAttributes() {
    return {
      color: {
        default: 'red',
        parseHTML: (el) => el.getAttribute('data-tw-ink') || 'red',
        renderHTML: (attrs) => ({
          'data-tw-ink': attrs.color,
          class: `tw-ink-${attrs.color}`,
        }),
      },
    };
  },

  parseHTML() {
    return [{ tag: 'span[data-tw-ink]' }];
  },

  renderHTML({ HTMLAttributes }) {
    return ['span', mergeAttributes(HTMLAttributes), 0];
  },
});

// ============================================================================
// 7. Find & Replace Search Decoration Plugin for WYSIWYG
// ============================================================================

export interface SearchState {
  query: string;
  caseSensitive: boolean;
  useRegex: boolean;
  currentIndex: number;
  matches: { from: number; to: number }[];
}

export const searchPluginKey = new PluginKey<SearchState>('typeitdownSearch');

function computeMatches(doc: any, query: string, caseSensitive: boolean, useRegex: boolean): { from: number; to: number }[] {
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
  // Scan per textblock so matches spanning inline marks (bold, italic, links, ribbonInk) are found accurately
  doc.descendants((node: any, pos: number) => {
    if (!node.isTextblock) return;

    let blockText = '';
    const charToPmPos: number[] = [];

    node.descendants((child: any, childOffset: number) => {
      if (child.isText && child.text) {
        const basePos = pos + 1 + childOffset;
        for (let i = 0; i < child.text.length; i++) {
          blockText += child.text[i];
          charToPmPos.push(basePos + i);
        }
      } else if (child.isLeaf && child.nodeSize > 0) {
        // Non-text inline leaf (hardBreak, mathInline, image) acts as a match boundary separator
        blockText += '\uFFFC';
        charToPmPos.push(-1);
      }
    });

    if (!blockText) return false;
    regex.lastIndex = 0;
    let m: RegExpExecArray | null;
    while ((m = regex.exec(blockText)) !== null) {
      if (m[0].length === 0) {
        regex.lastIndex++;
        continue;
      }
      const startIdx = m.index;
      const endIdx = m.index + m[0].length - 1;
      let valid = true;
      for (let i = startIdx; i <= endIdx; i++) {
        if (charToPmPos[i] < 0) {
          valid = false;
          break;
        }
      }
      if (valid) {
        results.push({
          from: charToPmPos[startIdx],
          to: charToPmPos[endIdx] + 1,
        });
      }
    }
    return false;
  });
  return results;
}

export const SearchHighlightExtension = Extension.create({
  name: 'searchHighlight',

  addProseMirrorPlugins() {
    return [
      new Plugin<SearchState>({
        key: searchPluginKey,
        state: {
          init: () => ({
            query: '',
            caseSensitive: false,
            useRegex: false,
            currentIndex: 0,
            matches: [],
          }),
          apply(tr, prev, _oldState, newState) {
            const meta = tr.getMeta(searchPluginKey);
            if (meta) {
              const query = meta.query ?? prev.query;
              const caseSensitive = meta.caseSensitive ?? prev.caseSensitive;
              const useRegex = meta.useRegex ?? prev.useRegex;
              const matches = computeMatches(newState.doc, query, caseSensitive, useRegex);
              let currentIndex = meta.currentIndex ?? prev.currentIndex;
              if (matches.length === 0) {
                currentIndex = 0;
              } else {
                currentIndex = ((currentIndex % matches.length) + matches.length) % matches.length;
              }
              return { query, caseSensitive, useRegex, currentIndex, matches };
            }
            if (tr.docChanged && prev.query) {
              const matches = computeMatches(newState.doc, prev.query, prev.caseSensitive, prev.useRegex);
              const currentIndex = matches.length === 0 ? 0 : Math.min(prev.currentIndex, matches.length - 1);
              return { ...prev, matches, currentIndex };
            }
            return prev;
          },
        },
        props: {
          decorations(state) {
            const searchState = searchPluginKey.getState(state);
            if (!searchState || searchState.matches.length === 0) return DecorationSet.empty;
            const decos = searchState.matches.map((m, idx) =>
              Decoration.inline(m.from, m.to, {
                class: idx === searchState.currentIndex ? 'search-match search-match-current' : 'search-match',
              })
            );
            return DecorationSet.create(state.doc, decos);
          },
        },
      }),
    ];
  },
});
