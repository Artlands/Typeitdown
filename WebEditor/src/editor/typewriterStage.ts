import { TypewriterAudio, type TypewriterSoundProfile } from './typewriterAudio';

export type RibbonInk = 'black' | 'red' | 'sepia';
export type TypewriterModelId = TypewriterSoundProfile;

const MODEL_BRAND_NAMES: Record<TypewriterModelId, string> = {
  classic: 'TYPEITDOWN',
  valentine: 'VALENTINE',
  brass: 'ROYAL NO. 5',
};

const MODEL_ORDER: TypewriterModelId[] = ['classic', 'valentine', 'brass'];

export type VirtualKeyAction =
  | { type: 'text'; text: string }
  | { type: 'enter' }
  | { type: 'backspace' }
  | { type: 'tab' };

export interface TypewriterStageCallbacks {
  onRibbonChange?: (ink: RibbonInk) => void;
  onModelChange?: (model: TypewriterModelId) => void;
  onVirtualKey?: (action: VirtualKeyAction) => void;
  onLayoutChange?: () => void;
  onPaperRoll?: (deltaY: number) => void;
}

interface KeySpec {
  code: string;
  label: string;
  sub?: string;
  char?: string;
  wide?: 'tab' | 'caps' | 'shift' | 'back' | 'return' | 'space';
}

const KEYBOARD_ROWS: KeySpec[][] = [
  [
    { code: 'Digit1', label: '1', sub: '!', char: '1' },
    { code: 'Digit2', label: '2', sub: '@', char: '2' },
    { code: 'Digit3', label: '3', sub: '#', char: '3' },
    { code: 'Digit4', label: '4', sub: '$', char: '4' },
    { code: 'Digit5', label: '5', sub: '%', char: '5' },
    { code: 'Digit6', label: '6', sub: '^', char: '6' },
    { code: 'Digit7', label: '7', sub: '&', char: '7' },
    { code: 'Digit8', label: '8', sub: '*', char: '8' },
    { code: 'Digit9', label: '9', sub: '(', char: '9' },
    { code: 'Digit0', label: '0', sub: ')', char: '0' },
    { code: 'Minus', label: '-', sub: '_', char: '-' },
    { code: 'Equal', label: '=', sub: '+', char: '=' },
    { code: 'Backspace', label: '⌫', wide: 'back' },
  ],
  [
    { code: 'Tab', label: 'TAB', wide: 'tab' },
    { code: 'KeyQ', label: 'Q', char: 'q' },
    { code: 'KeyW', label: 'W', char: 'w' },
    { code: 'KeyE', label: 'E', char: 'e' },
    { code: 'KeyR', label: 'R', char: 'r' },
    { code: 'KeyT', label: 'T', char: 't' },
    { code: 'KeyY', label: 'Y', char: 'y' },
    { code: 'KeyU', label: 'U', char: 'u' },
    { code: 'KeyI', label: 'I', char: 'i' },
    { code: 'KeyO', label: 'O', char: 'o' },
    { code: 'KeyP', label: 'P', char: 'p' },
    { code: 'BracketLeft', label: '[', char: '[' },
    { code: 'BracketRight', label: ']', char: ']' },
  ],
  [
    { code: 'CapsLock', label: 'LOCK', wide: 'caps' },
    { code: 'KeyA', label: 'A', char: 'a' },
    { code: 'KeyS', label: 'S', char: 's' },
    { code: 'KeyD', label: 'D', char: 'd' },
    { code: 'KeyF', label: 'F', char: 'f' },
    { code: 'KeyG', label: 'G', char: 'g' },
    { code: 'KeyH', label: 'H', char: 'h' },
    { code: 'KeyJ', label: 'J', char: 'j' },
    { code: 'KeyK', label: 'K', char: 'k' },
    { code: 'KeyL', label: 'L', char: 'l' },
    { code: 'Semicolon', label: ';', sub: ':', char: ';' },
    { code: 'Quote', label: "'", sub: '"', char: "'" },
    { code: 'Enter', label: 'RETURN', wide: 'return' },
  ],
  [
    { code: 'ShiftLeft', label: 'SHIFT', wide: 'shift' },
    { code: 'KeyZ', label: 'Z', char: 'z' },
    { code: 'KeyX', label: 'X', char: 'x' },
    { code: 'KeyC', label: 'C', char: 'c' },
    { code: 'KeyV', label: 'V', char: 'v' },
    { code: 'KeyB', label: 'B', char: 'b' },
    { code: 'KeyN', label: 'N', char: 'n' },
    { code: 'KeyM', label: 'M', char: 'm' },
    { code: 'Comma', label: ',', sub: '<', char: ',' },
    { code: 'Period', label: '.', sub: '>', char: '.' },
    { code: 'Slash', label: '/', sub: '?', char: '/' },
    { code: 'ShiftRight', label: 'SHIFT', wide: 'shift' },
  ],
];

/**
 * Manages the physical mechanical typewriter simulation:
 * - Curved chrome carriage return lever, rubber platen cylinder & graduated paper-bail scale
 * - Tracking ribbon vibrator with visible black/red cloth ribbon
 * - Semicircular SVG fan of steel typebars with animated striker arm
 * - Rotating left & right ink ribbon spools
 * - Interactive 4-row staggered round chrome-rimmed mechanical keyboard synced with physical keystrokes
 * - Offline procedural Web Audio mechanical sounds
 */
export class TypewriterStageController {
  private stageEl: HTMLElement;
  private backdropEl: HTMLElement | null;
  private drapeLightEl: HTMLElement | null;
  private typeGuideEl: HTMLElement;
  private rulerTicksEl: HTMLElement;
  private brandPlateEl: HTMLElement;
  private brandNameEl: HTMLElement;
  private readoutEl: HTMLElement;
  private soundBtnEl: HTMLButtonElement;
  private soundLabelEl: HTMLElement;
  private keysBtnEl: HTMLButtonElement;
  private returnLeverEl: HTMLElement;
  private knobLeftEl: HTMLElement;
  private knobRightEl: HTMLElement;
  private knobKnurlEls: HTMLElement[] = [];
  private knobCollarEls: HTMLElement[] = [];
  private platenGrainEl: HTMLElement | null = null;
  private bailRollerKnurlEls: HTMLElement[] = [];
  private spoolLeftEl: HTMLElement;
  private spoolRightEl: HTMLElement;
  private typebarsRestEl: SVGGElement;
  private keyboardEl: HTMLElement;

  private audio = new TypewriterAudio();
  private callbacks: TypewriterStageCallbacks;
  private keyMap = new Map<string, HTMLButtonElement>();
  private keyBarIndexMap = new Map<string, number>();
  private typebarEls: SVGGElement[] = [];
  private typebarAngles: number[] = [];
  private typebarTimers = new Map<number, number>();

  private enabled = false;
  private showKeys = true;
  private editorZoom = 1.0;
  private noteInset = 0;
  private currentRibbon: RibbonInk = 'black';
  private currentModel: TypewriterModelId = 'classic';
  private shiftArmed = false;
  private capsLocked = false;
  private spoolAngle = 0;
  private platenScrollPx = 0;
  private lastScrollTop = 0;
  private ratchetAccumPx = 0;
  private lastRatchetTime = 0;
  private lastReadout = '';
  private lastGuideX = Number.NaN;
  private strikeTimer: number | null = null;
  private returnTimer: number | null = null;
  private lastMarginBellLine = -1;

  constructor(callbacks: TypewriterStageCallbacks = {}) {
    this.callbacks = callbacks;
    this.stageEl = document.getElementById('typewriter-stage')!;
    this.backdropEl = document.getElementById('tw-platen-backdrop');
    this.drapeLightEl = document.getElementById('tw-paper-drape-light');
    this.typeGuideEl = document.getElementById('tw-type-guide')!;
    this.rulerTicksEl = document.getElementById('tw-ruler-ticks')!;
    this.brandPlateEl = document.getElementById('tw-brand-plate')!;
    this.brandNameEl = document.getElementById('tw-brand-name')!;
    this.readoutEl = document.getElementById('tw-carriage-readout')!;
    this.soundBtnEl = document.getElementById('tw-sound-toggle') as HTMLButtonElement;
    this.soundLabelEl = document.getElementById('tw-sound-label')!;
    this.keysBtnEl = document.getElementById('tw-keys-toggle') as HTMLButtonElement;
    this.returnLeverEl = document.getElementById('tw-return-lever')!;
    this.knobLeftEl = document.getElementById('tw-knob-left')!;
    this.knobRightEl = document.getElementById('tw-knob-right')!;
    this.knobKnurlEls = Array.from(this.stageEl.querySelectorAll<HTMLElement>('.tw-knob-knurl'));
    this.knobCollarEls = Array.from(this.stageEl.querySelectorAll<HTMLElement>('.tw-knob-collar'));
    this.platenGrainEl = document.querySelector<HTMLElement>('.tw-platen-rubber-grain');
    this.bailRollerKnurlEls = Array.from(this.stageEl.querySelectorAll<HTMLElement>('.tw-bail-roller-knurl'));
    this.spoolLeftEl = document.getElementById('tw-spool-left')!;
    this.spoolRightEl = document.getElementById('tw-spool-right')!;
    this.typebarsRestEl = document.getElementById('tw-typebars-rest') as unknown as SVGGElement;
    this.keyboardEl = document.getElementById('tw-keyboard')!;

    this.buildRulerTicks();
    this.buildTypebarBasket();
    this.buildKeyboard();
    this.bindControls();
    this.bindPlatenKnobs();
    this.bindKeystrokes();
  }

  private buildRulerTicks() {
    this.rulerTicksEl.innerHTML = '';
    for (let col = 0; col <= 72; col++) {
      const tick = document.createElement('span');
      if (col % 10 === 0) {
        tick.className = 'tw-tick tw-tick-major';
        tick.setAttribute('data-num', String(col));
      } else if (col % 5 === 0) {
        tick.className = 'tw-tick tw-tick-mid';
      } else {
        tick.className = 'tw-tick';
      }
      this.rulerTicksEl.appendChild(tick);
    }
  }

  private buildTypebarBasket() {
    const ns = 'http://www.w3.org/2000/svg';
    this.typebarsRestEl.innerHTML = '';
    this.typebarEls = [];
    this.typebarAngles = [];
    this.typebarTimers.forEach((id) => window.clearTimeout(id));
    this.typebarTimers.clear();

    const count = 33;
    const cx = 130;
    const cy = 68;
    const r1 = 26;
    const r2 = 55;

    for (let i = 0; i < count; i++) {
      const t = i / (count - 1); // 0..1
      const angleDeg = -80 + t * 160;

      // Each typebar is its own pivotable SVG group centered at (cx, cy) and rotated to its resting slot
      const g = document.createElementNS(ns, 'g');
      g.setAttribute('class', 'tw-bar');
      g.setAttribute('data-bar-idx', String(i));
      g.style.transform = `rotate(${angleDeg.toFixed(1)}deg)`;

      // Subtle cast shadow under the steel typebar
      const shadow = document.createElementNS(ns, 'line');
      shadow.setAttribute('x1', String(cx));
      shadow.setAttribute('y1', String(cy - r1 + 1.2));
      shadow.setAttribute('x2', String(cx));
      shadow.setAttribute('y2', String(cy - r2 + 1.2));
      shadow.setAttribute('stroke', 'rgba(0,0,0,0.62)');
      shadow.setAttribute('stroke-width', '2.6');
      shadow.setAttribute('stroke-linecap', 'round');
      g.appendChild(shadow);

      // Machined steel typebar shank
      const line = document.createElementNS(ns, 'line');
      line.setAttribute('x1', String(cx));
      line.setAttribute('y1', String(cy - r1));
      line.setAttribute('x2', String(cx));
      line.setAttribute('y2', String(cy - r2));
      const tone = i % 3 === 0 ? '#b2ada4' : i % 2 === 0 ? '#8c877f' : '#6b665f';
      line.setAttribute('stroke', tone);
      line.setAttribute('stroke-width', '1.85');
      line.setAttribute('stroke-linecap', 'round');
      g.appendChild(line);

      // Forged rectangular dual-case type slug resting on the curved felt pad
      const slugY = cy - (r2 + 2.5);
      const slug = document.createElementNS(ns, 'rect');
      slug.setAttribute('x', (cx - 2.4).toFixed(1));
      slug.setAttribute('y', (slugY - 3.6).toFixed(1));
      slug.setAttribute('width', '4.8');
      slug.setAttribute('height', '7.2');
      slug.setAttribute('rx', '0.9');
      slug.setAttribute('fill', i % 2 === 0 ? '#d8d2c7' : '#bab3a8');
      slug.setAttribute('stroke', '#3a3732');
      slug.setAttribute('stroke-width', '0.6');
      g.appendChild(slug);

      this.typebarsRestEl.appendChild(g);
      this.typebarEls.push(g);
      this.typebarAngles.push(angleDeg);
    }
  }

  private buildKeyboard() {
    this.keyboardEl.innerHTML = '';
    this.keyMap.clear();
    this.keyBarIndexMap.clear();
    const totalBars = Math.max(1, this.typebarEls.length);

    KEYBOARD_ROWS.forEach((row, rowIdx) => {
      const rowEl = document.createElement('div');
      rowEl.className = `tw-key-row tw-key-row-${rowIdx}`;

      row.forEach((spec, colIdx) => {
        const btn = document.createElement('button');
        btn.type = 'button';
        btn.className = 'tw-key';
        if (spec.wide) {
          btn.classList.add(`tw-key-${spec.wide}`);
        }
        btn.setAttribute('data-code', spec.code);
        btn.setAttribute('tabindex', '-1');

        if (spec.sub) {
          const sub = document.createElement('span');
          sub.className = 'tw-key-sub';
          sub.textContent = spec.sub;
          btn.appendChild(sub);
        }
        const main = document.createElement('span');
        main.className = 'tw-key-main';
        main.textContent = spec.label;
        btn.appendChild(main);

        // Map each key geographically to its own distinct typebar slot (0..32) across the fan,
        // with subtle row staggering so vertically stacked keys (e.g. Q / A / Z) trigger adjacent bars.
        const normX = row.length > 1 ? colIdx / (row.length - 1) : 0.5;
        const rowShift = (rowIdx - 1.5) * 0.7;
        const barIdx = Math.max(0, Math.min(totalBars - 1, Math.round(normX * (totalBars - 1) + rowShift)));
        this.keyBarIndexMap.set(spec.code, barIdx);

        // Allow clicking keys directly with mouse without stealing editor focus
        btn.addEventListener('mousedown', (e) => {
          e.preventDefault();
          if (spec.code === 'ShiftLeft' || spec.code === 'ShiftRight') {
            this.shiftArmed = !this.shiftArmed;
            this.updateModifierVisuals();
            this.audio.playBackspace();
            return;
          }
          if (spec.code === 'CapsLock') {
            this.capsLocked = !this.capsLocked;
            this.updateModifierVisuals();
            this.audio.playBackspace();
            return;
          }
          this.pressVisualKey(spec.code, 130);
          if (spec.code === 'Enter') {
            this.audio.playCarriageReturn();
            this.triggerStrikeVisual(true, -1);
            this.lastMarginBellLine = -1;
            this.dispatchVirtualKey({ type: 'enter' });
          } else if (spec.code === 'Backspace') {
            this.audio.playBackspace();
            this.advanceSpools(-10);
            this.dispatchVirtualKey({ type: 'backspace' });
          } else if (spec.code === 'Tab') {
            this.audio.playKeystrike();
            this.triggerStrikeVisual(false, this.resolveBarIndex(spec.code, '\t'));
            this.dispatchVirtualKey({ type: 'tab' });
          } else if (spec.char) {
            this.audio.playKeystrike();
            this.triggerStrikeVisual(false, this.resolveBarIndex(spec.code, spec.char));
            const ch = this.resolveVirtualChar(spec);
            this.dispatchVirtualKey({ type: 'text', text: ch });
            if (this.shiftArmed) {
              this.shiftArmed = false;
              this.updateModifierVisuals();
            }
          }
        });

        rowEl.appendChild(btn);
        this.keyMap.set(spec.code, btn);
      });

      this.keyboardEl.appendChild(rowEl);
    });

    // Sculpted Spacebar Row
    const spaceRow = document.createElement('div');
    spaceRow.className = 'tw-key-row tw-key-row-space';
    const spaceBtn = document.createElement('button');
    spaceBtn.type = 'button';
    spaceBtn.className = 'tw-key tw-key-space';
    spaceBtn.setAttribute('data-code', 'Space');
    spaceBtn.setAttribute('tabindex', '-1');
    spaceBtn.addEventListener('mousedown', (e) => {
      e.preventDefault();
      this.pressVisualKey('Space', 130);
      this.audio.playSpacebar();
      this.advanceSpools(14);
      this.dispatchVirtualKey({ type: 'text', text: ' ' });
    });
    spaceRow.appendChild(spaceBtn);
    this.keyboardEl.appendChild(spaceRow);
    this.keyMap.set('Space', spaceBtn);
  }

  private bindControls() {
    try {
      const savedSound = localStorage.getItem('typeitdown.tw.sound');
      if (savedSound === 'off') {
        this.audio.enabled = false;
        this.updateSoundUI();
      }
      const savedRibbon = localStorage.getItem('typeitdown.tw.ribbon') as RibbonInk | null;
      if (savedRibbon && ['black', 'red', 'sepia'].includes(savedRibbon)) {
        this.setRibbon(savedRibbon);
      }
      const savedKeys = localStorage.getItem('typeitdown.tw.keys');
      if (savedKeys === 'off') {
        this.showKeys = false;
        this.updateKeysUI();
      }
      const savedModel = localStorage.getItem('typeitdown.tw.model') as TypewriterModelId | null;
      if (savedModel && MODEL_ORDER.includes(savedModel)) {
        this.setModel(savedModel, false);
      } else {
        this.setModel('classic', false);
      }
    } catch {
      this.setModel('classic', false);
    }

    // Keep focus in editor when toggling mechanical switches
    this.soundBtnEl.addEventListener('mousedown', (e) => e.preventDefault());
    this.soundBtnEl.addEventListener('click', (e) => {
      e.preventDefault();
      e.stopPropagation();
      this.audio.enabled = !this.audio.enabled;
      this.updateSoundUI();
      try {
        localStorage.setItem('typeitdown.tw.sound', this.audio.enabled ? 'on' : 'off');
      } catch {}
      if (this.audio.enabled) {
        this.audio.playKeystrike();
      }
    });

    this.keysBtnEl.addEventListener('mousedown', (e) => e.preventDefault());
    this.keysBtnEl.addEventListener('click', (e) => {
      e.preventDefault();
      e.stopPropagation();
      this.showKeys = !this.showKeys;
      this.updateKeysUI();
      try {
        localStorage.setItem('typeitdown.tw.keys', this.showKeys ? 'on' : 'off');
      } catch {}
      this.audio.playBackspace();
    });

    this.returnLeverEl.addEventListener('mousedown', (e) => {
      e.preventDefault();
      this.audio.playCarriageReturn();
      this.triggerStrikeVisual(true, -1);
      this.lastMarginBellLine = -1;
      this.dispatchVirtualKey({ type: 'enter' });
    });

    this.stageEl.querySelectorAll<HTMLButtonElement>('button[data-tw-ribbon]').forEach((btn) => {
      // Keep focus in editor so user can keep typing immediately after flipping ribbon lever
      btn.addEventListener('mousedown', (e) => {
        e.preventDefault();
      });
      btn.addEventListener('click', (e) => {
        e.preventDefault();
        e.stopPropagation();
        const ink = btn.getAttribute('data-tw-ribbon') as RibbonInk;
        if (ink) {
          this.setRibbon(ink);
          this.audio.playBackspace();
        }
      });
    });

    // Typewriter model swatches (Classic Enamel / Valentine Red / Royal Brass)
    this.stageEl.querySelectorAll<HTMLButtonElement>('button[data-tw-model]').forEach((btn) => {
      btn.addEventListener('mousedown', (e) => e.preventDefault());
      btn.addEventListener('click', (e) => {
        e.preventDefault();
        e.stopPropagation();
        const model = btn.getAttribute('data-tw-model') as TypewriterModelId;
        if (model && MODEL_ORDER.includes(model)) {
          this.setModel(model, true);
          this.audio.playKeystrike();
        }
      });
    });

    // Clicking the brand nameplate cycles models cleanly
    this.brandPlateEl.addEventListener('mousedown', (e) => e.preventDefault());
    this.brandPlateEl.addEventListener('click', (e) => {
      e.preventDefault();
      e.stopPropagation();
      const nextIdx = (MODEL_ORDER.indexOf(this.currentModel) + 1) % MODEL_ORDER.length;
      this.setModel(MODEL_ORDER[nextIdx], true);
      this.audio.playKeystrike();
    });
  }

  /**
   * Make the left & right knurled platen knobs interactive:
   * dragging vertically or scrolling over either knob turns the platen and feeds the paper.
   */
  private bindPlatenKnobs() {
    const knobs = [this.knobLeftEl, this.knobRightEl].filter(Boolean);
    knobs.forEach((knob) => {
      knob.addEventListener('mousedown', (e) => {
        if (e.button !== 0) return;
        e.preventDefault();
        e.stopPropagation();
        let lastY = e.clientY;
        knob.classList.add('is-dragging');

        const onMove = (ev: MouseEvent) => {
          const dy = ev.clientY - lastY;
          lastY = ev.clientY;
          if (Math.abs(dy) > 0.2) {
            // Pulling the front of the knob down feeds paper downward (scrolls up); pushing up feeds paper up (scrolls down)
            this.callbacks.onPaperRoll?.(-dy * 2.2);
          }
        };
        const onUp = () => {
          knob.classList.remove('is-dragging');
          window.removeEventListener('mousemove', onMove, true);
          window.removeEventListener('mouseup', onUp, true);
          window.removeEventListener('blur', onUp);
        };

        window.addEventListener('mousemove', onMove, true);
        window.addEventListener('mouseup', onUp, true);
        window.addEventListener('blur', onUp);
      });

      knob.addEventListener(
        'wheel',
        (e) => {
          if (!this.enabled) return;
          e.preventDefault();
          this.callbacks.onPaperRoll?.(e.deltaY);
        },
        { passive: false }
      );
    });
  }

  /**
   * Syncs the knurled platen knobs, rubber roller micro-grain, and paper-bail rollers
   * directly to the paper's scroll offset using isolated GPU translate3d transforms on
   * leaf clipped strips (zero style recalc or repaint on the typewriter body or keys).
   */
  public syncPaperScroll(scrollTop: number, playAudio = true) {
    if (!this.enabled) return;
    const delta = scrollTop - this.lastScrollTop;
    this.lastScrollTop = scrollTop;
    if (Math.abs(delta) < 0.25) return;

    // Paper scrolling down (positive delta) moves paper UP out of the roller,
    // so the front face of the platen cylinder & knurled knobs roll UPWARD.
    this.platenScrollPx -= delta * 0.72;

    const knobMod = (((this.platenScrollPx % 6) + 6) % 6);
    const knobTransform = `translate3d(0, ${knobMod.toFixed(2)}px, 0)`;
    for (let i = 0; i < this.knobKnurlEls.length; i++) {
      this.knobKnurlEls[i].style.transform = knobTransform;
    }
    for (let i = 0; i < this.knobCollarEls.length; i++) {
      this.knobCollarEls[i].style.transform = knobTransform;
    }

    if (this.platenGrainEl) {
      const grainMod = (((this.platenScrollPx % 5) + 5) % 5);
      this.platenGrainEl.style.transform = `translate3d(0, ${grainMod.toFixed(2)}px, 0)`;
    }

    const bailMod = ((((-this.platenScrollPx * 0.85) % 4) + 4) % 4);
    const bailTransform = `translate3d(0, ${bailMod.toFixed(2)}px, 0)`;
    for (let i = 0; i < this.bailRollerKnurlEls.length; i++) {
      this.bailRollerKnurlEls[i].style.transform = bailTransform;
    }

    if (playAudio && this.audio.enabled) {
      this.ratchetAccumPx += Math.abs(delta);
      const now = performance.now();
      if (this.ratchetAccumPx >= 28 && now - this.lastRatchetTime >= 48) {
        this.ratchetAccumPx = this.ratchetAccumPx % 28;
        this.lastRatchetTime = now;
        this.audio.playPlatenTick(delta > 0 ? 1 : -1);
      }
    }
  }

  public resetScrollAnchor(scrollTop: number) {
    this.lastScrollTop = scrollTop;
    this.ratchetAccumPx = 0;
  }

  private resolveVirtualChar(spec: KeySpec): string {
    const ch = spec.char || '';
    if (!ch) return '';
    if (/^[a-z]$/.test(ch)) {
      const upper = this.shiftArmed !== this.capsLocked;
      return upper ? ch.toUpperCase() : ch;
    }
    if (this.shiftArmed && spec.sub) {
      return spec.sub;
    }
    if (this.shiftArmed) {
      if (ch === '[') return '{';
      if (ch === ']') return '}';
    }
    return ch;
  }

  private updateModifierVisuals() {
    this.keyMap.get('ShiftLeft')?.classList.toggle('is-latched', this.shiftArmed);
    this.keyMap.get('ShiftRight')?.classList.toggle('is-latched', this.shiftArmed);
    this.keyMap.get('CapsLock')?.classList.toggle('is-latched', this.capsLocked);
  }

  private dispatchVirtualKey(action: VirtualKeyAction) {
    if (this.callbacks.onVirtualKey) {
      this.callbacks.onVirtualKey(action);
      return;
    }
    if (action.type === 'enter') document.execCommand('insertLineBreak');
    else if (action.type === 'backspace') document.execCommand('delete');
    else if (action.type === 'tab') document.execCommand('insertText', false, '  ');
    else if (action.type === 'text') document.execCommand('insertText', false, action.text);
  }

  private updateSoundUI() {
    this.soundBtnEl.classList.toggle('is-on', this.audio.enabled);
    this.soundLabelEl.textContent = this.audio.enabled ? 'SOUND' : 'MUTED';
  }

  private updateKeysUI() {
    this.keysBtnEl.classList.toggle('is-on', this.showKeys);
    document.body.classList.toggle('tw-compact', this.enabled && !this.showKeys);
    this.updateMachineZoom();
    if (this.enabled) {
      requestAnimationFrame(() => this.callbacks.onLayoutChange?.());
    }
  }

  public setZoom(scale: number) {
    this.editorZoom = Math.max(0.7, Math.min(2.0, scale));
    this.updateMachineZoom();
  }

  public setNoteInset(px: number) {
    this.noteInset = Math.max(0, px);
    this.updateMachineZoom();
  }

  public updateMachineZoom() {
    const fullHeight = window.innerHeight <= 620 ? 274 : 312;
    const baseHeight = this.showKeys ? fullHeight : 120;
    const baseWidth = 868;
    const availableWidth = Math.max(360, window.innerWidth - (this.enabled ? this.noteInset : 0) - 4);
    const maxHeightScale = Math.max(0.65, (window.innerHeight * 0.52) / baseHeight);
    const maxWidthScale = Math.max(0.65, availableWidth / baseWidth);
    let effective = Math.max(0.65, Math.min(this.editorZoom, maxHeightScale, maxWidthScale));
    if (Math.abs(effective - 1) < 0.012 && availableWidth >= baseWidth - 4) {
      effective = 1;
    }
    document.body.style.setProperty('--tw-zoom', effective.toFixed(4));
  }

  /**
   * Updates display-density styling and refreshes typewriter geometry when the
   * window moves between monitors with different backing scale factors (e.g., 2x Retina <-> 1x external).
   */
  public refreshDisplayMetrics() {
    const dpr = window.devicePixelRatio || 1;
    document.documentElement.classList.toggle('low-dpi', dpr < 1.5);
    this.updateMachineZoom();
    this.lastGuideX = Number.NaN;
    if (this.enabled) {
      // Force WebKit to discard any stale offscreen tile cache after a backingScaleFactor change
      this.stageEl.style.visibility = 'hidden';
      if (this.backdropEl) this.backdropEl.style.visibility = 'hidden';
      void this.stageEl.offsetHeight;
      this.stageEl.style.visibility = '';
      if (this.backdropEl) this.backdropEl.style.visibility = '';
    }
  }

  public getRibbon(): RibbonInk {
    return this.currentRibbon;
  }

  public setRibbon(ink: RibbonInk) {
    this.currentRibbon = ink;
    document.body.setAttribute('data-tw-ribbon', ink);
    this.stageEl.querySelectorAll<HTMLButtonElement>('button[data-tw-ribbon]').forEach((btn) => {
      btn.classList.toggle('is-active', btn.getAttribute('data-tw-ribbon') === ink);
    });
    this.callbacks.onRibbonChange?.(ink);
    try {
      localStorage.setItem('typeitdown.tw.ribbon', ink);
    } catch {}
  }

  public isEnabled(): boolean {
    return this.enabled;
  }

  public getModel(): TypewriterModelId {
    return this.currentModel;
  }

  public setModel(model: TypewriterModelId, notify = false) {
    this.currentModel = model;
    document.body.setAttribute('data-tw-model', model);
    this.audio.setProfile(model);
    if (this.brandNameEl) {
      this.brandNameEl.textContent = MODEL_BRAND_NAMES[model];
    }
    this.stageEl.querySelectorAll<HTMLButtonElement>('button[data-tw-model]').forEach((btn) => {
      btn.classList.toggle('is-active', btn.getAttribute('data-tw-model') === model);
    });
    try {
      localStorage.setItem('typeitdown.tw.model', model);
    } catch {}
    if (notify) {
      this.callbacks.onModelChange?.(model);
    }
  }

  public setEnabled(enabled: boolean) {
    this.enabled = enabled;
    document.body.classList.toggle('typewriter-mode', enabled);
    document.body.classList.toggle('tw-compact', enabled && !this.showKeys);
    document.body.setAttribute('data-tw-ribbon', this.currentRibbon);
    document.body.setAttribute('data-tw-model', this.currentModel);
    this.stageEl.classList.toggle('hidden', !enabled);
    this.stageEl.setAttribute('aria-hidden', enabled ? 'false' : 'true');
    if (this.backdropEl) {
      this.backdropEl.classList.toggle('hidden', !enabled);
      this.backdropEl.setAttribute('aria-hidden', enabled ? 'false' : 'true');
    }
    if (this.drapeLightEl) {
      this.drapeLightEl.classList.toggle('hidden', !enabled);
      this.drapeLightEl.setAttribute('aria-hidden', enabled ? 'false' : 'true');
    }
    if (enabled) {
      this.lastMarginBellLine = -1;
      this.updateMachineZoom();
    }
  }

  public updateCarriagePosition(clientX: number | null, column: number, line: number) {
    if (!this.enabled) return;

    const colStr = String(Math.max(1, column)).padStart(2, '0');
    const lineStr = String(Math.max(1, line)).padStart(2, '0');
    const nextReadout = `COL ${colStr} · LN ${lineStr}`;
    if (nextReadout !== this.lastReadout) {
      this.lastReadout = nextReadout;
      this.readoutEl.textContent = nextReadout;
    }

    if (column >= 66 && column <= 70 && this.lastMarginBellLine !== line) {
      this.lastMarginBellLine = line;
      this.audio.playMarginBell();
    }

    if (clientX !== null && Number.isFinite(clientX)) {
      const track = this.typeGuideEl.parentElement;
      if (track) {
        const rect = track.getBoundingClientRect();
        const layoutWidth = track.offsetWidth;
        if (rect.width > 0 && layoutWidth > 0) {
          // Convert visual viewport delta into the zoomed track's local CSS coordinates
          const scale = rect.width / layoutWidth;
          const localX = (clientX - rect.left) / scale;
          const clampedX = Math.max(8, Math.min(layoutWidth - 8, localX));
          if (!Number.isFinite(this.lastGuideX) || Math.abs(clampedX - this.lastGuideX) > 0.25) {
            this.lastGuideX = clampedX;
            this.typeGuideEl.style.left = `${clampedX.toFixed(1)}px`;
          }
        }
      }
    }
  }

  private advanceSpools(delta = 18) {
    this.spoolAngle = (this.spoolAngle + delta) % 360;
    const rot = `rotate(${this.spoolAngle}deg)`;
    this.spoolLeftEl.style.transform = rot;
    this.spoolRightEl.style.transform = rot;
  }

  private pressVisualKey(code: string, autoReleaseMs?: number) {
    const btn = this.keyMap.get(code);
    if (!btn) return;
    btn.classList.add('is-pressed');
    if (autoReleaseMs !== undefined) {
      window.setTimeout(() => btn.classList.remove('is-pressed'), autoReleaseMs);
    }
  }

  private releaseVisualKey(code: string) {
    const btn = this.keyMap.get(code);
    if (btn) btn.classList.remove('is-pressed');
  }

  private resolveBarIndex(code: string, key = ''): number {
    const mapped = this.keyBarIndexMap.get(code);
    if (mapped !== undefined) return mapped;
    // Fallback deterministic slot across the fan for any non-QWERTY/IME/symbol key
    const total = this.typebarEls.length || 33;
    const seed = key ? key.charCodeAt(0) : code.length;
    return Math.abs(seed * 7) % total;
  }

  private swingTypebar(barIndex: number) {
    const barEl = this.typebarEls[barIndex];
    const restAngle = this.typebarAngles[barIndex];
    if (!barEl || restAngle === undefined) return;

    const prevTimer = this.typebarTimers.get(barIndex);
    if (prevTimer !== undefined) {
      window.clearTimeout(prevTimer);
      this.typebarTimers.delete(barIndex);
    }

    // Bring active typebar to front of SVG paint order so it swings cleanly over resting neighbors
    this.typebarsRestEl.appendChild(barEl);

    // Swing this specific bar inward & upward from its resting fan angle toward the platen impact zone
    const impactAngle = restAngle * 0.16;
    barEl.classList.add('is-striking');
    barEl.style.transform = `rotate(${impactAngle.toFixed(1)}deg) translateY(-26.5%) scaleY(1.26)`;

    const timerId = window.setTimeout(() => {
      this.typebarTimers.delete(barIndex);
      barEl.style.transform = `rotate(${restAngle.toFixed(1)}deg)`;
      barEl.classList.remove('is-striking');
    }, 90);
    this.typebarTimers.set(barIndex, timerId);
  }

  private triggerStrikeVisual(isCarriageReturn = false, barIndex = -1) {
    this.advanceSpools(isCarriageReturn ? 42 : 18);

    // Animate ribbon vibrator lifting up
    this.typeGuideEl.classList.remove('is-striking');
    void this.typeGuideEl.offsetWidth;
    this.typeGuideEl.classList.add('is-striking');

    // Physically lift and swing the key's specific forged steel typebar out of its fan slot
    if (!isCarriageReturn && barIndex >= 0) {
      this.swingTypebar(barIndex);
    }

    if (this.strikeTimer !== null) window.clearTimeout(this.strikeTimer);
    this.strikeTimer = window.setTimeout(() => {
      this.typeGuideEl.classList.remove('is-striking');
    }, 95);

    if (isCarriageReturn) {
      this.returnLeverEl.classList.remove('is-pulling');
      void this.returnLeverEl.offsetWidth;
      this.returnLeverEl.classList.add('is-pulling');

      this.stageEl.classList.remove('is-returning');
      this.backdropEl?.classList.remove('is-returning');
      void this.stageEl.offsetWidth;
      this.stageEl.classList.add('is-returning');
      this.backdropEl?.classList.add('is-returning');

      if (this.returnTimer !== null) window.clearTimeout(this.returnTimer);
      this.returnTimer = window.setTimeout(() => {
        this.returnLeverEl.classList.remove('is-pulling');
        this.stageEl.classList.remove('is-returning');
        this.backdropEl?.classList.remove('is-returning');
      }, 280);
    }
  }

  private bindKeystrokes() {
    window.addEventListener(
      'keydown',
      (e) => {
        if (!this.enabled || e.isComposing) return;
        if (e.metaKey || e.ctrlKey || e.altKey) return;

        // Physically depress matching round keycap on the typewriter keyboard
        if (e.code) {
          this.pressVisualKey(e.code);
        }

        if (['Shift', 'CapsLock', 'Escape', 'Meta', 'Control', 'Alt'].includes(e.key)) return;

        if (e.key === 'Enter') {
          this.audio.playCarriageReturn();
          this.triggerStrikeVisual(true, -1);
          this.lastMarginBellLine = -1;
        } else if (e.key === ' ') {
          this.audio.playSpacebar();
          this.advanceSpools(14);
        } else if (e.key === 'Backspace' || e.key === 'Delete') {
          this.audio.playBackspace();
          this.advanceSpools(-10);
        } else if (e.key.length === 1 || e.key === 'Tab') {
          this.audio.playKeystrike();
          this.triggerStrikeVisual(false, this.resolveBarIndex(e.code, e.key));
        }
      },
      true
    );

    window.addEventListener(
      'keyup',
      (e) => {
        if (!this.enabled) return;
        if (e.code) {
          this.releaseVisualKey(e.code);
        }
      },
      true
    );

    window.addEventListener('blur', () => {
      this.keyMap.forEach((btn) => btn.classList.remove('is-pressed'));
    });
  }
}
