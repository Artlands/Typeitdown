const graphemes = new Intl.Segmenter(undefined, { granularity: 'grapheme' });

// Editor positions use UTF-16 offsets. A visible character can span many units.
export function previousGraphemeLength(beforeCursor: string): number {
  const last = graphemes.segment(beforeCursor).containing(beforeCursor.length - 1);
  return last?.segment.length ?? 0;
}
