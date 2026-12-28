import { GroupCard } from './ui/GroupCard';
import { FormRow } from './ui/FormRow';
import { StatusBadge, BadgeTone } from './ui/StatusBadge';
import { AppButton } from './ui/AppButton';
import { FontSize, LineHeight, Space } from '../common/Theme';
import {
  isLiveViewUserEnabled,
  refreshSystemLiveViewEnabled,
  setLiveViewUserEnabled,
  stopActiveLiveView
} from '../services/LiveViewController';

@Component
export struct LiveViewSettingsCard {
  @StorageLink('t3LiveViewEnabled') liveViewEnabled: boolean = isLiveViewUserEnabled();
  @StorageLink('t3LiveViewSystemEnabled') systemEnabled: boolean = false;
  @StorageLink('t3LiveViewStatus') liveViewStatus: string = '尚未触发实况窗更新';
  @StorageLink('t3LiveViewStage') liveViewStage: string = 'idle';
  @StorageLink('t3LiveViewError') liveViewError: string = '';
  @StorageLink('t3LiveViewTitle') liveViewTitle: string = '';
  @StorageLink('t3LiveViewBody') liveViewBody: string = '';
  @State busy: boolean = false;
  @State refreshBusy: boolean = false;
  @State feedback: string = '';

  aboutToAppear(): void {
    void this.handleRefreshSystemStatus(false);
  }

  private isStageActive(): boolean {
    return (
      this.liveViewStage === 'running' ||
      this.liveViewStage === 'waiting_for_approval' ||
      this.liveViewStage === 'waiting_for_input'
    );
  }

  private stageBadgeText(): string {
    if (this.liveViewStage === 'waiting_for_approval') return '等待审批';
    if (this.liveViewStage === 'waiting_for_input') return '等待输入';
    if (this.liveViewStage === 'running') return '运行中';
    if (this.liveViewStage === 'completed') return '已完成';
    if (this.liveViewStage === 'failed') return '任务失败';
    return '空闲';
  }

  private stageBadgeTone(): BadgeTone {
    if (this.liveViewStage === 'waiting_for_approval' || this.liveViewStage === 'waiting_for_input') {
      return 'warning';
    }
    if (this.liveViewStage === 'running') return 'info';
    if (this.liveViewStage === 'completed') return 'success';
    if (this.liveViewStage === 'failed') return 'danger';
    return 'neutral';
  }

  private activeSummaryText(): string {
    if (this.liveViewTitle.length > 0 && this.liveViewBody.length > 0) {
      return this.liveViewTitle + '\n' + this.liveViewBody;
    }
    if (this.liveViewTitle.length > 0) return this.liveViewTitle;
    return this.liveViewBody;
  }

  private async handleToggle(nextValue: boolean): Promise<void> {
    if (this.busy) return;
    this.busy = true;
    this.feedback = '';
    try {
      await setLiveViewUserEnabled(nextValue);
      this.feedback = nextValue ? '已开启实况窗实时展示' : '已关闭实况窗实时展示';
    } catch (err) {
      const msg = (err as Error).message;
      this.feedback = msg && msg.length > 0 ? msg : '更新实况窗开关失败，请重试';
    } finally {
      this.liveViewEnabled = isLiveViewUserEnabled();
      this.busy = false;
    }
  }

  private async handleRefreshSystemStatus(showFeedback: boolean): Promise<void> {
    if (this.refreshBusy) return;
    this.refreshBusy = true;
    if (showFeedback) {
      this.feedback = '';
    }
    try {
      const enabled = await refreshSystemLiveViewEnabled();
      if (showFeedback) {
        this.feedback = enabled
          ? '系统实况窗开关已开启，任务运行时将自动显示胶囊与锁屏卡片'
          : '系统实况窗开关未开启，请在系统设置 > 通知和状态栏 > 实况窗中允许显示';
      }
    } catch (_) {
      if (showFeedback) {
        this.feedback = '读取系统实况窗状态失败，请稍后重试';
      }
    } finally {
      this.refreshBusy = false;
    }
  }

  private async handleStopLiveView(): Promise<void> {
    if (this.busy) return;
    this.busy = true;
    this.feedback = '';
    try {
      await stopActiveLiveView('已在设置中手动结束实况窗');
      this.feedback = '已结束当前实况窗';
    } catch (_) {
      this.feedback = '结束实况窗失败，请稍后重试';
    } finally {
      this.busy = false;
    }
  }

  @Builder
  SystemSwitchBadge(): void {
    StatusBadge({
      text: this.systemEnabled ? '已开启' : '未开启',
      tone: this.systemEnabled ? 'success' : 'warning'
    })
  }

  @Builder
  CurrentStageBadge(): void {
    StatusBadge({
      text: this.stageBadgeText(),
      tone: this.stageBadgeTone()
    })
  }

  build() {
    Column({ space: 0 }) {
      GroupCard({
        title: '鸿蒙实况窗（Live View）',
        footnote: '在状态栏胶囊、锁屏与通知横幅实时展示 Coding Agent 运行状态、计时与待审批提醒，点击胶囊可直接跳转对应会话。'
      }) {
        FormRow({
          kind: 'switch',
          label: '启用实况窗',
          subtitle: '智能体执行或等待审批时自动更新状态栏胶囊',
          checked: this.liveViewEnabled,
          disabled: this.busy,
          isFirst: true,
          onToggle: (on: boolean) => {
            void this.handleToggle(on);
          }
        })
        FormRow({
          kind: 'custom',
          label: '系统实况窗权限',
          trailing: () => {
            this.SystemSwitchBadge();
          }
        })
        FormRow({
          kind: 'custom',
          label: '当前实况状态',
          trailing: () => {
            this.CurrentStageBadge();
          }
        })
        if (this.activeSummaryText().length > 0 && this.liveViewStage !== 'idle') {
          FormRow({
            kind: 'multiline',
            label: '当前卡片内容',
            value: this.activeSummaryText(),
            valueMuted: true
          })
        }
        FormRow({
          kind: 'multiline',
          label: '运行状态',
          value: this.liveViewStatus || '尚未触发实况窗更新',
          valueMuted: true
        })
      }

      if (!this.systemEnabled) {
        Text('系统实况窗开关尚未开启，请前往系统设置 > 通知和状态栏 > 实况窗中开启后再刷新状态。')
          .fontSize(FontSize.callout)
          .lineHeight(LineHeight.callout)
          .fontColor($r('app.color.warning'))
          .padding({ left: Space.xxs, right: Space.xxs, top: Space.xs })
          .width('100%')
      }

      if (this.liveViewError.length > 0) {
        Text(this.liveViewError)
          .fontSize(FontSize.callout)
          .lineHeight(LineHeight.callout)
          .fontColor($r('app.color.danger'))
          .padding({ left: Space.xxs, right: Space.xxs, top: Space.xs })
          .width('100%')
      }

      if (this.feedback.length > 0) {
        Text(this.feedback)
          .fontSize(FontSize.callout)
          .lineHeight(LineHeight.callout)
          .fontColor($r('app.color.muted'))
          .padding({ left: Space.xxs, right: Space.xxs, top: Space.xs })
          .width('100%')
      }

      Row({ space: Space.xs }) {
        Column() {
          AppButton({
            label: this.refreshBusy ? '正在检测…' : '刷新系统状态',
            kind: 'secondary',
            compact: true,
            fill: true,
            loading: this.refreshBusy,
            onTap: () => {
              void this.handleRefreshSystemStatus(true);
            }
          })
        }
        .layoutWeight(1)

        if (this.isStageActive()) {
          Column() {
            AppButton({
              label: '结束当前实况窗',
              kind: 'danger',
              compact: true,
              fill: true,
              disabled: this.busy,
              onTap: () => {
                void this.handleStopLiveView();
              }
            })
          }
          .layoutWeight(1)
        }
      }
      .width('100%')
      .padding({ top: Space.sm })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }
}
