import test from 'node:test';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import {
  FOLD_STATUS_UNKNOWN,
  FOLD_STATUS_EXPANDED,
  FOLD_STATUS_FOLDED,
  FOLD_STATUS_HALF_FOLDED,
  FOLD_STATUS_EXPANDED_WITH_SECOND_EXPANDED,
  FOLD_STATUS_FOLDED_WITH_SECOND_EXPANDED,
  FOLD_STATUS_HALF_FOLDED_WITH_SECOND_EXPANDED,
  FOLD_STATUS_EXPANDED_WITH_SECOND_HALF_FOLDED,
  FOLD_STATUS_FOLDED_WITH_SECOND_HALF_FOLDED,
  FOLD_STATUS_HALF_FOLDED_WITH_SECOND_HALF_FOLDED,
  foldPostureFromStatus,
  deriveFoldableMetrics,
  foldPostureLabel
} from '../entry/src/main/ets/protocol/FoldableLayout.ts';
import {
  DETAIL_MIN_WIDTH_VP,
  deriveAdaptiveLayout
} from '../entry/src/main/ets/protocol/Layout.ts';

test('foldPostureFromStatus and foldPostureLabel map single-axis and dual-axis HarmonyOS fold statuses', () => {
  assert.equal(foldPostureFromStatus(FOLD_STATUS_EXPANDED, false), 'flat');
  assert.equal(foldPostureFromStatus(FOLD_STATUS_UNKNOWN, true), 'flat');
  assert.equal(foldPostureFromStatus(FOLD_STATUS_FOLDED, true), 'folded');
  assert.equal(foldPostureFromStatus(FOLD_STATUS_EXPANDED, true), 'expanded');
  assert.equal(foldPostureFromStatus(FOLD_STATUS_HALF_FOLDED, true), 'half_folded');

  assert.equal(foldPostureFromStatus(FOLD_STATUS_EXPANDED_WITH_SECOND_EXPANDED, true), 'tri_fold');
  assert.equal(foldPostureFromStatus(FOLD_STATUS_FOLDED_WITH_SECOND_EXPANDED, true), 'tri_fold');
  assert.equal(foldPostureFromStatus(FOLD_STATUS_HALF_FOLDED_WITH_SECOND_EXPANDED, true), 'tri_fold');
  assert.equal(foldPostureFromStatus(FOLD_STATUS_EXPANDED_WITH_SECOND_HALF_FOLDED, true), 'tri_fold');
  assert.equal(foldPostureFromStatus(FOLD_STATUS_FOLDED_WITH_SECOND_HALF_FOLDED, true), 'half_folded');
  assert.equal(foldPostureFromStatus(FOLD_STATUS_HALF_FOLDED_WITH_SECOND_HALF_FOLDED, true), 'half_folded');

  assert.equal(foldPostureLabel('flat'), '直板');
  assert.equal(foldPostureLabel('folded'), '折叠外屏');
  assert.equal(foldPostureLabel('expanded'), '展开大屏');
  assert.equal(foldPostureLabel('half_folded'), '半折叠');
  assert.equal(foldPostureLabel('half_folded', true), '悬停模式');
  assert.equal(foldPostureLabel('tri_fold'), '三屏展开');
});

test('deriveFoldableMetrics handles flat non-foldable devices and folded outer cover screens', () => {
  const flat = deriveFoldableMetrics({
    isFoldable: false,
    foldStatus: FOLD_STATUS_EXPANDED,
    widthVp: 388,
    heightVp: 837,
    creaseRectsVp: [{ left: 190, top: 0, width: 12, height: 837 }]
  });
  assert.deepEqual(flat, {
    isFoldable: false,
    posture: 'flat',
    isHoverMode: false,
    creaseOrientation: 'none',
    creaseRectVp: null,
    hoverTopHeightVp: 0,
    hoverBottomHeightVp: 0,
    verticalCreaseLeftVp: 0,
    recommendedSidebarWidthVp: 0
  });

  // Folded outer cover screen ignores stale inner crease rects
  const folded = deriveFoldableMetrics({
    isFoldable: true,
    foldStatus: FOLD_STATUS_FOLDED,
    widthVp: 360,
    heightVp: 820,
    creaseRectsVp: [{ left: 348, top: 0, width: 20, height: 650 }]
  });
  assert.equal(folded.isFoldable, true);
  assert.equal(folded.posture, 'folded');
  assert.equal(folded.isHoverMode, false);
  assert.equal(folded.creaseOrientation, 'none');
  assert.equal(folded.creaseRectVp, null);
  assert.equal(folded.recommendedSidebarWidthVp, 0);

  const layout = deriveAdaptiveLayout({ widthVp: 360, heightVp: 820, foldable: folded });
  assert.equal(layout.usesSplitView, false);
  assert.equal(layout.foldPosture, 'folded');
  assert.equal(layout.isHoverMode, false);
  assert.equal(layout.hoverTopHeightVp, 0);
  assert.equal(layout.creaseGapVp, 0);
});

test('book-style expanded foldable (Mate X5/X6) snaps sidebar cleanly to avoid vertical crease', () => {
  const foldable = deriveFoldableMetrics({
    isFoldable: true,
    foldStatus: FOLD_STATUS_EXPANDED,
    widthVp: 715,
    heightVp: 650,
    creaseRectsVp: [{ left: 348, top: 0, width: 20, height: 650 }]
  });
  assert.equal(foldable.posture, 'expanded');
  assert.equal(foldable.isHoverMode, false);
  assert.equal(foldable.creaseOrientation, 'vertical');
  assert.deepEqual(foldable.creaseRectVp, { left: 348, top: 0, width: 20, height: 650 });
  assert.equal(foldable.verticalCreaseLeftVp, 348);
  // 348 (crease left) - 52 (compact nav rail) = 296 vp sidebar
  assert.equal(foldable.recommendedSidebarWidthVp, 296);

  const layout = deriveAdaptiveLayout({
    widthVp: 715,
    heightVp: 650,
    foldable
  });
  assert.equal(layout.usesSplitView, true);
  assert.equal(layout.navRailWidthVp, 52);
  assert.equal(layout.sidebarWidthVp, 296);
  assert.equal(layout.navRailWidthVp + layout.sidebarWidthVp, 348);
  assert.equal(layout.detailWidthVp, 367);
  assert.ok(layout.detailWidthVp >= DETAIL_MIN_WIDTH_VP);
  assert.equal(layout.foldPosture, 'expanded');
  assert.equal(layout.isHoverMode, false);
  assert.equal(layout.hoverTopHeightVp, 0);
  assert.equal(layout.creaseGapVp, 20);
});

test('half-folded horizontal crease enters hover mode (Mate X / Pura X) while vertical half-fold does not', () => {
  // Laptop / clamshell hover mode (horizontal crease)
  const hover = deriveFoldableMetrics({
    isFoldable: true,
    foldStatus: FOLD_STATUS_HALF_FOLDED,
    widthVp: 715,
    heightVp: 650,
    creaseRectsVp: [{ left: 0, top: 315, width: 715, height: 20 }]
  });
  assert.equal(hover.posture, 'half_folded');
  assert.equal(hover.isHoverMode, true);
  assert.equal(hover.creaseOrientation, 'horizontal');
  assert.equal(hover.hoverTopHeightVp, 315);
  assert.equal(hover.hoverBottomHeightVp, 315);
  assert.equal(hover.recommendedSidebarWidthVp, 0);

  const hoverLayout = deriveAdaptiveLayout({
    widthVp: 715,
    heightVp: 650,
    foldable: hover
  });
  assert.equal(hoverLayout.foldPosture, 'half_folded');
  assert.equal(hoverLayout.isHoverMode, true);
  assert.equal(hoverLayout.hoverTopHeightVp, 315);
  assert.equal(hoverLayout.creaseGapVp, 20);

  // Portrait clamshell (Pura X) half-folded hover mode in single-pane
  const puraHover = deriveFoldableMetrics({
    isFoldable: true,
    foldStatus: FOLD_STATUS_HALF_FOLDED,
    widthVp: 390,
    heightVp: 820,
    creaseRectsVp: [{ left: 0, top: 400, width: 390, height: 20 }]
  });
  assert.equal(puraHover.isHoverMode, true);
  assert.equal(puraHover.hoverTopHeightVp, 400);
  assert.equal(puraHover.hoverBottomHeightVp, 400);
  const puraLayout = deriveAdaptiveLayout({ widthVp: 390, heightVp: 820, foldable: puraHover });
  assert.equal(puraLayout.usesSplitView, false);
  assert.equal(puraLayout.isHoverMode, true);
  assert.equal(puraLayout.hoverTopHeightVp, 400);
  assert.equal(puraLayout.creaseGapVp, 20);

  // Vertical half-fold (book half-open upright) is NOT hover mode
  const bookHalf = deriveFoldableMetrics({
    isFoldable: true,
    foldStatus: FOLD_STATUS_HALF_FOLDED,
    widthVp: 715,
    heightVp: 650,
    creaseRectsVp: [{ left: 348, top: 0, width: 20, height: 650 }]
  });
  assert.equal(bookHalf.posture, 'half_folded');
  assert.equal(bookHalf.isHoverMode, false);
  assert.equal(bookHalf.creaseOrientation, 'vertical');
  assert.equal(bookHalf.hoverTopHeightVp, 0);
  assert.equal(bookHalf.recommendedSidebarWidthVp, 296);
});

test('tri-fold (Mate XT / XT2) selects leftmost sidebar-compatible hinge and preserves detail min width', () => {
  const triFold = deriveFoldableMetrics({
    isFoldable: true,
    foldStatus: FOLD_STATUS_EXPANDED_WITH_SECOND_EXPANDED,
    widthVp: 1020,
    heightVp: 715,
    creaseRectsVp: [
      { left: 672, top: 0, width: 18, height: 715 },
      { left: 330, top: 0, width: 18, height: 715 }
    ]
  });
  assert.equal(triFold.posture, 'tri_fold');
  assert.equal(triFold.isHoverMode, false);
  assert.equal(triFold.creaseOrientation, 'vertical');
  assert.equal(triFold.verticalCreaseLeftVp, 330);
  // Wide nav rail (60 vp) + 270 vp sidebar = 330 vp (first hinge)
  assert.equal(triFold.recommendedSidebarWidthVp, 270);

  const layout = deriveAdaptiveLayout({
    widthVp: 1020,
    heightVp: 715,
    foldable: triFold
  });
  assert.equal(layout.foldPosture, 'tri_fold');
  assert.equal(layout.navRailWidthVp, 60);
  assert.equal(layout.sidebarWidthVp, 270);
  assert.equal(layout.detailWidthVp, 690);
  assert.equal(layout.creaseGapVp, 18);

  // Guard: Layout.ts refuses an oversized recommendedSidebarWidthVp that would starve DETAIL_MIN_WIDTH_VP
  const narrowSplit = deriveAdaptiveLayout({
    widthVp: 620,
    heightVp: 650,
    foldable: {
      ...triFold,
      recommendedSidebarWidthVp: 300
    }
  });
  assert.equal(narrowSplit.usesSplitView, true);
  assert.ok(narrowSplit.detailWidthVp >= DETAIL_MIN_WIDTH_VP);
});

test('deriveFoldableMetrics tolerates malformed, empty, out-of-bounds, and degenerate crease rects', () => {
  const malformed = deriveFoldableMetrics({
    isFoldable: true,
    foldStatus: FOLD_STATUS_HALF_FOLDED,
    widthVp: 715,
    heightVp: 650,
    creaseRectsVp: [
      { left: 0, top: 0, width: 0, height: 0 },
      { left: Number.NaN, top: 300, width: 715, height: 20 },
      { left: 0, top: 300, width: Number.POSITIVE_INFINITY, height: 20 },
      { left: 800, top: 0, width: 20, height: 650 },
      { left: 100, top: 100, width: 24, height: 24 },
      { left: 0, top: 20, width: 715, height: -10 }
    ]
  });
  assert.equal(malformed.posture, 'half_folded');
  assert.equal(malformed.isHoverMode, false);
  assert.equal(malformed.creaseOrientation, 'none');
  assert.equal(malformed.creaseRectVp, null);
  assert.equal(malformed.hoverTopHeightVp, 0);
  assert.equal(malformed.hoverBottomHeightVp, 0);
  assert.equal(malformed.recommendedSidebarWidthVp, 0);

  // Empty rects
  const empty = deriveFoldableMetrics({
    isFoldable: true,
    foldStatus: FOLD_STATUS_EXPANDED,
    widthVp: 715,
    heightVp: 650,
    creaseRectsVp: []
  });
  assert.equal(empty.posture, 'expanded');
  assert.equal(empty.creaseOrientation, 'none');
  assert.equal(empty.creaseRectVp, null);
  assert.equal(empty.recommendedSidebarWidthVp, 0);

  // Default deriveAdaptiveLayout without foldable stays flat with zeroed foldable fields
  const baseline = deriveAdaptiveLayout({ widthVp: 800, heightVp: 600 });
  assert.equal(baseline.foldPosture, 'flat');
  assert.equal(baseline.isHoverMode, false);
  assert.equal(baseline.hoverTopHeightVp, 0);
  assert.equal(baseline.creaseGapVp, 0);
});

test('WindowLayout.ets and T3BrandMark.ets wire HarmonyOS foldable APIs and brand mark cleanly', async () => {
  const windowLayout = await readFile(
    new URL('../entry/src/main/ets/services/WindowLayout.ets', import.meta.url),
    'utf8'
  );
  assert.ok(windowLayout.includes('display.isFoldable()'));
  assert.ok(windowLayout.includes('display.getFoldStatus()'));
  assert.ok(windowLayout.includes('display.getCurrentFoldCreaseRegion()'));
  assert.ok(windowLayout.includes("display.on('foldStatusChange'"));
  assert.ok(windowLayout.includes("display.off('foldStatusChange'"));
  assert.ok(windowLayout.includes("'t3IsFoldable'"));
  assert.ok(windowLayout.includes("'t3FoldPosture'"));
  assert.ok(windowLayout.includes("'t3IsHoverMode'"));
  assert.ok(windowLayout.includes("'t3HoverTopHeightVp'"));
  assert.ok(windowLayout.includes("'t3FoldCreaseGapVp'"));

  const brandMark = await readFile(
    new URL('../entry/src/main/ets/components/T3BrandMark.ets', import.meta.url),
    'utf8'
  );
  assert.ok(brandMark.includes('export struct T3BrandMark'));
  assert.ok(brandMark.includes('@Prop compact: boolean = false;'));
  assert.ok(brandMark.includes('@Prop showIconBadge: boolean = true;'));
  assert.ok(brandMark.includes("@Prop subtitle: string = '';"));
});
