import { FontSize, LineHeight, Radius, Sizes, Space, Weight } from '../common/Theme';

/**
 * Official T3 Code native ArkUI brand header / wordmark component.
 * Renders a crisp monochrome rounded-square "T3" badge alongside the "T3 Code" wordmark
 * and an optional muted subtitle, strictly adhering to Theme.ets and WCAG AA color tokens.
 */
@Component
export struct T3BrandMark {
  @Prop compact: boolean = false;
  @Prop showIconBadge: boolean = true;
  @Prop subtitle: string = '';

  private badgeSizeVp(): number {
    return this.compact ? 24 : 30;
  }

  private badgeRadiusVp(): number {
    return this.compact ? Radius.badge : 8;
  }

  private accessibilityLabel(): string {
    return this.subtitle.length > 0 ? 'T3 Code，' + this.subtitle : 'T3 Code';
  }

  build() {
    Row({ space: this.compact ? Space.xs : 10 }) {
      if (this.showIconBadge) {
        Stack({ alignContent: Alignment.Center }) {
          Text('T3')
            .fontSize(this.compact ? FontSize.badge : FontSize.callout)
            .lineHeight(this.compact ? LineHeight.badge : LineHeight.callout)
            .fontWeight(Weight.bold)
            .fontColor($r('app.color.on_prominent'))
            .letterSpacing(-0.4)
            .maxLines(1)
        }
        .width(this.badgeSizeVp())
        .height(this.badgeSizeVp())
        .backgroundColor($r('app.color.prominent'))
        .borderRadius(this.badgeRadiusVp())
        .border({ width: Sizes.hairline, color: $r('app.color.border_subtle') })
        .flexShrink(0)
      }

      Column({ space: 1 }) {
        Row({ space: Space.xxs }) {
          Text('T3')
            .fontSize(this.compact ? FontSize.body : FontSize.headline)
            .lineHeight(this.compact ? LineHeight.body : LineHeight.headline)
            .fontWeight(Weight.bold)
            .fontColor($r('app.color.ink'))
            .letterSpacing(-0.3)
            .maxLines(1)
          Text('Code')
            .fontSize(this.compact ? FontSize.body : FontSize.headline)
            .lineHeight(this.compact ? LineHeight.body : LineHeight.headline)
            .fontWeight(Weight.medium)
            .fontColor($r('app.color.muted'))
            .letterSpacing(-0.2)
            .maxLines(1)
        }
        .alignItems(VerticalAlign.Center)

        if (this.subtitle.length > 0) {
          Text(this.subtitle)
            .fontSize(this.compact ? FontSize.badge : FontSize.caption)
            .lineHeight(this.compact ? LineHeight.badge : LineHeight.caption)
            .fontWeight(Weight.regular)
            .fontColor($r('app.color.muted'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .alignItems(HorizontalAlign.Start)
      .justifyContent(FlexAlign.Center)
    }
    .alignItems(VerticalAlign.Center)
    .accessibilityGroup(true)
    .accessibilityText(this.accessibilityLabel())
  }
}
