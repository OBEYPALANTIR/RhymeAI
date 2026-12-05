import { resolveHeaderMode } from '../headerMode';

describe('resolveHeaderMode', () => {
  it('uses frosted mode by default when accessibility fallbacks are off', () => {
    expect(
      resolveHeaderMode({ reduceTransparency: false, highContrast: false }),
    ).toBe('frosted');
  });

  it('falls back to solid when Reduce Transparency is enabled', () => {
    expect(
      resolveHeaderMode({ reduceTransparency: true, highContrast: false }),
    ).toBe('solid');
  });

  it('falls back to solid when High Contrast is enabled', () => {
    expect(
      resolveHeaderMode({ reduceTransparency: false, highContrast: true }),
    ).toBe('solid');
  });

  it('falls back to solid when both accessibility fallbacks are enabled', () => {
    expect(
      resolveHeaderMode({ reduceTransparency: true, highContrast: true }),
    ).toBe('solid');
  });
});
