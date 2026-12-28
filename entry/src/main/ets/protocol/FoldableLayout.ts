/**
 * Pure HarmonyOS foldable display & hover-mode layout calculations.
 * Zero ArkUI imports so strict ArkTS (API 20+) and Node `--experimental-strip-types` share one source.
 *
 * Mirrors `@kit.ArkUI` `display.FoldStatus` numeric enum values from `@ohos.display.d.ts` (SDK 26).
 */

export const FOLD_STATUS_UNKNOWN: number = 0;
export const FOLD_STATUS_EXPANDED: number = 1;
export const FOLD_STATUS_FOLDED: number = 2;
export const FOLD_STATUS_HALF_FOLDED: number = 3;
export const FOLD_STATUS_EXPANDED_WITH_SECOND_EXPANDED: number = 11;
export const FOLD_STATUS_FOLDED_WITH_SECOND_EXPANDED: number = 12;
export const FOLD_STATUS_HALF_FOLDED_WITH_SECOND_EXPANDED: number = 13;
export const FOLD_STATUS_EXPANDED_WITH_SECOND_HALF_FOLDED: number = 21;
export const FOLD_STATUS_FOLDED_WITH_SECOND_HALF_FOLDED: number = 22;
export const FOLD_STATUS_HALF_FOLDED_WITH_SECOND_HALF_FOLDED: number = 23;

export type FoldPosture = 'flat' | 'folded' | 'expanded' | 'half_folded' | 'tri_fold';
export type FoldCreaseOrientation = 'none' | 'horizontal' | 'vertical';

export interface FoldCreaseRectVp {
  left: number;
  top: number;
  width: number;
  height: number;
}

export interface FoldableMetrics {
  isFoldable: boolean;
  posture: FoldPosture;
  isHoverMode: boolean;
  creaseOrientation: FoldCreaseOrientation;
  creaseRectVp: FoldCreaseRectVp | null;
  hoverTopHeightVp: number;
  hoverBottomHeightVp: number;
  verticalCreaseLeftVp: number;
  recommendedSidebarWidthVp: number;
}

export interface FoldableMetricsInput {
  isFoldable: boolean;
  foldStatus: number;
  widthVp: number;
  heightVp: number;
  creaseRectsVp?: Array<FoldCreaseRectVp>;
  safeLeftVp?: number;
  safeRightVp?: number;
  navRailWidthVp?: number;
}

const SPLIT_MIN_USABLE_WIDTH_VP: number = 600;
const COMPACT_HEIGHT_MAX_VP: number = 500;
const NAV_RAIL_COMPACT_WIDTH_VP: number = 52;
const NAV_RAIL_WIDE_WIDTH_VP: number = 60;
const SIDEBAR_MIN_WIDTH_VP: number = 220;
const SIDEBAR_MAX_WIDTH_VP: number = 340;
const DETAIL_MIN_WIDTH_VP: number = 320;
const HOVER_MIN_PANE_HEIGHT_VP: number = 120;

function clamp(value: number, min: number, max: number): number {
  if (max < min) return min;
  return Math.min(Math.max(value, min), max);
}

function nonNegativeFinite(value: number | undefined): number {
  return typeof value === 'number' && Number.isFinite(value) && value > 0 ? value : 0;
}

export function isHalfFoldedStatus(foldStatus: number): boolean {
  return foldStatus === FOLD_STATUS_HALF_FOLDED ||
    foldStatus === FOLD_STATUS_HALF_FOLDED_WITH_SECOND_EXPANDED ||
    foldStatus === FOLD_STATUS_EXPANDED_WITH_SECOND_HALF_FOLDED ||
    foldStatus === FOLD_STATUS_FOLDED_WITH_SECOND_HALF_FOLDED ||
    foldStatus === FOLD_STATUS_HALF_FOLDED_WITH_SECOND_HALF_FOLDED;
}

export function foldPostureFromStatus(foldStatus: number, isFoldable: boolean = true): FoldPosture {
  if (!isFoldable) return 'flat';
  if (foldStatus === FOLD_STATUS_FOLDED) return 'folded';
  if (foldStatus === FOLD_STATUS_EXPANDED) return 'expanded';
  if (
    foldStatus === FOLD_STATUS_HALF_FOLDED ||
    foldStatus === FOLD_STATUS_FOLDED_WITH_SECOND_HALF_FOLDED ||
    foldStatus === FOLD_STATUS_HALF_FOLDED_WITH_SECOND_HALF_FOLDED
  ) {
    return 'half_folded';
  }
  if (
    foldStatus === FOLD_STATUS_EXPANDED_WITH_SECOND_EXPANDED ||
    foldStatus === FOLD_STATUS_FOLDED_WITH_SECOND_EXPANDED ||
    foldStatus === FOLD_STATUS_HALF_FOLDED_WITH_SECOND_EXPANDED ||
    foldStatus === FOLD_STATUS_EXPANDED_WITH_SECOND_HALF_FOLDED
  ) {
    return 'tri_fold';
  }
  return 'flat';
}

export function foldPostureLabel(posture: FoldPosture, isHoverMode: boolean = false): string {
  if (isHoverMode) return '悬停模式';
  if (posture === 'tri_fold') return '三屏展开';
  if (posture === 'expanded') return '展开大屏';
  if (posture === 'half_folded') return '半折叠';
  if (posture === 'folded') return '折叠外屏';
  return '直板';
}

function sanitizeCreaseRect(
  rect: FoldCreaseRectVp | undefined,
  widthVp: number,
  heightVp: number
): FoldCreaseRectVp | null {
  if (!rect) return null;
  if (
    !Number.isFinite(rect.left) ||
    !Number.isFinite(rect.top) ||
    !Number.isFinite(rect.width) ||
    !Number.isFinite(rect.height)
  ) {
    return null;
  }
  if (rect.width <= 0 || rect.height <= 0) return null;

  const left = Math.round(Math.max(0, rect.left));
  const top = Math.round(Math.max(0, rect.top));
  if (widthVp > 0 && left >= widthVp) return null;
  if (heightVp > 0 && top >= heightVp) return null;

  const rawWidth = widthVp > 0 ? Math.min(rect.width, widthVp - left) : rect.width;
  const rawHeight = heightVp > 0 ? Math.min(rect.height, heightVp - top) : rect.height;
  const width = Math.round(rawWidth);
  const height = Math.round(rawHeight);
  if (width <= 0 || height <= 0) return null;
  if (width === height) return null;

  return { left, top, width, height };
}

function computeRecommendedSidebarWidthVp(
  verticalCreaseLeftVp: number,
  usableWidthVp: number,
  safeLeftVp: number,
  navRailWidthVp: number
): number {
  if (verticalCreaseLeftVp <= 0 || usableWidthVp < SPLIT_MIN_USABLE_WIDTH_VP) return 0;
  const workspaceWidthVp = Math.max(0, usableWidthVp - navRailWidthVp);
  const candidate = Math.round(verticalCreaseLeftVp - safeLeftVp - navRailWidthVp);
  if (candidate < SIDEBAR_MIN_WIDTH_VP || candidate > SIDEBAR_MAX_WIDTH_VP) {
    return 0;
  }
  if (workspaceWidthVp - candidate < DETAIL_MIN_WIDTH_VP) {
    return 0;
  }
  return candidate;
}

function pickPrimaryHorizontalCrease(
  rects: Array<FoldCreaseRectVp>,
  heightVp: number
): FoldCreaseRectVp {
  const centerY = heightVp > 0 ? heightVp / 2 : 0;
  let best = rects[0];
  let bestDist = Math.abs(best.top + best.height / 2 - centerY);
  for (let i = 1; i < rects.length; i++) {
    const candidate = rects[i];
    const dist = Math.abs(candidate.top + candidate.height / 2 - centerY);
    if (dist < bestDist) {
      best = candidate;
      bestDist = dist;
    }
  }
  return best;
}

function pickPrimaryVerticalCrease(
  rects: Array<FoldCreaseRectVp>,
  usableWidthVp: number,
  safeLeftVp: number,
  navRailWidthVp: number
): FoldCreaseRectVp {
  const sorted: Array<FoldCreaseRectVp> = rects.slice().sort(
    (a: FoldCreaseRectVp, b: FoldCreaseRectVp): number => a.left - b.left
  );
  for (let i = 0; i < sorted.length; i++) {
    const candidate = sorted[i];
    if (computeRecommendedSidebarWidthVp(candidate.left, usableWidthVp, safeLeftVp, navRailWidthVp) > 0) {
      return candidate;
    }
  }
  return sorted[0];
}

export function deriveFoldableMetrics(input: FoldableMetricsInput): FoldableMetrics {
  const isFoldable = input.isFoldable === true;
  const posture = foldPostureFromStatus(input.foldStatus, isFoldable);

  if (!isFoldable || posture === 'flat' || posture === 'folded') {
    return {
      isFoldable,
      posture,
      isHoverMode: false,
      creaseOrientation: 'none',
      creaseRectVp: null,
      hoverTopHeightVp: 0,
      hoverBottomHeightVp: 0,
      verticalCreaseLeftVp: 0,
      recommendedSidebarWidthVp: 0
    };
  }

  const widthVp = Math.round(nonNegativeFinite(input.widthVp));
  const heightVp = Math.round(nonNegativeFinite(input.heightVp));
  const maxEdge = Math.floor(widthVp * 0.2);
  const safeLeftVp = clamp(Math.round(nonNegativeFinite(input.safeLeftVp)), 0, maxEdge);
  const safeRightVp = clamp(Math.round(nonNegativeFinite(input.safeRightVp)), 0, maxEdge);
  const usableWidthVp = Math.max(0, widthVp - safeLeftVp - safeRightVp);
  const isCompactHeight = heightVp > 0 && heightVp < COMPACT_HEIGHT_MAX_VP;
  const navRailWidthVp =
    input.navRailWidthVp !== undefined && Number.isFinite(input.navRailWidthVp) && input.navRailWidthVp >= 0
      ? Math.round(input.navRailWidthVp)
      : (usableWidthVp >= 900 && !isCompactHeight ? NAV_RAIL_WIDE_WIDTH_VP : NAV_RAIL_COMPACT_WIDTH_VP);

  const horizontalRects: Array<FoldCreaseRectVp> = [];
  const verticalRects: Array<FoldCreaseRectVp> = [];
  const rawRects = input.creaseRectsVp;
  if (rawRects && rawRects.length > 0) {
    for (let i = 0; i < rawRects.length; i++) {
      const sanitized = sanitizeCreaseRect(rawRects[i], widthVp, heightVp);
      if (!sanitized) continue;
      if (sanitized.width > sanitized.height) {
        horizontalRects.push(sanitized);
      } else if (sanitized.height > sanitized.width) {
        verticalRects.push(sanitized);
      }
    }
  }

  const halfFolded = isHalfFoldedStatus(input.foldStatus);
  let creaseOrientation: FoldCreaseOrientation = 'none';
  let creaseRectVp: FoldCreaseRectVp | null = null;

  if (halfFolded && horizontalRects.length > 0) {
    creaseOrientation = 'horizontal';
    creaseRectVp = pickPrimaryHorizontalCrease(horizontalRects, heightVp);
  } else if (verticalRects.length > 0) {
    creaseOrientation = 'vertical';
    creaseRectVp = pickPrimaryVerticalCrease(verticalRects, usableWidthVp, safeLeftVp, navRailWidthVp);
  } else if (horizontalRects.length > 0) {
    creaseOrientation = 'horizontal';
    creaseRectVp = pickPrimaryHorizontalCrease(horizontalRects, heightVp);
  }

  let isHoverMode = false;
  let hoverTopHeightVp = 0;
  let hoverBottomHeightVp = 0;
  let verticalCreaseLeftVp = 0;
  let recommendedSidebarWidthVp = 0;

  if (creaseRectVp !== null && creaseOrientation === 'horizontal' && heightVp > 0) {
    const topHeight = creaseRectVp.top;
    const bottomHeight = Math.max(0, heightVp - (creaseRectVp.top + creaseRectVp.height));
    if (halfFolded && topHeight >= HOVER_MIN_PANE_HEIGHT_VP && bottomHeight >= HOVER_MIN_PANE_HEIGHT_VP) {
      isHoverMode = true;
      hoverTopHeightVp = topHeight;
      hoverBottomHeightVp = bottomHeight;
    }
  } else if (creaseRectVp !== null && creaseOrientation === 'vertical') {
    verticalCreaseLeftVp = creaseRectVp.left;
    recommendedSidebarWidthVp = computeRecommendedSidebarWidthVp(
      verticalCreaseLeftVp,
      usableWidthVp,
      safeLeftVp,
      navRailWidthVp
    );
  }

  return {
    isFoldable,
    posture,
    isHoverMode,
    creaseOrientation,
    creaseRectVp,
    hoverTopHeightVp,
    hoverBottomHeightVp,
    verticalCreaseLeftVp,
    recommendedSidebarWidthVp
  };
}
