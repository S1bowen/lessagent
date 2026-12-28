import { FontSize, LineHeight, Opacity, Radius, Sizes, Space, Weight } from '../common/Theme';
import {
  BackgroundTaskOpenTarget,
  backgroundTaskEnvironmentLabel,
  backgroundTaskOpenTarget,
  PendingBackgroundTaskView
} from '../protocol/FloatingStatus';
import { AppButton } from './ui/AppButton';
import { NativeEmptyState } from './ui/NativeStateView';
import { StatusBadge } from './ui/StatusBadge';
import { TopBar } from './ui/TopBar';

function kindLabel(kind: string): string {
  if (kind === 'subagent') return '子 Agent';
  if (kind === 'command') return '命令';
  if (kind === 'monitor') return '监控';
  return '后台任务';
}

function kindIcon(kind: string): Resource {
  if (kind === 'subagent') return $r('app.media.ui_subagents');
  if (kind === 'monitor') return $r('app.media.ui_clock');
  return $r('app.media.ui_terminal');
}

interface BackgroundWorkStats {
  total: number;
  subagents: number;
  commands: number;
  monitors: number;
  awaited: number;
}

@Component
export struct ThreadBackgroundWorkPanel {
  @Prop tasks: PendingBackgroundTaskView[] = [];
  @Prop currentEnvironmentLabel: string = '';
  @Prop canOperate: boolean = false;
  @Prop stopPending: boolean = false;
  @Prop busy: boolean = false;
  onClose: () => void = () => {};
  onOpenThread: (threadId: string, remoteEnvironmentId?: string, remoteLabel?: string) => void = () => {};
  onStopAll: () => void = () => {};

  private openTarget(task: PendingBackgroundTaskView): BackgroundTaskOpenTarget | undefined {
    return backgroundTaskOpenTarget(task);
  }

  private isRemoteTask(task: PendingBackgroundTaskView): boolean {
    return (task.remoteEnvironmentId || '').trim() !== '';
  }

  private environmentBadgeText(task: PendingBackgroundTaskView): string {
    const label = backgroundTaskEnvironmentLabel(task, this.currentEnvironmentLabel);
    if (!label) return '';
    return this.isRemoteTask(task) ? '远端 · ' + label : label;
  }

  private taskStats(): BackgroundWorkStats {
    let subagents = 0;
    let commands = 0;
    let monitors = 0;
    let awaited = 0;
    for (let i = 0; i < this.tasks.length; i += 1) {
      const task = this.tasks[i];
      if (task.kind === 'subagent') subagents += 1;
      else if (task.kind === 'command') commands += 1;
      else if (task.kind === 'monitor') monitors += 1;
      if (task.awaited) awaited += 1;
    }
    return {
      total: this.tasks.length,
      subagents,
      commands,
      monitors,
      awaited
    };
  }

  private summarySubtitle(): string {
    const stats = this.taskStats();
    if (stats.total === 0) return '';
    const parts: string[] = [];
    if (stats.subagents > 0) parts.push('子 Agent ' + String(stats.subagents));
    if (stats.commands > 0) parts.push('命令 ' + String(stats.commands));
    if (stats.monitors > 0) parts.push('监控 ' + String(stats.monitors));
    if (stats.awaited > 0) parts.push('等待中 ' + String(stats.awaited));
    return parts.join(' · ');
  }

  private overviewHeadline(stats: BackgroundWorkStats): string {
    if (this.stopPending) return '正在停止后台工作…';
    if (stats.awaited > 0) {
      return stats.total === 1
        ? '1 项后台任务等待完成'
        : '正在等待 ' + String(stats.awaited) + ' / ' + String(stats.total) + ' 项后台任务';
    }
    return stats.total === 1
      ? '1 项后台任务运行中'
      : '正在运行 ' + String(stats.total) + ' 项后台任务';
  }

  private taskSemanticColor(task: PendingBackgroundTaskView): ResourceColor {
    if (task.awaited) return $r('app.color.warning');
    return $r('app.color.info');
  }

  private accessibilityLabelFor(task: PendingBackgroundTaskView): string {
    const target = this.openTarget(task);
    const env = this.environmentBadgeText(task);
    const suffix = env ? '，' + env : '';
    if (target !== undefined) {
      return '打开子 Agent：' + task.label + suffix;
    }
    return task.label + '，' + kindLabel(task.kind) + suffix;
  }

  @Builder
  overviewMetric(label: string, count: number, dotColor: ResourceColor, emphasize: boolean) {
    Row({ space: 5 }) {
      Row()
        .width(6)
        .height(6)
        .borderRadius(Radius.full)
        .backgroundColor(dotColor)
        .flexShrink(0)
        .accessibilityLevel('no')
      Text(label + ' ' + String(count))
        .fontSize(FontSize.caption)
        .lineHeight(LineHeight.caption)
        .fontWeight(emphasize ? Weight.semibold : Weight.regular)
        .fontColor(emphasize ? $r('app.color.ink') : $r('app.color.muted'))
        .maxLines(1)
    }
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  overviewCard(stats: BackgroundWorkStats) {
    Column({ space: Space.xs }) {
      Row({ space: Space.xs }) {
        LoadingProgress()
          .width(16)
          .height(16)
          .color(this.stopPending || stats.awaited > 0 ? $r('app.color.warning') : $r('app.color.info'))
          .flexShrink(0)
          .accessibilityLevel('no')
        Text(this.overviewHeadline(stats))
          .fontSize(FontSize.callout)
          .lineHeight(LineHeight.callout)
          .fontWeight(Weight.semibold)
          .fontColor($r('app.color.ink'))
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(String(stats.total) + ' 项')
          .fontSize(FontSize.caption)
          .lineHeight(LineHeight.caption)
          .fontWeight(Weight.semibold)
          .fontColor($r('app.color.muted'))
          .backgroundColor($r('app.color.control'))
          .borderRadius(Radius.full)
          .padding({ left: Space.xs, right: Space.xs, top: 2, bottom: 2 })
          .flexShrink(0)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Row({ space: Space.sm }) {
        if (stats.subagents > 0) {
          this.overviewMetric('子 Agent', stats.subagents, $r('app.color.info'), true)
        }
        if (stats.commands > 0) {
          this.overviewMetric('命令', stats.commands, $r('app.color.success'), false)
        }
        if (stats.monitors > 0) {
          this.overviewMetric('监控', stats.monitors, $r('app.color.warning'), false)
        }
        if (stats.awaited > 0) {
          this.overviewMetric('等待完成', stats.awaited, $r('app.color.warning'), true)
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .padding(Space.md)
    .alignItems(HorizontalAlign.Start)
    .backgroundColor($r('app.color.card'))
    .borderRadius(Radius.card)
    .border({ width: Sizes.hairline, color: $r('app.color.border_subtle') })
  }

  @Builder
  taskCard(task: PendingBackgroundTaskView) {
    Column() {
      Column({ space: Space.xs }) {
        Row({ space: Space.xs }) {
          LoadingProgress()
            .width(15)
            .height(15)
            .color(this.taskSemanticColor(task))
            .flexShrink(0)
            .accessibilityLevel('no')

          Row() {
            Image(kindIcon(task.kind))
              .width(14)
              .height(14)
              .objectFit(ImageFit.Contain)
              .opacity(0.78)
              .accessibilityLevel('no')
          }
          .width(22)
          .height(22)
          .borderRadius(Radius.badge)
          .backgroundColor($r('app.color.control'))
          .justifyContent(FlexAlign.Center)
          .alignItems(VerticalAlign.Center)
          .flexShrink(0)

          Text(task.label)
            .fontSize(FontSize.body)
            .lineHeight(LineHeight.body)
            .fontWeight(Weight.medium)
            .fontColor($r('app.color.ink'))
            .layoutWeight(1)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })

          StatusBadge({
            text: task.awaited ? '等待完成' : '运行中',
            tone: task.awaited ? 'warning' : 'info'
          })

          if (this.openTarget(task) !== undefined) {
            Image($r('app.media.ui_chevron_right'))
              .width(Sizes.chevron)
              .height(Sizes.chevron)
              .opacity(0.55)
              .flexShrink(0)
              .accessibilityLevel('no')
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        Row({ space: Space.xs }) {
          Text(kindLabel(task.kind) + (task.awaited ? ' · 等待结果返回' : ' · 后台执行中'))
            .fontSize(FontSize.caption)
            .lineHeight(LineHeight.caption)
            .fontColor($r('app.color.muted'))
            .layoutWeight(1)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })

          if (this.environmentBadgeText(task)) {
            StatusBadge({
              text: this.environmentBadgeText(task),
              tone: this.isRemoteTask(task) ? 'info' : 'neutral'
            })
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
      }
      .width('100%')
      .padding({ left: Space.sm + 2, right: Space.md, top: Space.sm + 2, bottom: Space.sm + 2 })
      .alignItems(HorizontalAlign.Start)
      .border({
        width: { left: 3 },
        color: { left: this.taskSemanticColor(task) }
      })
    }
    .width('100%')
    .backgroundColor($r('app.color.card'))
    .borderRadius(Radius.card)
    .border({
      width: Sizes.hairline,
      color: task.awaited ? $r('app.color.warning_border') : $r('app.color.border_subtle')
    })
    .clip(true)
    .stateStyles({
      normal: { .opacity(1) },
      pressed: { .opacity(this.openTarget(task) !== undefined ? Opacity.pressed : 1) }
    })
    .accessibilityText(this.accessibilityLabelFor(task))
    .onClick(() => {
      const target = this.openTarget(task);
      if (target !== undefined) {
        this.onOpenThread(
          target.threadId,
          target.remoteEnvironmentId || undefined,
          target.remoteLabel || undefined
        );
      }
    })
  }

  build() {
    Column() {
      TopBar({
        title: this.tasks.length > 0 ? '后台工作 · ' + String(this.tasks.length) : '后台工作',
        subtitle: this.summarySubtitle(),
        showBack: true,
        closeStyle: true,
        backLabel: '关闭后台工作',
        onBack: () => this.onClose()
      })
      Scroll() {
        Column({ space: Space.sm }) {
          if (!this.tasks.length) {
            NativeEmptyState({
              icon: $r('app.media.ui_clock'),
              title: '当前没有后台任务在运行',
              subtitle: '当子 Agent、后台命令或监控任务在后台执行时，会在这里实时展示。'
            })
          } else {
            this.overviewCard(this.taskStats())

            ForEach(this.tasks, (task: PendingBackgroundTaskView) => {
              this.taskCard(task)
            }, (task: PendingBackgroundTaskView) => task.taskId + '|' + task.kind + '|' + task.label + '|' +
              task.childThreadId + '|' + String(task.awaited) + '|' + (task.remoteEnvironmentId || '') + '|' +
              (task.remoteThreadId || '') + '|' + (task.remoteLabel || '') + '|' + this.currentEnvironmentLabel)

            if (this.canOperate) {
              Column() {
                AppButton({
                  label: this.stopPending ? '正在停止…' : '停止后台工作',
                  kind: 'danger',
                  fill: true,
                  loading: this.stopPending,
                  disabled: this.busy || this.stopPending,
                  onTap: () => this.onStopAll()
                })
              }.width('100%').padding({ top: Space.xs })
            }
          }
        }
        .padding({ left: Space.page, right: Space.page, top: Space.xs, bottom: Space.lg })
        .width('100%')
        .alignItems(HorizontalAlign.Start)
      }
      .layoutWeight(1)
      .width('100%')
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .align(Alignment.TopStart)
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.group'))
    .foregroundColor($r('app.color.ink'))
  }
}
