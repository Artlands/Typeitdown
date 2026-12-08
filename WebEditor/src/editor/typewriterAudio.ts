export type TypewriterSoundProfile = 'classic' | 'valentine' | 'brass';

interface AcousticSpec {
  strikeFreq: number;
  strikeQ: number;
  strikeGain: number;
  strikeDecay: number;
  bodyStartFreq: number;
  bodyEndFreq: number;
  bodyGain: number;
  spaceCutoff: number;
  spaceOscStart: number;
  spaceOscEnd: number;
  bellFundamental: number;
  bellDecay: number;
}

const ACOUSTIC_PROFILES: Record<TypewriterSoundProfile, AcousticSpec> = {
  classic: {
    strikeFreq: 2400,
    strikeQ: 1.8,
    strikeGain: 0.24,
    strikeDecay: 0.032,
    bodyStartFreq: 210,
    bodyEndFreq: 68,
    bodyGain: 0.14,
    spaceCutoff: 950,
    spaceOscStart: 130,
    spaceOscEnd: 48,
    bellFundamental: 2637, // E7 classic bright brass bell
    bellDecay: 0.72,
  },
  valentine: {
    strikeFreq: 3250,
    strikeQ: 2.3,
    strikeGain: 0.22,
    strikeDecay: 0.024,
    bodyStartFreq: 295,
    bodyEndFreq: 102,
    bodyGain: 0.11,
    spaceCutoff: 1320,
    spaceOscStart: 175,
    spaceOscEnd: 68,
    bellFundamental: 3136, // G7 crisp portable bell
    bellDecay: 0.56,
  },
  brass: {
    strikeFreq: 1920,
    strikeQ: 1.45,
    strikeGain: 0.27,
    strikeDecay: 0.038,
    bodyStartFreq: 148,
    bodyEndFreq: 46,
    bodyGain: 0.20,
    spaceCutoff: 740,
    spaceOscStart: 98,
    spaceOscEnd: 38,
    bellFundamental: 2093, // C7 deep resonant antique brass bell
    bellDecay: 0.94,
  },
};

/**
 * Procedural Web Audio mechanical typewriter sound synthesizer (100% offline).
 * Produces organic keystroke clacks, spacebar thumps, backspace ratchets,
 * carriage-return roller zips, and a classic brass margin/return bell "ding!".
 */
export class TypewriterAudio {
  private ctx: AudioContext | null = null;
  private noiseBuffer: AudioBuffer | null = null;
  private profile: TypewriterSoundProfile = 'classic';
  public enabled = true;

  public setProfile(profile: TypewriterSoundProfile) {
    this.profile = profile;
  }

  private ensureContext(): AudioContext | null {
    if (!this.enabled) return null;
    if (!this.ctx) {
      const AudioCtx = window.AudioContext || (window as any).webkitAudioContext;
      if (!AudioCtx) return null;
      this.ctx = new AudioCtx();
    }
    if (this.ctx.state === 'suspended') {
      this.ctx.resume().catch(() => {});
    }
    if (!this.noiseBuffer && this.ctx) {
      const len = Math.floor(this.ctx.sampleRate * 0.12);
      const buffer = this.ctx.createBuffer(1, len, this.ctx.sampleRate);
      const data = buffer.getChannelData(0);
      for (let i = 0; i < len; i++) {
        data[i] = Math.random() * 2 - 1;
      }
      this.noiseBuffer = buffer;
    }
    return this.ctx;
  }

  public playKeystrike() {
    const ctx = this.ensureContext();
    if (!ctx || !this.noiseBuffer) return;

    const spec = ACOUSTIC_PROFILES[this.profile];
    const now = ctx.currentTime;
    const jitter = 0.92 + Math.random() * 0.16;

    // 1. Sharp metallic typebar-to-platen impact (bandpass noise transient)
    const noise = ctx.createBufferSource();
    noise.buffer = this.noiseBuffer;

    const filter = ctx.createBiquadFilter();
    filter.type = 'bandpass';
    filter.frequency.setValueAtTime(spec.strikeFreq * jitter, now);
    filter.Q.setValueAtTime(spec.strikeQ, now);

    const noiseGain = ctx.createGain();
    noiseGain.gain.setValueAtTime(0.001, now);
    noiseGain.gain.linearRampToValueAtTime(spec.strikeGain * jitter, now + 0.002);
    noiseGain.gain.exponentialRampToValueAtTime(0.001, now + spec.strikeDecay);

    noise.connect(filter);
    filter.connect(noiseGain);
    noiseGain.connect(ctx.destination);
    noise.start(now);
    noise.stop(now + spec.strikeDecay + 0.008);

    // 2. Mechanical chassis body thock (short low-mid sine/triangle drop)
    const osc = ctx.createOscillator();
    osc.type = 'triangle';
    osc.frequency.setValueAtTime(spec.bodyStartFreq * jitter, now);
    osc.frequency.exponentialRampToValueAtTime(spec.bodyEndFreq, now + 0.026);

    const oscGain = ctx.createGain();
    oscGain.gain.setValueAtTime(spec.bodyGain, now);
    oscGain.gain.exponentialRampToValueAtTime(0.001, now + 0.032);

    osc.connect(oscGain);
    oscGain.connect(ctx.destination);
    osc.start(now);
    osc.stop(now + 0.036);
  }

  public playSpacebar() {
    const ctx = this.ensureContext();
    if (!ctx || !this.noiseBuffer) return;

    const spec = ACOUSTIC_PROFILES[this.profile];
    const now = ctx.currentTime;
    const jitter = 0.95 + Math.random() * 0.1;

    const noise = ctx.createBufferSource();
    noise.buffer = this.noiseBuffer;

    const filter = ctx.createBiquadFilter();
    filter.type = 'lowpass';
    filter.frequency.setValueAtTime(spec.spaceCutoff * jitter, now);

    const gain = ctx.createGain();
    gain.gain.setValueAtTime(0.001, now);
    gain.gain.linearRampToValueAtTime(0.22, now + 0.003);
    gain.gain.exponentialRampToValueAtTime(0.001, now + 0.055);

    noise.connect(filter);
    filter.connect(gain);
    gain.connect(ctx.destination);
    noise.start(now);
    noise.stop(now + 0.06);

    const osc = ctx.createOscillator();
    osc.type = 'sine';
    osc.frequency.setValueAtTime(spec.spaceOscStart * jitter, now);
    osc.frequency.exponentialRampToValueAtTime(spec.spaceOscEnd, now + 0.045);

    const oscGain = ctx.createGain();
    oscGain.gain.setValueAtTime(0.18, now);
    oscGain.gain.exponentialRampToValueAtTime(0.001, now + 0.05);

    osc.connect(oscGain);
    oscGain.connect(ctx.destination);
    osc.start(now);
    osc.stop(now + 0.055);
  }

  public playBackspace() {
    const ctx = this.ensureContext();
    if (!ctx || !this.noiseBuffer) return;

    const now = ctx.currentTime;
    const noise = ctx.createBufferSource();
    noise.buffer = this.noiseBuffer;

    const filter = ctx.createBiquadFilter();
    filter.type = 'highpass';
    filter.frequency.setValueAtTime(1800, now);

    const gain = ctx.createGain();
    gain.gain.setValueAtTime(0.16, now);
    gain.gain.exponentialRampToValueAtTime(0.001, now + 0.022);

    noise.connect(filter);
    filter.connect(gain);
    gain.connect(ctx.destination);
    noise.start(now);
    noise.stop(now + 0.028);
  }

  public playCarriageReturn() {
    const ctx = this.ensureContext();
    if (!ctx || !this.noiseBuffer) return;

    const now = ctx.currentTime;

    // 1. Classic brass carriage-return bell "DING!"
    this.playBellAt(ctx, now, 0.16);

    // 2. Platen ratchet line-feed zip (4 quick micro-clicks)
    for (let i = 0; i < 4; i++) {
      const t = now + 0.03 + i * 0.024;
      const noise = ctx.createBufferSource();
      noise.buffer = this.noiseBuffer;

      const filter = ctx.createBiquadFilter();
      filter.type = 'bandpass';
      filter.frequency.setValueAtTime(1600 + i * 220, t);
      filter.Q.setValueAtTime(3.0, t);

      const gain = ctx.createGain();
      gain.gain.setValueAtTime(0.11, t);
      gain.gain.exponentialRampToValueAtTime(0.001, t + 0.018);

      noise.connect(filter);
      filter.connect(gain);
      gain.connect(ctx.destination);
      noise.start(t);
      noise.stop(t + 0.022);
    }
  }

  public playMarginBell() {
    const ctx = this.ensureContext();
    if (!ctx) return;
    this.playBellAt(ctx, ctx.currentTime, 0.13);
  }

  /**
   * Subtle mechanical platen ratchet detent click as paper feeds past roller teeth.
   */
  public playPlatenTick(direction: 1 | -1 = 1) {
    const ctx = this.ensureContext();
    if (!ctx || !this.noiseBuffer) return;

    const now = ctx.currentTime;
    const jitter = 0.94 + Math.random() * 0.12;
    const baseFreq = this.profile === 'brass' ? 1480 : this.profile === 'valentine' ? 2350 : 1850;
    const dirBias = direction > 0 ? 1.06 : 0.92;

    const noise = ctx.createBufferSource();
    noise.buffer = this.noiseBuffer;

    const filter = ctx.createBiquadFilter();
    filter.type = 'bandpass';
    filter.frequency.setValueAtTime(baseFreq * dirBias * jitter, now);
    filter.Q.setValueAtTime(3.6, now);

    const gain = ctx.createGain();
    gain.gain.setValueAtTime(0.0001, now);
    gain.gain.linearRampToValueAtTime(0.065, now + 0.0015);
    gain.gain.exponentialRampToValueAtTime(0.0001, now + 0.015);

    noise.connect(filter);
    filter.connect(gain);
    gain.connect(ctx.destination);
    noise.start(now);
    noise.stop(now + 0.02);
  }

  private playBellAt(ctx: AudioContext, startTime: number, volume: number) {
    const spec = ACOUSTIC_PROFILES[this.profile];
    const f = spec.bellFundamental;
    const partials = [
      { freq: f, gain: 1.0, decay: spec.bellDecay },
      { freq: f * 2.0, gain: 0.35, decay: spec.bellDecay * 0.53 },
      { freq: f * 2.67, gain: 0.15, decay: spec.bellDecay * 0.28 },
    ];

    for (const p of partials) {
      const osc = ctx.createOscillator();
      osc.type = 'sine';
      osc.frequency.setValueAtTime(p.freq, startTime);

      const g = ctx.createGain();
      g.gain.setValueAtTime(0.0001, startTime);
      g.gain.linearRampToValueAtTime(volume * p.gain, startTime + 0.004);
      g.gain.exponentialRampToValueAtTime(0.0001, startTime + p.decay);

      osc.connect(g);
      g.connect(ctx.destination);
      osc.start(startTime);
      osc.stop(startTime + p.decay + 0.02);
    }
  }
}
