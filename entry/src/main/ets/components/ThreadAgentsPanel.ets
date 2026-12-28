import { FontSize, LineHeight, Opacity, Radius, Sizes, Space, Weight } from '../common/Theme';
import { formatWorkingDuration } from '../protocol/FloatingStatus';
import { SubagentView } from '../protocol/R4';
import {
  computeSubagentOverview,
  filterSubagentNodes,
  SubagentFilterKind,
  subagentFilterCount,
  SubagentOverviewStats,
  subagentStageSummary
} from '../protocol/SubagentUi';
import {
  buildSubagentTree,
  MAX_SUBAGENT_TREE_DEPTH,
  parseSubagentRecord,
  SubagentHierarchyInput,
  SubagentTreeNode,
  SubagentTreeResult
} from '../protocol/ThreadItems';
import { BadgeTone, StatusBadge } from './ui/StatusBadge';
import { TopBar } from './ui/TopBar';

function subagentStatusText(status: string): string {
  if (status === 'running') return '运行中';
  if (status === 'pending') return '排队中';
  if (status === 'waiting') return '等待中';
  if (status === 'idle') return '空闲';
  if (status === 'completed') return '已完成';
  if (status === 'failed') return '失败';
  if (status === 'cancelled') return '已取消';
  if (status === 'interrupted') return '已停止';
  return status || '未知';
}

function subagentStatusTone(status: string, parked: boolean = false): BadgeTone {
  if (parked && status === 'waiting') return 'warning';
  if (status === 'running' || status === 'pending' || status === 'waiting') return 'info';
  if (status === 'completed') return 'success';
  if (status === 'failed') return 'danger';
  return 'neutral';
}

@Component
export struct ThreadAgentsPanel {
  @Prop @Watch('syncTimer') subagents: SubagentView[] = [];
  @Prop @Watch('syncTimer') rawSubagents: Record<string, Object>[] = [];
  @Prop executionNodes: Record<string, Object>[] = [];
  @Prop busy: boolean = false;
  @Prop connected: boolean = false;
  @State private nowMs: number = Date.now();
  @State private activeFilter: SubagentFilterKind = 'all';
  @State private collapsedParentIds: string[] = [];
  private timerId: number = 0;
  private cachedSubagents: SubagentView[] | undefined = undefined;
  private cachedRawSubagents: Record<string, Object>[] | undefined = undefined;
  private cachedExecutionNodes: Record<string, Object>[] | undefined = undefined;
  private cachedTree: SubagentTreeResult | undefined = undefined;
  onClose: () => void = () => {};
  onOpenThread: (threadId: string, remoteEnvironmentId: string, remoteLabel: string) => void = () => {};
  onStopSubagent: (id: string) => void = () => {};

  aboutToAppear(): void {
    this.syncTimer();
  }

  aboutToDisappear(): void {
    if (this.timerId) {
      clearInterval(this.timerId);
      this.timerId = 0;
    }
  }

  private resolvedTree(): SubagentTreeResult {
    if (
      this.cachedTree !== undefined &&
      this.cachedSubagents === this.subagents &&
      this.cachedRawSubagents === this.rawSubagents &&
      this.cachedExecutionNodes === this.executionNodes
    ) {
      return this.cachedTree;
    }
    const rawById: Map<string, SubagentHierarchyInput> = new Map();
    for (const raw of this.rawSubagents) {
      const parsed = parseSubagentRecord(raw);
      if (parsed !== undefined) {
        rawById.set(parsed.id, parsed);
      }
    }

    const inputs: SubagentHierarchyInput[] = [];
    const seen: Set<string> = new Set();
    for (const agent of this.subagents) {
      const rawExtra = rawById.get(agent.id);
      const merged: SubagentHierarchyInput = {
        id: agent.id,
        title: agent.title,
        status: agent.status,
        parked: rawExtra !== undefined ? rawExtra.parked === true : false,
        origin: agent.origin || (rawExtra ? rawExtra.origin : ''),
        driver: agent.driver || (rawExtra ? rawExtra.driver : ''),
        childThreadId: agent.childThreadId || (rawExtra ? rawExtra.childThreadId : ''),
        remoteThreadId: agent.remoteThreadId || (rawExtra ? rawExtra.remoteThreadId : ''),
        remoteEnvironmentId: agent.remoteEnvironmentId || (rawExtra ? rawExtra.remoteEnvironmentId : ''),
        remoteLabel: agent.remoteLabel || (rawExtra ? rawExtra.remoteLabel : ''),
        detail: agent.detail || (rawExtra ? rawExtra.detail : ''),
        canStop: agent.canStop,
        pendingKind: agent.pendingKind,
        runId: agent.runId,
        startedAt: agent.startedAt,
        completedAt: agent.completedAt,
        updatedAt: agent.updatedAt,
        isWorkflow: agent.isWorkflow || (rawExtra ? rawExtra.isWorkflow === true : false),
        parentAgentId: rawExtra ? rawExtra.parentAgentId : '',
        parentNodeId: rawExtra ? rawExtra.parentNodeId : '',
        parentThreadId: rawExtra ? rawExtra.parentThreadId : '',
        creationSource: rawExtra ? rawExtra.creationSource : ''
      };
      inputs.push(merged);
      seen.add(agent.id);
    }

    rawById.forEach((rawAgent: SubagentHierarchyInput, id: string) => {
      if (!seen.has(id)) {
        inputs.push(rawAgent);
      }
    });

    const tree = buildSubagentTree(inputs, MAX_SUBAGENT_TREE_DEPTH, this.executionNodes);
    this.cachedSubagents = this.subagents;
    this.cachedRawSubagents = this.rawSubagents;
    this.cachedExecutionNodes = this.executionNodes;
    this.cachedTree = tree;
    return tree;
  }

  private hasActiveAgent(): boolean {
    return this.resolvedTree().flat.some((node: SubagentTreeNode) =>
      node.status === 'pending' || node.status === 'running' || node.status === 'waiting');
  }

  private syncTimer(): void {
    if (this.hasActiveAgent()) {
      if (!this.timerId) {
        this.nowMs = Date.now();
        this.timerId = setInterval(() => {
          if (this.hasActiveAgent()) {
            this.nowMs = Date.now();
          } else if (this.timerId) {
            clearInterval(this.timerId);
            this.timerId = 0;
          }
        }, 1000) as number;
      }
    } else if (this.timerId) {
      clearInterval(this.timerId);
      this.timerId = 0;
    }
  }

  private elapsedLabel(node: SubagentTreeNode): string {
    if (!node.startedAt) return '';
    const startMs = Date.parse(node.startedAt);
    if (!Number.isFinite(startMs)) return '';
    const active = node.status === 'pending' || node.status === 'running' || node.status === 'waiting';
    if (active) return formatWorkingDuration(node.startedAt, this.nowMs);
    if (node.status !== 'completed' || !node.completedAt) return '';
    const endMs = Date.parse(node.completedAt);
    if (!Number.isFinite(endMs) || endMs <= startMs) return '';
    return formatWorkingDuration(node.startedAt, endMs);
  }

  private pendingLabel(kind: string): string {
    if (kind === 'user_input') return '等待回答问题';
    return '等待审批操作';
  }

  private summarySubtitle(tree: SubagentTreeResult): string {
    if (tree.counts.total === 0) return '';
    const parts: string[] = [];
    if (tree.counts.running > 0) parts.push('运行中 ' + String(tree.counts.running));
    if (tree.counts.waiting > 0) parts.push('等待中 ' + String(tree.counts.waiting));
    if (tree.counts.completed > 0) parts.push('已完成 ' + String(tree.counts.completed));
    if (tree.counts.failed > 0) parts.push('失败 ' + String(tree.counts.failed));
    if (tree.counts.idle > 0) parts.push('空闲 ' + String(tree.counts.idle));
    return parts.join(' · ');
  }

  private selectFilter(filter: SubagentFilterKind): void {
    if (this.activeFilter === filter) return;
    try {
      this.getUIContext().animateTo({ duration: 180, curve: Curve.EaseOut }, () => {
        this.activeFilter = filter;
      });
    } catch (_) {
      this.activeFilter = filter;
    }
  }

  private isParentCollapsed(parentId: string): boolean {
    return this.collapsedParentIds.includes(parentId);
  }

  private toggleCollapse(parentId: string): void {
    const next: string[] = this.collapsedParentIds.includes(parentId)
      ? this.collapsedParentIds.filter((id: string) => id !== parentId)
      : this.collapsedParentIds.concat([parentId]);
    try {
      this.getUIContext().animateTo({ duration: 180, curve: Curve.EaseOut }, () => {
        this.collapsedParentIds = next;
      });
    } catch (_) {
      this.collapsedParentIds = next;
    }
  }

  private canOpenNode(node: SubagentTreeNode): boolean {
    return (node.childThreadId || node.remoteThreadId).length > 0;
  }

  private isNodeRunning(node: SubagentTreeNode): boolean {
    return node.displayStatus === 'running' || node.displayStatus === 'pending';
  }

  private statusSemanticColor(node: SubagentTreeNode): ResourceColor {
    if (node.pendingKind.length > 0) return $r('app.color.warning');
    if (node.parked && node.displayStatus === 'waiting') return $r('app.color.warning');
    if (node.displayStatus === 'running' || node.displayStatus === 'pending' || node.displayStatus === 'waiting') {
      return $r('app.color.info');
    }
    if (node.displayStatus === 'completed') return $r('app.color.success');
    if (node.displayStatus === 'failed') return $r('app.color.danger');
    return $r('app.color.border');
  }

  private statusDotColor(node: SubagentTreeNode): ResourceColor {
    if (node.pendingKind.length > 0) return $r('app.color.warning');
    if (node.parked && node.displayStatus === 'waiting') return $r('app.color.warning');
    if (node.displayStatus === 'running' || node.displayStatus === 'pending' || node.displayStatus === 'waiting') {
      return $r('app.color.info');
    }
    if (node.displayStatus === 'completed') return $r('app.color.success');
    if (node.displayStatus === 'failed') return $r('app.color.danger');
    return $r('app.color.muted_tertiary');
  }

  private overviewHeadline(stats: SubagentOverviewStats): string {
    if (stats.running > 0) {
      return stats.running === 1
        ? '1 个子 Agent 运行中'
        : '正在并行执行 ' + String(stats.running) + ' 个子任务';
    }
    if (stats.attention > 0) {
      return String(stats.attention) + ' 个子 Agent 等待处理';
    }
    if (stats.waiting > 0) {
      return String(stats.waiting) + ' 个子 Agent 驻留等待';
    }
    if (stats.failed > 0 && stats.completed === 0) {
      return String(stats.failed) + ' 个子 Agent 异常结束';
    }
    if (stats.completed > 0) {
      return stats.completed === stats.total
        ? '全部 ' + String(stats.completed) + ' 个子任务已完成'
        : '已完成 ' + String(stats.completed) + ' / ' + String(stats.total) + ' 个子任务';
    }
    return '子 Agent 空闲待命';
  }

  private overviewAccentColor(stats: SubagentOverviewStats): ResourceColor {
    if (stats.running > 0) return $r('app.color.info');
    if (stats.attention > 0 || stats.waiting > 0) return $r('app.color.warning');
    if (stats.failed > 0 && stats.completed === 0) return $r('app.color.danger');
    if (stats.completed > 0) return $r('app.color.success');
    return $r('app.color.muted_tertiary');
  }

  private overviewRatioLabel(stats: SubagentOverviewStats): string {
    return String(stats.completed + stats.failed) + '/' + String(stats.total);
  }

  private filterEmptyLabel(): string {
    if (this.activeFilter === 'active') return '当前没有进行中的子 Agent';
    if (this.activeFilter === 'attention') return '当前没有待处理的子 Agent';
    if (this.activeFilter === 'done') return '当前没有已结束的子 Agent';
    return '当前轮次没有子 Agent';
  }

  private cardAccessibilityLabel(node: SubagentTreeNode): string {
    const base = node.title + '，' + subagentStatusText(node.displayStatus);
    if (node.pendingKind.length > 0) {
      return base + '，' + this.pendingLabel(node.pendingKind);
    }
    if (this.canOpenNode(node)) {
      return base + '，轻点打开子会话';
    }
    return base;
  }

  private confirmStop(node: SubagentTreeNode): void {
    AlertDialog.show({
      title: node.isWorkflow ? '停止工作流？' : '停止子 Agent？',
      message: node.isWorkflow
        ? '「' + node.title + '」中正在运行的子 Agent 将全部停止。'
        : '将请求停止「' + node.title + '」。',
      primaryButton: { value: '取消', action: () => {} },
      secondaryButton: {
        value: '停止',
        fontColor: $r('app.color.danger'),
        action: () => { this.onStopSubagent(node.id); }
      }
    });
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
  overviewCard(stats: SubagentOverviewStats) {
    Column({ space: Space.sm }) {
      Row({ space: Space.xs }) {
        if (stats.running > 0) {
          LoadingProgress()
            .width(16)
            .height(16)
            .color($r('app.color.info'))
            .flexShrink(0)
            .accessibilityLevel('no')
        } else {
          Row()
            .width(8)
            .height(8)
            .borderRadius(Radius.full)
            .backgroundColor(this.overviewAccentColor(stats))
            .flexShrink(0)
            .accessibilityLevel('no')
        }
        Text(this.overviewHeadline(stats))
          .fontSize(FontSize.callout)
          .lineHeight(LineHeight.callout)
          .fontWeight(Weight.semibold)
          .fontColor($r('app.color.ink'))
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.overviewRatioLabel(stats))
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

      Progress({
        value: stats.completed + stats.failed,
        total: Math.max(stats.total, 1),
        type: ProgressType.Linear
      })
        .width('100%')
        .color(this.overviewAccentColor(stats))
        .backgroundColor($r('app.color.usage_track'))
        .style({
          strokeWidth: 4,
          enableSmoothEffect: true,
          enableScanEffect: stats.running > 0
        })

      Row({ space: Space.sm }) {
        if (stats.running > 0) {
          this.overviewMetric('运行', stats.running, $r('app.color.info'), true)
        }
        if (stats.attention > 0) {
          this.overviewMetric('待处理', stats.attention, $r('app.color.warning'), true)
        }
        if (stats.waiting > 0) {
          this.overviewMetric('等待', stats.waiting, $r('app.color.warning'), false)
        }
        if (stats.completed > 0) {
          this.overviewMetric('完成', stats.completed, $r('app.color.success'), false)
        }
        if (stats.failed > 0) {
          this.overviewMetric('异常', stats.failed, $r('app.color.danger'), true)
        }
        if (stats.running === 0 && stats.attention === 0 && stats.waiting === 0 && stats.completed === 0 && stats.failed === 0) {
          this.overviewMetric('总计', stats.total, $r('app.color.muted_tertiary'), false)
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
  filterPill(kind: SubagentFilterKind, label: string, count: number, showAttentionDot: boolean) {
    Button({ type: ButtonType.Normal, stateEffect: true }) {
      Row({ space: 5 }) {
        if (showAttentionDot && this.activeFilter !== kind) {
          Row()
            .width(6)
            .height(6)
            .borderRadius(Radius.full)
            .backgroundColor($r('app.color.warning'))
            .flexShrink(0)
            .accessibilityLevel('no')
        }
        Text(label)
          .fontSize(FontSize.caption)
          .lineHeight(LineHeight.caption)
          .fontWeight(this.activeFilter === kind ? Weight.semibold : Weight.medium)
          .fontColor(this.activeFilter === kind ? $r('app.color.on_prominent') : $r('app.color.ink'))
          .maxLines(1)
        Text(String(count))
          .fontSize(FontSize.badge)
          .lineHeight(LineHeight.badge)
          .fontWeight(Weight.medium)
          .fontColor(this.activeFilter === kind ? $r('app.color.on_prominent') : $r('app.color.muted'))
          .opacity(this.activeFilter === kind ? 0.85 : 1)
          .maxLines(1)
      }
      .alignItems(VerticalAlign.Center)
    }
    .height(32)
    .padding({ left: 12, right: 12 })
    .borderRadius(Radius.full)
    .backgroundColor(this.activeFilter === kind ? $r('app.color.prominent') : $r('app.color.card'))
    .border({
      width: Sizes.hairline,
      color: this.activeFilter === kind ? $r('app.color.prominent') : $r('app.color.border_subtle')
    })
    .stateStyles({
      normal: { .opacity(1) },
      pressed: { .opacity(Opacity.pressed) }
    })
    .accessibilityText(label + ' ' + String(count) + ' 项')
    .onClick(() => this.selectFilter(kind))
  }

  @Builder
  filterPillStrip(flat: SubagentTreeNode[]) {
    Scroll() {
      Row({ space: Space.xs }) {
        this.filterPill('all', '全部', subagentFilterCount(flat, 'all'), false)
        this.filterPill('active', '进行中', subagentFilterCount(flat, 'active'), false)
        this.filterPill(
          'attention',
          '待处理',
          subagentFilterCount(flat, 'attention'),
          subagentFilterCount(flat, 'attention') > 0
        )
        this.filterPill('done', '已结束', subagentFilterCount(flat, 'done'), false)
      }
      .alignItems(VerticalAlign.Center)
    }
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
    .width('100%')
  }

  @Builder
  agentCard(node: SubagentTreeNode) {
    Row({ space: 0 }) {
      if (node.cappedDepth > 0) {
        Row({ space: 6 }) {
          Row()
            .width(1.5)
            .height(38)
            .borderRadius(1)
            .backgroundColor($r('app.color.border'))
            .accessibilityLevel('no')
          Row()
            .width(6)
            .height(6)
            .borderRadius(Radius.full)
            .backgroundColor(this.statusDotColor(node))
            .accessibilityLevel('no')
        }
        .padding({ left: (node.cappedDepth - 1) * 14 + 6, right: Space.xs, top: Space.md })
        .alignItems(VerticalAlign.Center)
        .flexShrink(0)
      }

      Column() {
        Column({ space: Space.xs }) {
          Row({ space: Space.xs }) {
            if (this.isNodeRunning(node)) {
              LoadingProgress()
                .width(15)
                .height(15)
                .color($r('app.color.info'))
                .flexShrink(0)
                .accessibilityLevel('no')
            } else {
              Row()
                .width(7)
                .height(7)
                .borderRadius(Radius.full)
                .backgroundColor(this.statusDotColor(node))
                .flexShrink(0)
                .accessibilityLevel('no')
            }

            Text(node.title)
              .fontSize(FontSize.body)
              .lineHeight(LineHeight.body)
              .fontWeight(Weight.medium)
              .fontColor($r('app.color.ink'))
              .layoutWeight(1)
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })

            if (this.elapsedLabel(node)) {
              Text(this.elapsedLabel(node))
                .fontSize(FontSize.badge)
                .lineHeight(LineHeight.badge)
                .fontWeight(Weight.medium)
                .fontColor($r('app.color.muted'))
                .backgroundColor($r('app.color.control'))
                .borderRadius(Radius.full)
                .padding({ left: 7, right: 7, top: 2, bottom: 2 })
                .flexShrink(0)
            }

            StatusBadge({
              text: subagentStatusText(node.displayStatus),
              tone: subagentStatusTone(node.displayStatus, node.parked)
            })

            if (this.canOpenNode(node)) {
              Image($r('app.media.ui_chevron_right'))
                .width(Sizes.chevron)
                .height(Sizes.chevron)
                .opacity(this.connected ? 0.55 : 0.25)
                .flexShrink(0)
                .accessibilityLevel('no')
            }
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          if (subagentStageSummary(node).length > 0) {
            Text(subagentStageSummary(node))
              .fontSize(FontSize.caption)
              .lineHeight(LineHeight.caption)
              .fontColor($r('app.color.muted'))
              .width('100%')
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }

          if (node.pendingKind.length > 0) {
            Row({ space: 6 }) {
              Row()
                .width(6)
                .height(6)
                .borderRadius(Radius.full)
                .backgroundColor($r('app.color.warning'))
                .flexShrink(0)
                .accessibilityLevel('no')
              Text('子会话待处理 · ' + this.pendingLabel(node.pendingKind))
                .fontSize(FontSize.caption)
                .lineHeight(LineHeight.caption)
                .fontWeight(Weight.medium)
                .fontColor($r('app.color.warning'))
                .layoutWeight(1)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
              if (this.canOpenNode(node)) {
                Text('前往')
                  .fontSize(FontSize.badge)
                  .lineHeight(LineHeight.badge)
                  .fontWeight(Weight.semibold)
                  .fontColor($r('app.color.warning'))
                  .flexShrink(0)
              }
            }
            .width('100%')
            .padding({ left: 10, right: 10, top: 6, bottom: 6 })
            .borderRadius(Radius.tool)
            .backgroundColor($r('app.color.warning_bg'))
            .border({ width: Sizes.hairline, color: $r('app.color.warning_border') })
            .alignItems(VerticalAlign.Center)
          }

          if (node.detail.length > 0) {
            Text(node.detail)
              .fontSize(FontSize.caption)
              .lineHeight(LineHeight.caption)
              .fontColor($r('app.color.muted'))
              .width('100%')
              .maxLines(3)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }

          if (node.totalDescendantCount > 0 || node.canStop) {
            Row({ space: Space.xs }) {
              if (node.totalDescendantCount > 0) {
                Button({ type: ButtonType.Normal, stateEffect: true }) {
                  Row({ space: 4 }) {
                    Image(this.isParentCollapsed(node.id)
                      ? $r('app.media.ui_chevron_right')
                      : $r('app.media.ui_chevron_down'))
                      .width(12)
                      .height(12)
                      .opacity(0.65)
                      .accessibilityLevel('no')
                    Text(this.isParentCollapsed(node.id)
                      ? '展开 ' + String(node.totalDescendantCount) + ' 个子任务'
                      : '收起子任务 (' + String(node.totalDescendantCount) + ')')
                      .fontSize(FontSize.badge)
                      .lineHeight(LineHeight.badge)
                      .fontWeight(Weight.medium)
                      .fontColor($r('app.color.ink'))
                      .maxLines(1)
                  }
                  .alignItems(VerticalAlign.Center)
                }
                .height(28)
                .padding({ left: 10, right: 10 })
                .borderRadius(Radius.full)
                .backgroundColor($r('app.color.control'))
                .accessibilityText(this.isParentCollapsed(node.id) ? '展开子任务' : '收起子任务')
                .onClick(() => this.toggleCollapse(node.id))
              }

              Blank()

              if (node.canStop) {
                Button({ type: ButtonType.Normal, stateEffect: true }) {
                  Text('停止')
                    .fontSize(FontSize.caption)
                    .lineHeight(LineHeight.caption)
                    .fontWeight(Weight.medium)
                    .fontColor($r('app.color.danger'))
                    .maxLines(1)
                }
                .height(28)
                .padding({ left: 12, right: 12 })
                .borderRadius(Radius.full)
                .backgroundColor($r('app.color.danger_bg'))
                .border({ width: Sizes.hairline, color: $r('app.color.danger_border') })
                .enabled(!this.busy && this.connected)
                .opacity(this.busy || !this.connected ? Opacity.disabled : 1)
                .accessibilityText('停止 ' + node.title)
                .onClick(() => this.confirmStop(node))
              }
            }
            .width('100%')
            .padding({ top: 2 })
            .alignItems(VerticalAlign.Center)
          }
        }
        .width('100%')
        .padding({ left: Space.sm + 2, right: Space.md, top: Space.sm + 2, bottom: Space.sm + 2 })
        .alignItems(HorizontalAlign.Start)
        .border({
          width: { left: 3 },
          color: { left: this.statusSemanticColor(node) }
        })
      }
      .layoutWeight(1)
      .backgroundColor($r('app.color.card'))
      .borderRadius(Radius.card)
      .border({
        width: Sizes.hairline,
        color: node.pendingKind.length > 0 ? $r('app.color.warning_border') : $r('app.color.border_subtle')
      })
      .clip(true)
      .stateStyles({
        normal: { .opacity(1) },
        pressed: { .opacity(this.canOpenNode(node) && this.connected ? Opacity.pressed : 1) }
      })
      .accessibilityText(this.cardAccessibilityLabel(node))
      .onClick(() => {
        if (this.canOpenNode(node) && this.connected) {
          this.onOpenThread(
            node.childThreadId || node.remoteThreadId,
            node.remoteEnvironmentId,
            node.remoteLabel || ''
          );
        }
      })
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
  }

  build() {
    Column() {
      TopBar({
        title: '子 Agent · ' + String(this.resolvedTree().counts.total),
        subtitle: this.summarySubtitle(this.resolvedTree()),
        showBack: true,
        closeStyle: true,
        backLabel: '关闭子 Agent 列表',
        onBack: () => this.onClose()
      })
      Scroll() {
        Column({ space: Space.sm }) {
          if (this.resolvedTree().flat.length === 0) {
            Column({ space: Space.xs }) {
              Image($r('app.media.ui_subagents'))
                .width(28)
                .height(28)
                .opacity(0.45)
                .accessibilityLevel('no')
              Text('当前轮次没有子 Agent')
                .fontSize(FontSize.body)
                .lineHeight(LineHeight.body)
                .fontColor($r('app.color.muted'))
                .textAlign(TextAlign.Center)
                .width('100%')
            }
            .padding(Space.xl)
            .width('100%')
            .alignItems(HorizontalAlign.Center)
            .backgroundColor($r('app.color.card'))
            .borderRadius(Radius.card)
            .border({ width: Sizes.hairline, color: $r('app.color.border_subtle') })
          } else {
            this.overviewCard(computeSubagentOverview(this.resolvedTree().flat))

            this.filterPillStrip(this.resolvedTree().flat)

            if (this.activeFilter === 'all' && !this.hasActiveAgent() && this.resolvedTree().counts.parked > 0) {
              Text('有子 Agent 处于驻留等待状态，将在后续消息或事件触发时自动唤醒。')
                .fontSize(FontSize.caption)
                .lineHeight(LineHeight.caption)
                .fontColor($r('app.color.muted'))
                .padding({ left: Space.xxs, right: Space.xxs, top: 2, bottom: 2 })
                .width('100%')
            } else if (this.activeFilter === 'all' && !this.hasActiveAgent() && this.resolvedTree().counts.idle > 0) {
              Text('当前轮次已结束；以下子 Agent 处于空闲待命状态，未在后台运行，可随时打开查看记录。')
                .fontSize(FontSize.caption)
                .lineHeight(LineHeight.caption)
                .fontColor($r('app.color.muted'))
                .padding({ left: Space.xxs, right: Space.xxs, top: 2, bottom: 2 })
                .width('100%')
            }

            if (filterSubagentNodes(this.resolvedTree().flat, this.activeFilter, this.collapsedParentIds).length === 0) {
              Column({ space: Space.sm }) {
                Text(this.filterEmptyLabel())
                  .fontSize(FontSize.callout)
                  .lineHeight(LineHeight.callout)
                  .fontColor($r('app.color.muted'))
                  .textAlign(TextAlign.Center)
                Button({ type: ButtonType.Normal, stateEffect: true }) {
                  Text('查看全部')
                    .fontSize(FontSize.caption)
                    .lineHeight(LineHeight.caption)
                    .fontWeight(Weight.medium)
                    .fontColor($r('app.color.primary_text'))
                }
                .height(30)
                .padding({ left: 14, right: 14 })
                .borderRadius(Radius.full)
                .backgroundColor($r('app.color.info_bg'))
                .onClick(() => this.selectFilter('all'))
              }
              .width('100%')
              .padding(Space.lg)
              .alignItems(HorizontalAlign.Center)
              .backgroundColor($r('app.color.card'))
              .borderRadius(Radius.card)
              .border({ width: Sizes.hairline, color: $r('app.color.border_subtle') })
            } else {
              ForEach(
                filterSubagentNodes(this.resolvedTree().flat, this.activeFilter, this.collapsedParentIds),
                (node: SubagentTreeNode) => {
                  this.agentCard(node)
                },
                (node: SubagentTreeNode) => node.id + '|' + node.displayStatus + '|' + String(node.parked) + '|' +
                  String(node.cappedDepth) + '|' + String(node.totalDescendantCount) + '|' +
                  String(node.activeDescendantCount) + '|' + node.creationSource + '|' +
                  String(node.canStop) + '|' + node.pendingKind + '|' + node.detail + '|' + node.title + '|' +
                  node.updatedAt + '|' + String(this.isParentCollapsed(node.id)) + '|' +
                  String(this.busy) + '|' + String(this.connected)
              )
            }
          }
        }
        .padding({ left: Space.page, right: Space.page, top: Space.xs, bottom: Space.lg })
        .width('100%')
        .alignItems(HorizontalAlign.Start)
      }
      .layoutWeight(1)
      .width('100%')
      .align(Alignment.TopStart)
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.group'))
    .foregroundColor($r('app.color.ink'))
  }
}
