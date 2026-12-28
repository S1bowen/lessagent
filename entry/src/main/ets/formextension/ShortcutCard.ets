let cardStorage = new LocalStorage();

@Entry(cardStorage)
@Component
struct ShortcutCard {
  @LocalStorageProp('runningCount') runningCount: number = 0;
  @LocalStorageProp('pendingCount') pendingCount: number = 0;
  @LocalStorageProp('connectedEnvs') connectedEnvs: number = 0;
  @LocalStorageProp('headline') headline: string = '等待连接';
  @LocalStorageProp('subtitle') subtitle: string = '打开 T3 Code 连接环境';
  @LocalStorageProp('statusTone') statusTone: string = 'offline';
  @LocalStorageProp('primaryThreadTitle') primaryThreadTitle: string = '';
  @LocalStorageProp('updatedAtLabel') updatedAtLabel: string = '';
  @LocalStorageProp('isWideLayout') isWideLayout: boolean = false;

  private statusDotColor(): Resource {
    if (this.statusTone === 'warning') return $r('app.color.warning');
    if (this.statusTone === 'running') return $r('app.color.info');
    if (this.statusTone === 'idle') return $r('app.color.success');
    return $r('app.color.muted');
  }

  private statusBadgeTextColor(): Resource {
    if (this.statusTone === 'warning') return $r('app.color.warning');
    if (this.statusTone === 'running') return $r('app.color.primary_text');
    if (this.statusTone === 'idle') return $r('app.color.success');
    return $r('app.color.muted');
  }

  private statusBadgeBackgroundColor(): Resource {
    if (this.statusTone === 'warning') return $r('app.color.warning_bg');
    if (this.statusTone === 'running') return $r('app.color.info_bg');
    if (this.statusTone === 'idle') return $r('app.color.success_bg');
    return $r('app.color.control');
  }

  private compactBadgeLabel(): string {
    if (this.pendingCount > 0) return String(this.pendingCount) + ' 待处理';
    if (this.runningCount > 0) return String(this.runningCount) + ' 运行';
    if (this.connectedEnvs > 0) return String(this.connectedEnvs) + ' 在线';
    return '离线';
  }

  private activeDetailText(): string {
    if (this.primaryThreadTitle.trim() !== '') return this.primaryThreadTitle;
    return this.subtitle;
  }

  private openApp(shortcutAction: string): void {
    postCardAction(this, {
      action: 'router',
      abilityName: 'EntryAbility',
      params: {
        t3ShortcutAction: shortcutAction
      }
    });
  }

  @Builder
  buildNewTaskLink(compact: boolean) {
    Button({ type: ButtonType.Normal, stateEffect: true }) {
      Text($r('app.string.shortcut_new_task'))
        .width('100%')
        .textAlign(TextAlign.Center)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .fontSize(compact ? 12 : 14)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.on_prominent'))
    }
    .width('100%')
    .height(compact ? 36 : 44)
    .backgroundColor($r('app.color.prominent'))
    .borderRadius(compact ? 10 : 12)
    .padding({ left: 6, right: 6 })
    .onClick(() => {
      this.openApp('new-task');
    })
  }

  @Builder
  buildSessionsLink(compact: boolean) {
    Button({ type: ButtonType.Normal, stateEffect: true }) {
      Text($r('app.string.shortcut_sessions'))
        .width('100%')
        .textAlign(TextAlign.Center)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .fontSize(compact ? 12 : 14)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.ink'))
    }
    .width('100%')
    .height(compact ? 36 : 44)
    .backgroundColor($r('app.color.card'))
    .borderRadius(compact ? 10 : 12)
    .padding({ left: 6, right: 6 })
    .onClick(() => {
      this.openApp('sessions');
    })
  }

  @Builder
  buildMetricChip(label: string, fgColor: Resource, bgColor: Resource) {
    Text(label)
      .fontSize(11)
      .fontWeight(FontWeight.Medium)
      .fontColor(fgColor)
      .backgroundColor(bgColor)
      .borderRadius(8)
      .padding({ left: 7, right: 7, top: 3, bottom: 3 })
      .maxLines(1)
      .textOverflow({ overflow: TextOverflow.Ellipsis })
  }

  @Builder
  buildCompactLayout() {
    Column({ space: 6 }) {
      Row({ space: 6 }) {
        Row()
          .width(7)
          .height(7)
          .borderRadius(4)
          .backgroundColor(this.statusDotColor())
        Text($r('app.string.app_name'))
          .layoutWeight(1)
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.muted'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.compactBadgeLabel())
          .fontSize(10)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.statusBadgeTextColor())
          .backgroundColor(this.statusBadgeBackgroundColor())
          .borderRadius(8)
          .padding({ left: 6, right: 6, top: 2, bottom: 2 })
          .maxLines(1)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Column({ space: 3 }) {
        Text(this.headline)
          .width('100%')
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.ink'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.activeDetailText())
          .width('100%')
          .fontSize(11)
          .fontColor($r('app.color.muted'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .width('100%')
      .layoutWeight(1)
      .justifyContent(FlexAlign.Center)
      .onClick(() => {
        this.openApp('sessions');
      })

      Row({ space: 6 }) {
        Column() {
          this.buildNewTaskLink(true)
        }.layoutWeight(1)
        Column() {
          this.buildSessionsLink(true)
        }.layoutWeight(1)
      }
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .padding(12)
  }

  @Builder
  buildWideLayout() {
    Row({ space: 12 }) {
      Column({ space: 6 }) {
        Row({ space: 6 }) {
          Row()
            .width(8)
            .height(8)
            .borderRadius(4)
            .backgroundColor(this.statusDotColor())
          Text($r('app.string.app_name'))
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.muted'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Blank()
          if (this.updatedAtLabel !== '') {
            Text(this.updatedAtLabel)
              .fontSize(11)
              .fontColor($r('app.color.muted'))
              .maxLines(1)
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        Text(this.headline)
          .width('100%')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.ink'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })

        Row({ space: 6 }) {
          this.buildMetricChip(
            '运行 ' + String(this.runningCount),
            this.runningCount > 0 ? $r('app.color.primary_text') : $r('app.color.muted'),
            this.runningCount > 0 ? $r('app.color.info_bg') : $r('app.color.control')
          )
          this.buildMetricChip(
            '待处理 ' + String(this.pendingCount),
            this.pendingCount > 0 ? $r('app.color.warning') : $r('app.color.muted'),
            this.pendingCount > 0 ? $r('app.color.warning_bg') : $r('app.color.control')
          )
          this.buildMetricChip(
            String(this.connectedEnvs) + ' 环境',
            this.connectedEnvs > 0 ? $r('app.color.success') : $r('app.color.muted'),
            this.connectedEnvs > 0 ? $r('app.color.success_bg') : $r('app.color.control')
          )
        }
        .width('100%')

        Blank()

        Text(this.activeDetailText())
          .width('100%')
          .fontSize(12)
          .fontColor($r('app.color.muted'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1)
      .height('100%')
      .onClick(() => {
        this.openApp('sessions');
      })

      Column({ space: 8 }) {
        this.buildNewTaskLink(false)
        this.buildSessionsLink(false)
      }
      .width(104)
      .height('100%')
      .justifyContent(FlexAlign.Center)
    }
    .width('100%')
    .height('100%')
    .padding(14)
    .alignItems(VerticalAlign.Center)
  }

  build() {
    Stack() {
      if (this.isWideLayout) {
        this.buildWideLayout()
      } else {
        this.buildCompactLayout()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.group'))
  }
}
