export type HeaderSurfaceMode = 'frosted' | 'solid';

export interface HeaderModeInput {
  readonly reduceTransparency: boolean;
  readonly highContrast: boolean;
}

export function resolveHeaderMode({
  reduceTransparency,
  highContrast,
}: HeaderModeInput): HeaderSurfaceMode {
  if (reduceTransparency || highContrast) {
    return 'solid';
  }
  return 'frosted';
}
