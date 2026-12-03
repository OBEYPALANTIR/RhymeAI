import {
  countLyricLines,
  countWords,
  DEFAULT_CHROME_CLEARANCE_SPACING,
  editorBottomPadding,
} from '../layout';

describe('layout utils', () => {
  it('reserves floating chrome, safe bottom inset, and spacing when keyboard is hidden', () => {
    const padding = editorBottomPadding(55, 34, 0);
    expect(padding).toBe(55 + 34 + DEFAULT_CHROME_CLEARANCE_SPACING);
  });

  it('uses keyboard height plus spacing when the keyboard is shown', () => {
    const padding = editorBottomPadding(55, 34, 312, 20);
    expect(padding).toBe(332);
  });

  it('clamps negative inputs safely to zero', () => {
    expect(editorBottomPadding(-10, -5, 0, 16)).toBe(16);
  });

  it('counts words and lyric lines while excluding section headers and blanks', () => {
    const sample = ['[Verse]', 'yellow music', '', 'follow music', '[Chorus]'].join('\n');
    expect(countWords(sample)).toBe(4);
    expect(countLyricLines(sample)).toBe(2);
  });
});
