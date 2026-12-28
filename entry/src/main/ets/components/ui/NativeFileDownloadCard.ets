import { FontSize, LineHeight, Radius, Sizes, Space, Weight } from '../../common/Theme';
import { AppButton } from './AppButton';
import { BadgeTone, StatusBadge } from './StatusBadge';

function extractFileExt(name: string): string {
  const clean = name.trim();
  if (!clean) return '';
  const base = clean.split('/').pop() || clean;
  const lower = base.toLowerCase();
  if (lower.endsWith('.tar.gz')) return 'TAR.GZ';
  if (lower.endsWith('.tar.xz')) return 'TAR.XZ';
  if (lower.endsWith('.tar.bz2')) return 'TAR.BZ2';
  const dot = base.lastIndexOf('.');
  if (dot <= 0 || dot >= base.length - 1) return '';
  const ext = base.slice(dot + 1).toUpperCase();
  return ext.length <= 8 ? ext : ext.slice(0, 8);
}

function describeFileKind(ext: string, mimeType: string): string {
  if (ext === 'HAP' || ext === 'HSP' || ext === 'APP') return '鸿蒙安装包';
  if (ext === 'APK' || ext === 'AAB') return 'Android 安装包';
  if (ext === 'IPA') return 'iOS 安装包';
  if (ext === 'DMG' || ext === 'PKG') return 'macOS 安装包';
  if (ext === 'EXE' || ext === 'MSI') return 'Windows 安装包';
  if (ext === 'ZIP' || ext === 'RAR' || ext === '7Z' || ext === 'GZ' || ext === 'TAR' ||
    ext === 'TAR.GZ' || ext === 'TAR.XZ' || ext === 'TAR.BZ2' || ext === 'TGZ') return '压缩归档';
  if (ext === 'PDF') return 'PDF 文档';
  if (ext === 'DOC' || ext === 'DOCX' || ext === 'PPT' || ext === 'PPTX' || ext === 'XLS' || ext === 'XLSX') return '办公文档';
  if (ext === 'SO' || ext === 'DYLIB' || ext === 'DLL' || ext === 'A' || ext === 'O' || ext === 'WASM') return '二进制库';
  if (ext === 'DB' || ext === 'SQLITE' || ext === 'SQLITE3') return '数据库文件';
  if (ext === 'BIN' || ext === 'IMG' || ext === 'ISO') return '镜像 / 二进制';
  if (mimeType && mimeType !== 'application/octet-stream') return mimeType;
  return '二进制文件';
}

function fileBadgeTone(ext: string): BadgeTone {
  if (ext === 'HAP' || ext === 'HSP' || ext === 'APP' || ext === 'APK' || ext === 'IPA' || ext === 'DMG' || ext === 'PKG') {
    return 'info';
  }
  if (ext === 'ZIP' || ext === 'RAR' || ext === '7Z' || ext === 'GZ' || ext === 'TAR' ||
    ext === 'TAR.GZ' || ext === 'TAR.XZ' || ext === 'TAR.BZ2' || ext === 'TGZ') {
    return 'warning';
  }
  if (ext === 'PDF' || ext === 'DOC' || ext === 'DOCX' || ext === 'XLS' || ext === 'XLSX' || ext === 'PPT' || ext === 'PPTX') {
    return 'success';
  }
  return 'neutral';
}

function formatByteSize(bytes: number): string {
  if (!Number.isFinite(bytes) || bytes <= 0) return '';
  if (bytes < 1024) return Math.round(bytes) + ' B';
  if (bytes < 1024 * 1024) return (bytes / 1024).toFixed(1) + ' KB';
  if (bytes < 1024 * 1024 * 1024) return (bytes / (1024 * 1024)).toFixed(1) + ' MB';
  return (bytes / (1024 * 1024 * 1024)).toFixed(2) + ' GB';
}

/**
 * HarmonyOS-native centered file download & action hero card.
 * Used for binary workspace files (e.g. .hap, .dmg, .bin) and non-media chat attachments.
 */
@Component
export struct NativeFileDownloadCard {
  @Prop fileName: string = '';
  @Prop filePath: string = '';
  @Prop mimeType: string = '';
  @Prop sizeBytes: number = 0;
  @Prop hint: string = '此文件为二进制格式，暂不支持文本预览。可保存至本机“文件管理”或直接系统分享。';
  @Prop busy: boolean = false;
  @Prop statusText: string = '';
  @Prop extraActionLabel: string = '';
  @Prop showEncodingFallback: boolean = false;
  @Prop showRetry: boolean = false;
  onSave: () => void = () => {};
  onShare: () => void = () => {};
  onCopyPath: () => void = () => {};
  onExtraAction: () => void = () => {};
  onEncodingFallback: () => void = () => {};
  onRetry: () => void = () => {};

  private displayName(): string {
    if (this.fileName.trim()) return this.fileName.trim();
    if (this.filePath.trim()) return this.filePath.split('/').pop() || this.filePath.trim();
    return '未命名文件';
  }

  private fileExt(): string {
    return extractFileExt(this.displayName());
  }

  private emblemBg(): ResourceColor {
    const tone = fileBadgeTone(this.fileExt());
    if (tone === 'info') return $r('app.color.info_bg');
    if (tone === 'warning') return $r('app.color.warning_bg');
    if (tone === 'success') return $r('app.color.success_bg');
    return $r('app.color.control');
  }

  private emblemTextColor(): ResourceColor {
    const tone = fileBadgeTone(this.fileExt());
    if (tone === 'info') return $r('app.color.info');
    if (tone === 'warning') return $r('app.color.warning');
    if (tone === 'success') return $r('app.color.success');
    return $r('app.color.ink');
  }

  private isErrorStatus(): boolean {
    return this.statusText.includes('失败') || this.statusText.includes('错误') || this.statusText.includes('异常');
  }

  build() {
    Scroll() {
      Column({ space: Space.md }) {
        // Centered HarmonyOS native file hero card
        Column({ space: Space.sm }) {
          // File type squircle emblem
          Column({ space: 4 }) {
            Image($r('app.media.ui_tool_file'))
              .width(26)
              .height(26)
              .objectFit(ImageFit.Contain)
              .opacity(0.82)
              .accessibilityLevel('no')
            if (this.fileExt()) {
              Text(this.fileExt())
                .fontSize(FontSize.badge)
                .lineHeight(LineHeight.badge)
                .fontWeight(Weight.bold)
                .fontFamily('monospace')
                .fontColor(this.emblemTextColor())
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
          }
          .width(76)
          .height(76)
          .justifyContent(FlexAlign.Center)
          .alignItems(HorizontalAlign.Center)
          .backgroundColor(this.emblemBg())
          .borderRadius(22)
          .border({ width: Sizes.hairline, color: $r('app.color.border_subtle') })
          .margin({ bottom: 4 })

          // Full filename (never cruelly clipped to 12 chars)
          Text(this.displayName())
            .fontSize(FontSize.headline)
            .lineHeight(LineHeight.headline)
            .fontWeight(Weight.semibold)
            .fontColor($r('app.color.ink'))
            .textAlign(TextAlign.Center)
            .wordBreak(WordBreak.BREAK_ALL)
            .maxLines(3)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')

          // File category + size pills
          Row({ space: Space.xs }) {
            StatusBadge({
              text: describeFileKind(this.fileExt(), this.mimeType),
              tone: fileBadgeTone(this.fileExt())
            })
            if (formatByteSize(this.sizeBytes)) {
              StatusBadge({
                text: formatByteSize(this.sizeBytes),
                tone: 'neutral'
              })
            }
          }
          .justifyContent(FlexAlign.Center)

          // Calm guidance copy
          if (this.hint) {
            Text(this.hint)
              .fontSize(FontSize.callout)
              .lineHeight(LineHeight.callout)
              .fontColor($r('app.color.muted'))
              .textAlign(TextAlign.Center)
              .constraintSize({ maxWidth: 300 })
              .padding({ top: 2 })
          }

          // Tap-to-copy full path pill
          if (this.filePath) {
            Row({ space: Space.xs }) {
              Text(this.filePath)
                .fontSize(FontSize.caption)
                .lineHeight(LineHeight.caption)
                .fontFamily('monospace')
                .fontColor($r('app.color.muted'))
                .maxLines(2)
                .wordBreak(WordBreak.BREAK_ALL)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1)
              Image($r('app.media.ui_copy'))
                .width(14)
                .height(14)
                .objectFit(ImageFit.Contain)
                .opacity(0.6)
                .flexShrink(0)
                .accessibilityLevel('no')
            }
            .width('100%')
            .padding({ left: 12, right: 12, top: 8, bottom: 8 })
            .backgroundColor($r('app.color.group'))
            .borderRadius(Radius.tool)
            .border({ width: Sizes.hairline, color: $r('app.color.border_subtle') })
            .alignItems(VerticalAlign.Center)
            .stateStyles({
              normal: { .opacity(1) },
              pressed: { .opacity(0.72) }
            })
            .accessibilityText('复制文件路径')
            .onClick(() => this.onCopyPath())
          }

          // Live download / save feedback pill
          if (this.busy || this.statusText) {
            Row({ space: 6 }) {
              if (this.busy) {
                LoadingProgress()
                  .width(14)
                  .height(14)
                  .color($r('app.color.primary_text'))
                  .accessibilityLevel('no')
              } else {
                Row()
                  .width(6)
                  .height(6)
                  .borderRadius(3)
                  .backgroundColor(this.isErrorStatus() ? $r('app.color.danger') : $r('app.color.success'))
                  .accessibilityLevel('no')
              }
              Text(this.statusText || '正在下载…')
                .fontSize(FontSize.caption)
                .lineHeight(LineHeight.caption)
                .fontWeight(Weight.medium)
                .fontColor(this.isErrorStatus() ? $r('app.color.danger') : $r('app.color.ink'))
                .maxLines(2)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1)
            }
            .width('100%')
            .padding({ left: 12, right: 12, top: 8, bottom: 8 })
            .backgroundColor(this.isErrorStatus() ? $r('app.color.danger_bg') : $r('app.color.info_bg'))
            .borderRadius(Radius.tool)
            .border({
              width: Sizes.hairline,
              color: this.isErrorStatus() ? $r('app.color.danger_border') : $r('app.color.border_subtle')
            })
            .alignItems(VerticalAlign.Center)
          }

          Divider()
            .strokeWidth(Sizes.hairline)
            .color($r('app.color.separator'))
            .margin({ top: Space.xs, bottom: Space.xxs })

          // Primary download + share actions integrated right into the card
          Row({ space: Space.xs }) {
            Column() {
              AppButton({
                label: this.busy ? '下载保存中…' : '保存到文件',
                kind: 'primary',
                fill: true,
                disabled: this.busy,
                onTap: () => this.onSave()
              })
            }.layoutWeight(5)
            Column() {
              AppButton({
                label: '分享',
                kind: 'secondary',
                fill: true,
                disabled: this.busy,
                onTap: () => this.onShare()
              })
            }.layoutWeight(4)
          }.width('100%')

          if (this.extraActionLabel) {
            AppButton({
              label: this.extraActionLabel,
              kind: 'secondary',
              compact: true,
              fill: true,
              disabled: this.busy,
              onTap: () => this.onExtraAction()
            })
          }
        }
        .width('100%')
        .constraintSize({ maxWidth: 440 })
        .padding({ left: 20, right: 20, top: 28, bottom: 20 })
        .alignItems(HorizontalAlign.Center)
        .backgroundColor($r('app.color.card'))
        .borderRadius(Radius.bubble)
        .border({ width: Sizes.hairline, color: $r('app.color.border_subtle') })

        // Subtle secondary utility row (encoding fallback / retry) outside the hero card
        if (this.showEncodingFallback || this.showRetry) {
          Row({ space: Space.sm }) {
            if (this.showEncodingFallback) {
              Button('按 GB18030 尝试', { type: ButtonType.Capsule, stateEffect: true })
                .fontSize(FontSize.caption)
                .fontWeight(Weight.medium)
                .fontColor($r('app.color.muted'))
                .backgroundColor($r('app.color.card'))
                .border({ width: Sizes.hairline, color: $r('app.color.border_subtle'), radius: Radius.full })
                .padding({ left: 12, right: 12, top: 6, bottom: 6 })
                .onClick(() => this.onEncodingFallback())
            }
            if (this.showRetry) {
              Button('重新读取', { type: ButtonType.Capsule, stateEffect: true })
                .fontSize(FontSize.caption)
                .fontWeight(Weight.medium)
                .fontColor($r('app.color.muted'))
                .backgroundColor($r('app.color.card'))
                .border({ width: Sizes.hairline, color: $r('app.color.border_subtle'), radius: Radius.full })
                .padding({ left: 12, right: 12, top: 6, bottom: 6 })
                .onClick(() => this.onRetry())
            }
          }
          .justifyContent(FlexAlign.Center)
        }
      }
      .width('100%')
      .constraintSize({ minHeight: '100%' })
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)
      .padding({ top: Space.md, bottom: Space.xl })
    }
    .width('100%')
    .layoutWeight(1)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
  }
}
