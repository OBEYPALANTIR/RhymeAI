import { computeRhymeGroups, extractEndRhymeKey, isSectionHeaderLine } from '../rhyme';

describe('rhyme utils', () => {
  it('detects section headers and skips them during rhyme grouping', () => {
    expect(isSectionHeaderLine('[Verse]')).toBe(true);
    expect(isSectionHeaderLine('  [Chorus 2]  ')).toBe(true);
    expect(isSectionHeaderLine('yellow music')).toBe(false);
    expect(extractEndRhymeKey('[Verse]')).toBeNull();
  });

  it('groups yellow, follow, and mellow into the same rhyme group', () => {
    const lyrics = ['[Verse]', 'yellow', 'follow', 'mellow'].join('\n');
    const result = computeRhymeGroups(lyrics);

    expect(result[0].isSectionHeader).toBe(true);
    expect(result[0].groupIndex).toBeNull();

    expect(result[1].groupIndex).toBe(0);
    expect(result[2].groupIndex).toBe(0);
    expect(result[3].groupIndex).toBe(0);
  });

  it('groups yellow music, follow music, and mellow music and ignores trailing punctuation', () => {
    const lyrics = [
      '[Verse]',
      'yellow music,',
      'follow music!',
      'mellow music.',
      'a lonely unrhymed thought',
    ].join('\n');
    const result = computeRhymeGroups(lyrics);

    expect(result[1].groupIndex).toBe(0);
    expect(result[2].groupIndex).toBe(0);
    expect(result[3].groupIndex).toBe(0);
    expect(result[4].groupIndex).toBeNull();
  });

  it('assigns distinct group indices to separate rhyme pairs', () => {
    const lyrics = [
      'Streetlights humming down the hollow lane',
      'Shadows leaning through the window pane',
      '[Bridge]',
      'Paper folded in a coat pocket night',
      'Tracing rhythms by the kitchen light',
    ].join('\n');

    const result = computeRhymeGroups(lyrics);
    expect(result[0].groupIndex).toBe(0);
    expect(result[1].groupIndex).toBe(0);
    expect(result[2].isSectionHeader).toBe(true);
    expect(result[2].groupIndex).toBeNull();
    expect(result[3].groupIndex).toBe(1);
    expect(result[4].groupIndex).toBe(1);
  });
});
