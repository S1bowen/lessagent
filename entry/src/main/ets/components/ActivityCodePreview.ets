import { FontSize, LineHeight, Radius, Sizes, Space, Weight } from '../common/Theme';
import { detectCodeLanguage, SyntaxToken, SyntaxTokenKind, tokenizeCodeLine } from '../protocol/FilePreview';

const MAX_INLINE_PREVIEW_LINES: number = 160;

export interface ParsedPreviewLine {
  lineNo: string;
  text: string;
}

export interface ParsedCodePreview {
  rangeBadge: string;
  extBadge: string;
  language: string;
  totalLines: number;
  truncatedCount: number;
  lines: ParsedPreviewLine[];
}

export function extractPreviewFileName(title: string): string {
  const cleaned = (title || '').trim();
  const match = /([A-Za-z0-9_.\-/]+\.[A-Za-z0-9]{1,8})(?:\s|$|:|\)|）)/.exec(cleaned);
  if (match && match[1]) return match[1];
  return cleaned;
}

export function extractFileExtensionBadge(title: string): string {
  const file = extractPreviewFileName(title);
  const dot = file.lastIndexOf('.');
  if (dot < 0 || dot === file.length - 1) return '';
  const ext = file.slice(dot + 1).toUpperCase();
  if (ext.length > 6) return '';
  return ext;
}

export function isInlineFileCodePreview(kind: string, title: string, body: string): boolean {
  if (!body || body.trim().length === 0) return false;
  if (kind === 'file_read' || kind === 'view_file' || kind === 'read_file') return true;
  if (title.startsWith('已读取 ') || title.startsWith('正在读取 ') || title.startsWith('Read ')) return true;
  const file = extractPreviewFileName(title);
  if (detectCodeLanguage(file) !== '') return true;
  return false;
}

export function parseCodePreviewContent(title: string, rawBody: string): ParsedCodePreview {
  const file = extractPreviewFileName(title);
  const language = detectCodeLanguage(file);
  const extBadge = extractFileExtensionBadge(title);
  const normalized = (rawBody || '').replace(/\r\n/g, '\n').replace(/\r/g, '\n');
  const rawLines = normalized.split('\n');

  let startIndex = 0;
  let startLineNum = 1;
  let rangeBadge = '';
  if (rawLines.length > 0) {
    const headerMatch = /^Showing lines (\d+)-(\d+)(?: of (\d+))?/i.exec(rawLines[0].trim());
    if (headerMatch) {
      startIndex = 1;
      startLineNum = Number(headerMatch[1]) || 1;
      rangeBadge = 'L' + headerMatch[1] + '–' + headerMatch[2];
    }
  }

  let endIndex = rawLines.length;
  while (endIndex > startIndex && rawLines[endIndex - 1] === '') {
    endIndex -= 1;
  }

  const totalLines = Math.max(0, endIndex - startIndex);
  const visibleCount = Math.min(totalLines, MAX_INLINE_PREVIEW_LINES);
  const truncatedCount = Math.max(0, totalLines - visibleCount);
  const lines: ParsedPreviewLine[] = [];

  for (let i = 0; i < visibleCount; i += 1) {
    const rawLine = rawLines[startIndex + i];
    const numbered = /^\s*(\d+)\t(.*)$/.exec(rawLine);
    if (numbered) {
      lines.push({ lineNo: numbered[1], text: numbered[2] });
    } else {
      lines.push({ lineNo: String(startLineNum + i), text: rawLine });
    }
  }

  return {
    rangeBadge,
    extBadge,
    language,
    totalLines,
    truncatedCount,
    lines
  };
}

@Component
export struct ActivityCodePreview {
  @StorageProp('t3CodeFontSize') storedCodeFontSize: number = 13;
  @StorageProp('t3SystemColorMode') systemColorMode: number = -1;
  @StorageProp('t3AppearanceMode') appearanceMode: string = '';
  @Prop title: string = '';
  @Prop content: string = '';

  private isDark(): boolean {
    if (this.appearanceMode === 'dark') return true;
    if (this.appearanceMode === 'light') return false;
    return this.systemColorMode === 0;
  }

  private effectiveFontSize(): number {
    const base = Number.isFinite(this.storedCodeFontSize) ? this.storedCodeFontSize : 13;
    return Math.min(Math.max(base - 1, 10.5), 14);
  }

  private effectiveLineHeight(): string {
    return String(Math.round(this.effectiveFontSize() + 7)) + 'fp';
  }

  private tokenColor(kind: SyntaxTokenKind): ResourceColor {
    if (kind === 'plain') return $r('app.color.ink');
    const dark = this.isDark();
    if (kind === 'keyword') return dark ? '#c792ea' : '#7c3aed';
    if (kind === 'string') return dark ? '#c3e88d' : '#15803d';
    if (kind === 'comment') return dark ? '#7a8499' : '#6b7280';
    if (kind === 'number') return dark ? '#f78c6c' : '#c2410c';
    if (kind === 'type') return dark ? '#82aaff' : '#0369a1';
    return $r('app.color.ink');
  }

  private gutterWidth(total: number, lines: ParsedPreviewLine[]): number {
    let maxDigits = String(Math.max(total, 1)).length;
    if (lines.length > 0) {
      const lastLen = lines[lines.length - 1].lineNo.length;
      if (lastLen > maxDigits) maxDigits = lastLen;
    }
    return Math.max(26, maxDigits * 7 + 12);
  }

  @Builder
  codeRow(entry: ParsedPreviewLine, lang: string, gutterW: number) {
    Row({ space: 0 }) {
      Text(entry.lineNo)
        .width(gutterW)
        .textAlign(TextAlign.End)
        .padding({ right: 8 })
        .fontSize(Math.max(10, this.effectiveFontSize() - 1))
        .lineHeight(this.effectiveLineHeight())
        .fontFamily('monospace')
        .fontColor($r('app.color.muted_tertiary'))
        .flexShrink(0)
        .accessibilityLevel('no')

      Row()
        .width(Sizes.hairline)
        .height(Math.round(this.effectiveFontSize() + 7))
        .backgroundColor($r('app.color.border_subtle'))
        .margin({ right: 10 })
        .flexShrink(0)
        .accessibilityLevel('no')

      if (lang && entry.text && entry.text.length <= 600) {
        Text() {
          ForEach(tokenizeCodeLine(entry.text, lang), (tok: SyntaxToken, tokIdx: number) => {
            Span(tok.text).fontColor(this.tokenColor(tok.kind))
          }, (_tok: SyntaxToken, tokIdx: number) => String(tokIdx))
        }
        .fontSize(this.effectiveFontSize())
        .lineHeight(this.effectiveLineHeight())
        .fontFamily('monospace')
        .maxLines(1)
        .copyOption(CopyOptions.LocalDevice)
      } else {
        Text(entry.text || ' ')
          .fontSize(this.effectiveFontSize())
          .lineHeight(this.effectiveLineHeight())
          .fontFamily('monospace')
          .fontColor($r('app.color.ink'))
          .maxLines(1)
          .copyOption(CopyOptions.LocalDevice)
      }
    }
    .alignItems(VerticalAlign.Center)
    .padding({ right: 14 })
  }

  build() {
    Column({ space: 0 }) {
      if (this.content.trim().length === 0) {
        Text('（文件内容为空）')
          .fontSize(FontSize.caption)
          .lineHeight(LineHeight.caption)
          .fontColor($r('app.color.muted'))
          .padding(Space.sm)
          .width('100%')
      } else {
        this.renderParsed(parseCodePreviewContent(this.title, this.content))
      }
    }
    .width('100%')
    .backgroundColor($r('app.color.screen'))
  }

  @Builder
  renderParsed(parsed: ParsedCodePreview) {
    Column({ space: 0 }) {
      if (parsed.extBadge || parsed.rangeBadge || parsed.totalLines > 0) {
        Row({ space: 6 }) {
          if (parsed.extBadge) {
            Text(parsed.extBadge)
              .fontSize(10)
              .fontWeight(Weight.semibold)
              .fontColor($r('app.color.muted'))
              .backgroundColor($r('app.color.control'))
              .borderRadius(5)
              .padding({ left: 6, right: 6, top: 2, bottom: 2 })
              .maxLines(1)
          }
          if (parsed.rangeBadge) {
            Text(parsed.rangeBadge)
              .fontSize(10)
              .fontFamily('monospace')
              .fontColor($r('app.color.muted'))
              .maxLines(1)
          }
          Text(String(parsed.totalLines) + ' 行')
            .fontSize(10)
            .fontColor($r('app.color.muted_tertiary'))
            .maxLines(1)
        }
        .width('100%')
        .padding({ left: 10, right: 10, top: 5, bottom: 5 })
        .backgroundColor($r('app.color.group'))
        .border({ width: { bottom: Sizes.hairline }, color: $r('app.color.border_subtle') })
        .alignItems(VerticalAlign.Center)
      }

      Scroll() {
        Scroll() {
          Column({ space: 0 }) {
            ForEach(parsed.lines, (entry: ParsedPreviewLine, idx: number) => {
              this.codeRow(entry, parsed.language, this.gutterWidth(parsed.totalLines, parsed.lines))
            }, (entry: ParsedPreviewLine, idx: number) => String(idx) + ':' + entry.lineNo)
          }
          .alignItems(HorizontalAlign.Start)
          .padding({ top: 8, bottom: 8 })
        }
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .align(Alignment.TopStart)
        .width('100%')
      }
      .scrollable(ScrollDirection.Vertical)
      .scrollBar(BarState.Auto)
      .edgeEffect(EdgeEffect.Spring)
      .constraintSize({ maxHeight: 280 })
      .width('100%')

      if (parsed.truncatedCount > 0) {
        Row() {
          Text('… 还有 ' + String(parsed.truncatedCount) + ' 行，可点右上角复制查看全文')
            .fontSize(11)
            .fontColor($r('app.color.muted'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .width('100%')
        .padding({ left: 10, right: 10, top: 6, bottom: 6 })
        .backgroundColor($r('app.color.group'))
        .border({ width: { top: Sizes.hairline }, color: $r('app.color.border_subtle') })
      }
    }
    .width('100%')
  }
}
