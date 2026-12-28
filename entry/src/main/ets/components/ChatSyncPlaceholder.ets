import { FontSize, LineHeight, Radius, Sizes, Space, Weight } from '../common/Theme';
import { AppButton } from './ui/AppButton';

@Component
export struct ChatSyncPlaceholder {
  @Prop ready: boolean = true;
  @Prop statusText: string = '';
  @Prop errorText: string = '';
  @State private pulse: boolean = false;
  onRetry: () => void = () => {};

  private hasError(): boolean {
    return this.errorText.trim().length > 0;
  }

  private subtitleText(): string {
    if (this.hasError()) return this.errorText.trim();
    const cleaned = this.statusText.trim();
    if (cleaned && cleaned !== '正在同步会话' && cleaned !== '正在同步会话…' && cleaned !== '正在同步…') {
      return cleaned;
    }
    return this.ready ? '正在拉取对话记录' : '正在连接工作环境';
  }

  @Builder
  skeletonBar(widthValue: Length, heightVp: number = 12, radiusVp: number = 6) {
    Row()
      .width(widthValue)
      .height(heightVp)
      .borderRadius(radiusVp)
      .backgroundColor($r('app.color.control'))
      .opacity(this.pulse ? 0.42 : 0.88)
      .animation({
        duration: 1050,
        curve: Curve.EaseInOut,
        iterations: -1,
        playMode: PlayMode.Alternate
      })
  }

  @Builder
  userBubbleSkeleton(widthValue: Length, secondLineWidth: Length) {
    Row() {
      Blank()
      Column({ space: 8 }) {
        this.skeletonBar('100%', 12, 6)
        this.skeletonBar(secondLineWidth, 12, 6)
      }
      .width(widthValue)
      .alignItems(HorizontalAlign.Start)
      .padding({ left: 14, right: 14, top: 12, bottom: 12 })
      .backgroundColor($r('app.color.bubble'))
      .borderRadius({ topLeft: 18, topRight: 18, bottomLeft: 18, bottomRight: 6 })
    }
    .width('100%')
  }

  @Builder
  assistantBlockSkeleton(withCard: boolean, fadeOpacity: number) {
    Column({ space: 10 }) {
      Row({ space: 8 }) {
        this.skeletonBar(64, 18, 9)
        this.skeletonBar(96, 12, 6)
      }
      .alignItems(VerticalAlign.Center)

      Column({ space: 8 }) {
        this.skeletonBar('94%', 12, 6)
        this.skeletonBar('86%', 12, 6)
        this.skeletonBar('62%', 12, 6)
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)

      if (withCard) {
        Column({ space: 8 }) {
          Row({ space: 8 }) {
            this.skeletonBar(18, 18, 5)
            this.skeletonBar('44%', 12, 6)
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
          this.skeletonBar('90%', 11, 5)
          this.skeletonBar('72%', 11, 5)
        }
        .width('100%')
        .padding(14)
        .backgroundColor($r('app.color.card'))
        .borderRadius(Radius.card)
        .border({ width: Sizes.hairline, color: $r('app.color.border_subtle') })
        .alignItems(HorizontalAlign.Start)
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .opacity(fadeOpacity)
  }

  build() {
    if (this.hasError()) {
      Column({ space: Space.sm }) {
        Column({ space: Space.xs }) {
          Row({ space: Space.xs }) {
            Row()
              .width(8)
              .height(8)
              .borderRadius(4)
              .backgroundColor($r('app.color.danger'))
            Text('暂时无法同步对话')
              .fontSize(FontSize.body)
              .lineHeight(LineHeight.body)
              .fontWeight(Weight.semibold)
              .fontColor($r('app.color.ink'))
          }
          .alignItems(VerticalAlign.Center)

          Text(this.subtitleText())
            .fontSize(FontSize.callout)
            .lineHeight(LineHeight.callout)
            .fontColor($r('app.color.muted'))
            .width('100%')
            .maxLines(4)
            .textOverflow({ overflow: TextOverflow.Ellipsis })

          Row() {
            AppButton({
              label: '重新连接',
              kind: 'secondary',
              compact: true,
              onTap: () => this.onRetry()
            })
          }
          .padding({ top: Space.xxs })
        }
        .width('100%')
        .padding(Space.md)
        .alignItems(HorizontalAlign.Start)
        .backgroundColor($r('app.color.danger_bg'))
        .borderRadius(Radius.card)
        .border({ width: Sizes.hairline, color: $r('app.color.danger_border') })
      }
      .width('100%')
      .padding({ left: Space.md, right: Space.md, top: Space.xl, bottom: Space.lg })
    } else {
      Column({ space: 22 }) {
        Row({ space: 6 }) {
          LoadingProgress()
            .width(14)
            .height(14)
            .color($r('app.color.muted'))
          Text(this.subtitleText())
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

        this.userBubbleSkeleton('66%', '58%')
        this.assistantBlockSkeleton(true, 0.96)
        this.userBubbleSkeleton('52%', '74%')
        this.assistantBlockSkeleton(false, 0.52)
      }
      .width('100%')
      .alignItems(HorizontalAlign.Center)
      .padding({ left: Space.md, right: Space.md, top: Space.md, bottom: Space.xl })
      .accessibilityGroup(true)
      .accessibilityText(this.subtitleText())
      .onAppear(() => {
        this.pulse = true;
      })
    }
  }
}
