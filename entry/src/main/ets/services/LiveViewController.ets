import { liveViewManager } from '@kit.LiveViewKit';
import { common, wantAgent, WantAgent, bundleManager } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import type { ThreadAwarenessState } from '../protocol/Awareness';
import { NOTIFICATION_ACTION, NOTIFICATION_PAYLOAD_VERSION } from '../protocol/LocalNotifications';
import {
  DEFAULT_LIVE_VIEW_MIN_INTERVAL_MS,
  LIVE_VIEW_COLOR_RUNNING,
  LiveViewProjection,
  LiveViewStage,
  LiveViewTarget,
  T3_LIVE_VIEW_ID,
  deriveLiveViewProjection,
  diagnoseLiveViewError,
  shouldPublishLiveViewUpdate
} from '../protocol/LiveView';

const LIVE_VIEW_PREFS_NAME: string = 'live-view-settings';
const LIVE_VIEW_PREF_KEY_ENABLED: string = 'enabled';
const LIVE_VIEW_EVENT_SCENARIO: string = 'PROGRESS';
const LIVE_VIEW_CAPSULE_ICON: string = 't3code_liveview_capsule.png';
const LIVE_VIEW_INVALID_SEQUENCE: number = 4294967295;
const LIVE_VIEW_MAX_SEQUENCE: number = 2147483647;
const LOG_DOMAIN: number = 0x0000;
const LOG_TAG: string = 'LiveViewController';

const VALID_NOTIFICATION_KINDS: string[] = ['approval', 'input', 'completed', 'failed'];

let boundContext: common.UIAbilityContext | undefined = undefined;
let userEnabled: boolean = true;
let systemEnabled: boolean = false;
let currentStage: LiveViewStage = 'idle';
let activeProjection: LiveViewProjection | undefined = undefined;
let sequence: number = 0;
let lastPublishMs: number = 0;
let throttleTimer: number = 0;
let syncQueue: Promise<void> = Promise.resolve();

const envStates: Map<string, ThreadAwarenessState[]> = new Map();

function logInfo(message: string): void {
  hilog.info(LOG_DOMAIN, LOG_TAG, '%{public}s', message);
}

function logWarn(message: string): void {
  hilog.warn(LOG_DOMAIN, LOG_TAG, '%{public}s', message);
}

function formatStatus(message: string): string {
  return new Date().toLocaleTimeString() + ' · ' + message;
}

function publishStorageState(
  stage: LiveViewStage,
  status: string,
  error: string,
  title: string,
  body: string
): void {
  AppStorage.setOrCreate('t3LiveViewEnabled', userEnabled);
  AppStorage.setOrCreate('t3LiveViewSystemEnabled', systemEnabled);
  AppStorage.setOrCreate('t3LiveViewStage', stage);
  AppStorage.setOrCreate('t3LiveViewStatus', status);
  AppStorage.setOrCreate('t3LiveViewError', error);
  AppStorage.setOrCreate('t3LiveViewTitle', title);
  AppStorage.setOrCreate('t3LiveViewBody', body);
}

function nextSequence(): number {
  if (sequence >= LIVE_VIEW_MAX_SEQUENCE) {
    sequence = 1;
  } else {
    sequence += 1;
  }
  return sequence;
}

function clearThrottleTimer(): void {
  if (throttleTimer !== 0) {
    clearTimeout(throttleTimer);
    throttleTimer = 0;
  }
}

function collectAllStates(): ThreadAwarenessState[] {
  const combined: ThreadAwarenessState[] = [];
  envStates.forEach((list: ThreadAwarenessState[]) => {
    for (let i = 0; i < list.length; i += 1) {
      combined.push(list[i]);
    }
  });
  return combined;
}

function resolveLocalIdForTarget(target: LiveViewTarget | undefined): string {
  if (target === undefined) return '';
  if (target.localId.length > 0) return target.localId;
  let matchedLocalId: string = '';
  envStates.forEach((list: ThreadAwarenessState[], localId: string) => {
    if (matchedLocalId.length > 0) return;
    for (let i = 0; i < list.length; i += 1) {
      const state = list[i];
      if (state.environmentId === target.environmentId && state.threadId === target.threadId) {
        matchedLocalId = localId;
        return;
      }
    }
  });
  return matchedLocalId;
}

function buildTargetWantParameters(target: LiveViewTarget, localId: string): Record<string, Object> {
  const params: Record<string, Object> = {};
  params['t3v'] = NOTIFICATION_PAYLOAD_VERSION;
  params['environmentId'] = target.environmentId;
  params['threadId'] = target.threadId;
  if (localId.length > 0) {
    params['localId'] = localId;
  }
  if (VALID_NOTIFICATION_KINDS.includes(target.kind)) {
    params['kind'] = target.kind;
  }
  return params;
}

async function buildClickAction(
  projection: LiveViewProjection
): Promise<WantAgent | undefined> {
  if (boundContext === undefined) return undefined;
  try {
    const bundleInfo = bundleManager.getBundleInfoForSelfSync(0);
    const target = projection.target;
    if (target !== undefined && target.environmentId.length > 0 && target.threadId.length > 0) {
      const localId = resolveLocalIdForTarget(target);
      return await wantAgent.getWantAgent({
        wants: [{
          bundleName: bundleInfo.name,
          abilityName: 'EntryAbility',
          action: NOTIFICATION_ACTION,
          parameters: buildTargetWantParameters(target, localId)
        }],
        operationType: wantAgent.OperationType.START_ABILITY,
        requestCode: projection.liveViewId,
        wantAgentFlags: [wantAgent.WantAgentFlags.UPDATE_PRESENT_FLAG]
      });
    }
    return await wantAgent.getWantAgent({
      wants: [{
        bundleName: bundleInfo.name,
        abilityName: 'EntryAbility'
      }],
      operationType: wantAgent.OperationType.START_ABILITY,
      requestCode: projection.liveViewId,
      wantAgentFlags: [wantAgent.WantAgentFlags.UPDATE_PRESENT_FLAG]
    });
  } catch (err) {
    const bizErr = err as BusinessError;
    logWarn('buildClickAction failed code=' + String(bizErr.code));
    return undefined;
  }
}

function buildCapsuleData(
  projection: LiveViewProjection,
  isStopping: boolean
): liveViewManager.TextCapsule | liveViewManager.TimerCapsule {
  const capsuleStatus: number = isStopping ? -1 : 1;
  if (projection.useTimerCapsule && !isStopping) {
    const timerCapsule: liveViewManager.TimerCapsule = {
      type: liveViewManager.CapsuleType.CAPSULE_TYPE_TIMER,
      status: capsuleStatus,
      icon: LIVE_VIEW_CAPSULE_ICON,
      backgroundColor: projection.capsuleColor,
      content: projection.capsuleContent,
      time: projection.timerElapsedMs,
      isCountdown: false,
      isPaused: false
    };
    return timerCapsule;
  }
  const textCapsule: liveViewManager.TextCapsule = {
    type: liveViewManager.CapsuleType.CAPSULE_TYPE_TEXT,
    status: capsuleStatus,
    icon: LIVE_VIEW_CAPSULE_ICON,
    backgroundColor: projection.capsuleColor,
    title: projection.capsuleTitle,
    content: projection.capsuleContent
  };
  return textCapsule;
}

function buildProgressLayout(projection: LiveViewProjection): liveViewManager.ProgressLayout {
  const layout: liveViewManager.ProgressLayout = {
    layoutType: liveViewManager.LayoutType.LAYOUT_TYPE_PROGRESS,
    progress: projection.progress,
    color: projection.capsuleColor,
    lineType: liveViewManager.LineType.LINE_TYPE_NORMAL_SOLID_LINE,
    indicatorType: liveViewManager.IndicatorType.INDICATOR_TYPE_UNDISPLAYED
  };
  return layout;
}

async function buildLiveViewPayload(
  projection: LiveViewProjection,
  isStopping: boolean
): Promise<liveViewManager.LiveView> {
  const clickAction = await buildClickAction(projection);
  const content: Array<liveViewManager.RichText> = [
    { text: projection.body }
  ];
  const primary: liveViewManager.PrimaryData = {
    title: projection.title,
    content,
    keepTime: projection.keepTimeSec,
    layoutData: buildProgressLayout(projection)
  };
  if (clickAction !== undefined) {
    primary.clickAction = clickAction;
  }

  const capsule = buildCapsuleData(projection, isStopping);
  const liveViewData: liveViewManager.LiveViewData = {
    primary,
    capsule
  };

  const isUrgentAlert: boolean =
    projection.stage === 'waiting_for_approval' || projection.stage === 'waiting_for_input';

  const payload: liveViewManager.LiveView = {
    id: projection.liveViewId,
    event: LIVE_VIEW_EVENT_SCENARIO,
    sequence: nextSequence(),
    isMute: !isUrgentAlert,
    liveViewData
  };

  if (projection.useTimerCapsule && !isStopping) {
    const timer: liveViewManager.LiveViewTimer = {
      time: projection.timerElapsedMs,
      isCountdown: false,
      isPaused: false
    };
    payload.timer = timer;
  }

  return payload;
}

function extractErrorCode(err: Object): number {
  const bizErr = err as BusinessError;
  return typeof bizErr.code === 'number' && Number.isFinite(bizErr.code) ? bizErr.code : 0;
}

function extractErrorMessage(err: Object): string {
  const bizErr = err as BusinessError;
  return typeof bizErr.message === 'string' ? bizErr.message : '';
}

function scheduleDeferredSync(delayMs: number): void {
  clearThrottleTimer();
  const safeDelay = Math.max(50, Math.floor(delayMs));
  throttleTimer = setTimeout(() => {
    throttleTimer = 0;
    void enqueueSync();
  }, safeDelay) as number;
}

async function performStop(
  projection: LiveViewProjection,
  statusLabel: string
): Promise<void> {
  clearThrottleTimer();
  const hadActive = activeProjection !== undefined && activeProjection.active;
  if (!hadActive) {
    currentStage = 'idle';
    activeProjection = undefined;
    publishStorageState('idle', formatStatus(statusLabel), '', '', '');
    return;
  }
  try {
    const payload = await buildLiveViewPayload(projection, true);
    const result: liveViewManager.LiveViewResult = await liveViewManager.stopLiveView(payload);
    lastPublishMs = Date.now();
    activeProjection = undefined;
    currentStage = projection.stage;
    logInfo('stopLiveView resultCode=' + String(result.resultCode) + ' stage=' + projection.stage);
    publishStorageState(
      projection.stage,
      formatStatus(statusLabel),
      '',
      projection.keepTimeSec > 0 ? projection.title : '',
      projection.keepTimeSec > 0 ? projection.body : ''
    );
  } catch (err) {
    const code = extractErrorCode(err as Object);
    const msg = extractErrorMessage(err as Object);
    activeProjection = undefined;
    currentStage = 'idle';
    if (code === 1003500009 || code === 1003500010) {
      logInfo('stopLiveView already ended code=' + String(code));
      publishStorageState('idle', formatStatus(statusLabel), '', '', '');
      return;
    }
    const diagnosed = diagnoseLiveViewError(code, msg);
    logWarn('stopLiveView failed: ' + diagnosed);
    publishStorageState('idle', formatStatus('结束实况窗失败'), diagnosed, '', '');
  }
}

async function performSyncNow(): Promise<void> {
  if (boundContext === undefined) return;
  const nowMs = Date.now();
  const next = deriveLiveViewProjection(collectAllStates(), currentStage, nowMs);

  if (!userEnabled) {
    if (activeProjection !== undefined && activeProjection.active) {
      await performStop(
        {
          active: false,
          shouldStop: true,
          liveViewId: T3_LIVE_VIEW_ID,
          stage: 'idle',
          title: 'T3 Code · 实况窗已关闭',
          body: '用户已关闭实况窗显示',
          capsuleTitle: 'T3 Code',
          capsuleContent: '已关闭',
          capsuleColor: LIVE_VIEW_COLOR_RUNNING,
          progress: 0,
          useTimerCapsule: false,
          timerElapsedMs: 0,
          keepTimeSec: 0,
          activeCount: 0,
          pendingCount: 0,
          fingerprint: 'disabled'
        },
        '实况窗已关闭'
      );
    } else {
      currentStage = 'idle';
      publishStorageState('idle', formatStatus('实况窗已关闭'), '', '', '');
    }
    return;
  }

  const action = shouldPublishLiveViewUpdate(
    activeProjection,
    next,
    lastPublishMs,
    nowMs,
    DEFAULT_LIVE_VIEW_MIN_INTERVAL_MS
  );

  if (action === 'none') {
    if (
      activeProjection !== undefined &&
      activeProjection.active &&
      next.active &&
      activeProjection.fingerprint !== next.fingerprint
    ) {
      const remaining = DEFAULT_LIVE_VIEW_MIN_INTERVAL_MS - Math.max(0, nowMs - lastPublishMs);
      scheduleDeferredSync(remaining > 0 ? remaining : DEFAULT_LIVE_VIEW_MIN_INTERVAL_MS);
    }
    return;
  }

  clearThrottleTimer();

  if (action === 'stop') {
    const label = next.stage === 'completed'
      ? '任务已完成，实况窗将保留 3 分钟'
      : next.stage === 'failed'
        ? '任务失败，实况窗将保留 3 分钟'
        : '当前无活跃任务，实况窗已结束';
    await performStop(next, label);
    return;
  }

  const enabledNow = await refreshSystemLiveViewEnabled();
  if (!enabledNow) {
    publishStorageState(
      activeProjection !== undefined && activeProjection.active ? activeProjection.stage : 'idle',
      formatStatus('系统实况窗开关未开启'),
      diagnoseLiveViewError(1003500004),
      '',
      ''
    );
    return;
  }

  try {
    const payload = await buildLiveViewPayload(next, false);
    let result: liveViewManager.LiveViewResult;
    if (action === 'start') {
      try {
        result = await liveViewManager.startLiveView(payload);
      } catch (startErr) {
        const startCode = extractErrorCode(startErr as Object);
        if (startCode === 1003500006) {
          const retryPayload = await buildLiveViewPayload(next, false);
          result = await liveViewManager.updateLiveView(retryPayload);
        } else {
          handlePublishFailure(action, startErr as Object);
          return;
        }
      }
    } else {
      try {
        result = await liveViewManager.updateLiveView(payload);
      } catch (updateErr) {
        const updateCode = extractErrorCode(updateErr as Object);
        if (updateCode === 1003500009 || updateCode === 1003500010) {
          const restartPayload = await buildLiveViewPayload(next, false);
          result = await liveViewManager.startLiveView(restartPayload);
        } else {
          handlePublishFailure(action, updateErr as Object);
          return;
        }
      }
    }
    lastPublishMs = Date.now();
    activeProjection = next;
    currentStage = next.stage;
    logInfo(
      'liveView ' + action + ' stage=' + next.stage + ' resultCode=' + String(result.resultCode)
    );
    const statusMsg = action === 'start'
      ? '实况窗已启动 · ' + next.title
      : '实况窗已更新 · ' + next.title;
    publishStorageState(next.stage, formatStatus(statusMsg), '', next.title, next.body);
  } catch (err) {
    handlePublishFailure(action, err as Object);
  }
}

function handlePublishFailure(action: string, err: Object): void {
  const code = extractErrorCode(err);
  const msg = extractErrorMessage(err);
  const diagnosed = diagnoseLiveViewError(code, msg);
  logWarn('liveView ' + action + ' failed: ' + diagnosed);
  if (code === 1003500009 || code === 1003500010) {
    activeProjection = undefined;
    currentStage = 'idle';
  } else if (code === 1003500004) {
    systemEnabled = false;
    AppStorage.setOrCreate('t3LiveViewSystemEnabled', false);
  } else if (code === 1003500008) {
    lastPublishMs = Date.now();
    scheduleDeferredSync(DEFAULT_LIVE_VIEW_MIN_INTERVAL_MS);
  }
  publishStorageState(
    currentStage,
    formatStatus('实况窗同步受限'),
    diagnosed,
    activeProjection !== undefined ? activeProjection.title : '',
    activeProjection !== undefined ? activeProjection.body : ''
  );
}

function enqueueSync(): Promise<void> {
  syncQueue = syncQueue
    .then(() => performSyncNow())
    .catch((err: Object) => {
      const code = extractErrorCode(err);
      const msg = extractErrorMessage(err);
      logWarn('enqueueSync unhandled error: ' + diagnoseLiveViewError(code, msg));
    });
  return syncQueue;
}

export async function prepareLiveView(abilityContext: common.UIAbilityContext): Promise<void> {
  boundContext = abilityContext;
  try {
    const store = await preferences.getPreferences(abilityContext, LIVE_VIEW_PREFS_NAME);
    const saved = await store.get(LIVE_VIEW_PREF_KEY_ENABLED, true);
    userEnabled = saved !== false;
  } catch (err) {
    userEnabled = true;
    logWarn('prepareLiveView load preferences failed code=' + String(extractErrorCode(err as Object)));
  }

  publishStorageState('idle', formatStatus('正在检查系统实况窗状态'), '', '', '');
  await refreshSystemLiveViewEnabled();

  try {
    const existing: liveViewManager.LiveView = await liveViewManager.getActiveLiveView(T3_LIVE_VIEW_ID);
    if (
      typeof existing.sequence === 'number' &&
      Number.isFinite(existing.sequence) &&
      existing.sequence >= 0 &&
      existing.sequence < LIVE_VIEW_INVALID_SEQUENCE &&
      existing.sequence > sequence
    ) {
      sequence = existing.sequence;
    }
    logInfo('Detected existing active liveView id=' + String(existing.id) + ' seq=' + String(sequence));
  } catch (err) {
    const code = extractErrorCode(err as Object);
    if (code !== 1003500009) {
      logWarn('getActiveLiveView check code=' + String(code));
    }
  }

  const readyMsg = !userEnabled
    ? '实况窗已关闭'
    : systemEnabled
      ? '实况窗已就绪，等待智能体任务'
      : '系统实况窗开关未开启';
  publishStorageState(currentStage, formatStatus(readyMsg), '', '', '');
}

export function isLiveViewUserEnabled(): boolean {
  return userEnabled;
}

export async function setLiveViewUserEnabled(enabled: boolean): Promise<void> {
  const previous = userEnabled;
  if (boundContext !== undefined) {
    const store = await preferences.getPreferences(boundContext, LIVE_VIEW_PREFS_NAME);
    await store.put(LIVE_VIEW_PREF_KEY_ENABLED, enabled);
    try {
      await store.flush();
    } catch (_) {
      await store.put(LIVE_VIEW_PREF_KEY_ENABLED, previous);
      await store.flush();
      throw new Error('实况窗设置保存失败');
    }
  }
  userEnabled = enabled;
  AppStorage.setOrCreate('t3LiveViewEnabled', userEnabled);
  if (!enabled) {
    await stopActiveLiveView('已关闭实况窗显示');
    return;
  }
  await refreshSystemLiveViewEnabled();
  await enqueueSync();
}

export async function refreshSystemLiveViewEnabled(): Promise<boolean> {
  try {
    const enabled = await liveViewManager.isLiveViewEnabled();
    systemEnabled = enabled === true;
    AppStorage.setOrCreate('t3LiveViewSystemEnabled', systemEnabled);
    if (systemEnabled) {
      AppStorage.setOrCreate('t3LiveViewError', '');
    }
    return systemEnabled;
  } catch (err) {
    const code = extractErrorCode(err as Object);
    const msg = extractErrorMessage(err as Object);
    const diagnosed = diagnoseLiveViewError(code, msg);
    systemEnabled = false;
    AppStorage.setOrCreate('t3LiveViewSystemEnabled', false);
    AppStorage.setOrCreate('t3LiveViewError', diagnosed);
    logWarn('isLiveViewEnabled failed: ' + diagnosed);
    return false;
  }
}

export async function updateLiveViewForEnvironment(
  localId: string,
  states: ThreadAwarenessState[]
): Promise<void> {
  if (!localId) return;
  envStates.set(localId, states.slice());
  await enqueueSync();
}

export async function removeLiveViewEnvironment(localId: string): Promise<void> {
  if (!localId) return;
  envStates.delete(localId);
  await enqueueSync();
}

export async function stopActiveLiveView(reason?: string): Promise<void> {
  const stopReason = typeof reason === 'string' && reason.trim().length > 0
    ? reason.trim()
    : '已手动结束实况窗';
  const stopProjection: LiveViewProjection = {
    active: false,
    shouldStop: true,
    liveViewId: T3_LIVE_VIEW_ID,
    stage: 'idle',
    title: 'T3 Code · 实况窗已结束',
    body: stopReason,
    capsuleTitle: 'T3 Code',
    capsuleContent: '已结束',
    capsuleColor: LIVE_VIEW_COLOR_RUNNING,
    progress: 0,
    useTimerCapsule: false,
    timerElapsedMs: 0,
    keepTimeSec: 0,
    activeCount: 0,
    pendingCount: 0,
    fingerprint: 'manual-stop'
  };
  syncQueue = syncQueue
    .then(() => performStop(stopProjection, stopReason))
    .catch((err: Object) => {
      logWarn('stopActiveLiveView error: ' + diagnoseLiveViewError(extractErrorCode(err), extractErrorMessage(err)));
    });
  await syncQueue;
}

export async function disposeLiveView(): Promise<void> {
  clearThrottleTimer();
  envStates.clear();
  await stopActiveLiveView('实况窗已释放');
  boundContext = undefined;
  activeProjection = undefined;
  currentStage = 'idle';
  lastPublishMs = 0;
}
