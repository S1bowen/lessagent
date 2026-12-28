import { FontSize, LineHeight, Radius, Sizes, Space, Weight } from '../../common/Theme';
import { AppButton } from './AppButton';

export type SkeletonVariant = 'list' | 'cards' | 'diff' | 'code';

/**
 * Unified HarmonyOS-native breathing skeleton loader for sub-pages.
 * Replaces raw unstyled "正在加载…" text with smooth GPU-animated placeholders.
 */
@Component
export struct NativeLoadingSkeleton {
  @Prop variant: SkeletonVariant = 'list';
  @Prop label: string = '正在加载…';
  @Prop rows: number = 4;
  @State private pulse: boolean = false;

  private rowIndexes(): number[] {
    const count = Math.min(Math.max(Math.round(this.rows), 1), 6);
    const out: number[] = [];
    for (let i = 0; i < count; i += 1) out.push(i);
    return out;
  }

  @Builder
  bar(w: Length, h: number = 12, r: number = 6) {
    Row()
      .width(w)
      .height(h)
      .borderRadius(r)
      .backgroundColor($r('app.color.control'))
      .opacity(this.pulse ? 0.42 : 0.88)
      .animation({
        duration: 1050,
        curve: Curve.EaseInOut,
        iterations: -1,
        playMode: PlayMode.Alternate
      })
  }

  build() {
    Column({ space: Space.sm }) {
      if (this.label.trim().length > 0) {
        Row({ space: 6 }) {
          LoadingProgress()
            .width(14)
            .height(14)
            .color($r('app.color.muted'))
          Text(this.label)
            .fontSize(FontSize.caption)
            .lineHeight(LineHeight.caption)
            .fontWeight(Weight.medium)
            .fontColor($r('app.color.muted'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .padding({ left: 10, right: 12, top: 5, bottom: 5 })
        .backgroundColor($r('app.color.control'))
        .borderRadius(Radius.full)
        .alignItems(VerticalAlign.Center)
      }

      if (this.variant === 'code') {
        Column({ space: 10 }) {
          Row({ space: 8 }) {
            this.bar(42, 16, 5)
            this.bar('35%', 12, 6)
          }.width('100%').alignItems(VerticalAlign.Center)
          Divider().strokeWidth(Sizes.hairline).color($r('app.color.border_subtle'))
          Column({ space: 9 }) {
            this.bar('88%', 11, 5)
            this.bar('72%', 11, 5)
            this.bar('94%', 11, 5)
            this.bar('56%', 11, 5)
            this.bar('80%', 11, 5)
            this.bar('64%', 11, 5)
          }.width('100%').alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .padding(14)
        .backgroundColor($r('app.color.card'))
        .borderRadius(Radius.card)
        .border({ width: Sizes.hairline, color: $r('app.color.border_subtle') })
      } else if (this.variant === 'diff') {
        Column({ space: 0 }) {
          ForEach(this.rowIndexes(), (idx: number) => {
            Row({ space: 10 }) {
              this.bar(24, 24, 7)
              Column({ space: 6 }) {
                this.bar(idx % 2 === 0 ? '68%' : '54%', 13, 6)
                this.bar(idx % 2 === 0 ? '42%' : '36%', 10, 5)
              }.layoutWeight(1).alignItems(HorizontalAlign.Start)
              this.bar(46, 18, 9)
            }
            .width('100%')
            .padding({ left: 14, right: 14, top: 12, bottom: 12 })
            .border({
              width: { top: idx === 0 ? 0 : Sizes.hairline },
              color: $r('app.color.separator')
            })
            .alignItems(VerticalAlign.Center)
          }, (idx: number) => String(idx))
        }
        .width('100%')
        .backgroundColor($r('app.color.card'))
        .borderRadius(Radius.card)
        .border({ width: Sizes.hairline, color: $r('app.color.border_subtle') })
        .clip(true)
      } else if (this.variant === 'cards') {
        Column({ space: Space.xs }) {
          ForEach(this.rowIndexes(), (idx: number) => {
            Column({ space: 8 }) {
              Row({ space: 8 }) {
                this.bar(idx % 2 === 0 ? '58%' : '46%', 14, 6)
                Blank()
                this.bar(52, 18, 9)
              }.width('100%').alignItems(VerticalAlign.Center)
              this.bar(idx % 2 === 0 ? '86%' : '74%', 11, 5)
              this.bar('40%', 10, 5)
            }
            .width('100%')
            .padding(14)
            .alignItems(HorizontalAlign.Start)
            .backgroundColor($r('app.color.card'))
            .borderRadius(Radius.card)
            .border({ width: Sizes.hairline, color: $r('app.color.border_subtle') })
          }, (idx: number) => String(idx))
        }.width('100%')
      } else {
        Column({ space: 0 }) {
          ForEach(this.rowIndexes(), (idx: number) => {
            Row({ space: 12 }) {
              this.bar(28, 28, 8)
              Column({ space: 6 }) {
                this.bar(idx % 2 === 0 ? '62%' : '48%', 13, 6)
                this.bar(idx % 2 === 0 ? '38%' : '30%', 10, 5)
              }.layoutWeight(1).alignItems(HorizontalAlign.Start)
            }
            .width('100%')
            .padding({ left: 14, right: 14, top: 12, bottom: 12 })
            .border({
              width: { top: idx === 0 ? 0 : Sizes.hairline },
              color: $r('app.color.separator')
            })
            .alignItems(VerticalAlign.Center)
          }, (idx: number) => String(idx))
        }
        .width('100%')
        .backgroundColor($r('app.color.card'))
        .borderRadius(Radius.card)
        .border({ width: Sizes.hairline, color: $r('app.color.border_subtle') })
        .clip(true)
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Center)
    .padding({ top: Space.xs, bottom: Space.sm })
    .accessibilityGroup(true)
    .accessibilityText(this.label || '正在加载')
    .onAppear(() => {
      this.pulse = true;
    })
  }
}

/**
 * Unified HarmonyOS-native empty state card with tinted icon badge, crisp typography, and optional CTA.
 */
@Component
export struct NativeEmptyState {
  @Prop title: string = '';
  @Prop subtitle: string = '';
  icon: Resource | undefined = undefined;
  @Prop actionLabel: string = '';
  @Prop actionKind: 'primary' | 'secondary' = 'secondary';
  @Prop compact: boolean = false;
  onAction: () => void = () => {};

  build() {
    Column({ space: Space.xs }) {
      if (this.icon !== undefined) {
        Stack({ alignContent: Alignment.Center }) {
          Image(this.icon)
            .width(this.compact ? 20 : 24)
            .height(this.compact ? 20 : 24)
            .objectFit(ImageFit.Contain)
            .opacity(0.72)
            .accessibilityLevel('no')
        }
        .width(this.compact ? 42 : 52)
        .height(this.compact ? 42 : 52)
        .backgroundColor($r('app.color.control'))
        .borderRadius(Radius.full)
        .margin({ bottom: 4 })
      }
      if (this.title) {
        Text(this.title)
          .fontSize(this.compact ? FontSize.body : FontSize.headline)
          .lineHeight(this.compact ? LineHeight.body : LineHeight.headline)
          .fontWeight(Weight.semibold)
          .fontColor($r('app.color.ink'))
          .textAlign(TextAlign.Center)
      }
      if (this.subtitle) {
        Text(this.subtitle)
          .fontSize(FontSize.callout)
          .lineHeight(LineHeight.callout)
          .fontColor($r('app.color.muted'))
          .textAlign(TextAlign.Center)
          .constraintSize({ maxWidth: 280 })
      }
      if (this.actionLabel) {
        Row() {
          AppButton({
            label: this.actionLabel,
            kind: this.actionKind,
            compact: true,
            onTap: () => this.onAction()
          })
        }.padding({ top: Space.xs })
      }
    }
    .width('100%')
    .padding({
      left: Space.lg,
      right: Space.lg,
      top: this.compact ? Space.lg : Space.xl,
      bottom: this.compact ? Space.lg : Space.xl
    })
    .alignItems(HorizontalAlign.Center)
    .backgroundColor($r('app.color.card'))
    .borderRadius(Radius.card)
    .border({ width: Sizes.hairline, color: $r('app.color.border_subtle') })
  }
}

/**
 * Unified HarmonyOS-native inline error notice banner with soft danger surface and optional retry button.
 */
@Component
export struct NativeErrorBanner {
  @Prop title: string = '';
  @Prop message: string = '';
  @Prop actionLabel: string = '';
  onAction: () => void = () => {};

  build() {
    Column({ space: Space.xs }) {
      Row({ space: Space.xs }) {
        Row()
          .width(7)
          .height(7)
          .borderRadius(4)
          .backgroundColor($r('app.color.danger'))
          .flexShrink(0)
          .accessibilityLevel('no')
        Text(this.title || this.message)
          .fontSize(FontSize.callout)
          .lineHeight(LineHeight.callout)
          .fontWeight(this.title ? Weight.semibold : Weight.medium)
          .fontColor($r('app.color.ink'))
          .layoutWeight(1)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      if (this.title && this.message) {
        Text(this.message)
          .fontSize(FontSize.caption)
          .lineHeight(LineHeight.caption)
          .fontColor($r('app.color.muted'))
          .width('100%')
      }

      if (this.actionLabel) {
        Row() {
          AppButton({
            label: this.actionLabel,
            kind: 'secondary',
            compact: true,
            onTap: () => this.onAction()
          })
        }.padding({ top: 2 })
      }
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 12, bottom: 12 })
    .alignItems(HorizontalAlign.Start)
    .backgroundColor($r('app.color.danger_bg'))
    .borderRadius(Radius.card)
    .border({ width: Sizes.hairline, color: $r('app.color.danger_border') })
  }
}
