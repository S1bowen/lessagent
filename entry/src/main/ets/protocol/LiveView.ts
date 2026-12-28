// Pure-TS HarmonyOS Live View Kit projection, rate-limiting, and error diagnosis.
// Uses type-only import from ./Awareness so both ArkTS strict mode and Node 22+ strip-types load it directly.

import type { ThreadAwarenessState } from './Awareness';

export type LiveViewStage =
  | 'idle'
  | 'running'
  | 'waiting_for_approval'
  | 'waiting_for_input'
  | 'completed'
  | 'failed';

export type LiveViewPublishAction = 'none' | 'start' | 'update' | 'stop';

export interface LiveViewTarget {
  localId: string;
  environmentId: string;
  threadId: string;
  kind: string;
}

export interface LiveViewProjection {
  active: boolean;
  shouldStop: boolean;
  liveViewId: number;
  stage: LiveViewStage;
  title: string;
  body: string;
  capsuleTitle: string;
  capsuleContent: string;
  capsuleColor: string;
  progress: number;
  useTimerCapsule: boolean;
  timerElapsedMs: number;
  keepTimeSec: number;
  activeCount: number;
  pendingCount: number;
  target?: LiveViewTarget;
  fingerprint: string;
}

export const T3_LIVE_VIEW_ID: number = 3001;
export const DEFAULT_LIVE_VIEW_MIN_INTERVAL_MS: number = 1500;
export const LIVE_VIEW_TERMINAL_KEEP_TIME_SEC: number = 180;

// 8-digit #ARGB capsule colors avoiding HarmonyOS SDK discouraged colors (#FF000000, #FFFFFFFF, #FFF1F3F5).
export const LIVE_VIEW_COLOR_RUNNING: string = '#FF18181B';
export const LIVE_VIEW_COLOR_WAITING: string = '#FFD97706';
export const LIVE_VIEW_COLOR_COMPLETED: string = '#FF15803D';
export const LIVE_VIEW_COLOR_FAILED: string = '#FFDC2626';

const MAX_TIMER_ELAPSED_MS: number = 24 * 60 * 60 * 1000;
const MAX_BODY_LENGTH: number = 110;
const MAX_CAPSULE_TITLE_LENGTH: number = 24;
const MAX_CAPSULE_CONTENT_LENGTH: number = 40;

function isStageActive(stage: LiveViewStage): boolean {
  return (
    stage === 'running' ||
    stage === 'waiting_for_approval' ||
    stage === 'waiting_for_input'
  );
}

function isStageWaiting(stage: LiveViewStage): boolean {
  return stage === 'waiting_for_approval' || stage === 'waiting_for_input';
}

function parseTimestampMs(iso: string): number {
  if (!iso) return NaN;
  return Date.parse(iso);
}

function compareStatesRecency(a: ThreadAwarenessState, b: ThreadAwarenessState): number {
  const aMs = parseTimestampMs(a.updatedAt);
  const bMs = parseTimestampMs(b.updatedAt);
  if (Number.isFinite(aMs) && Number.isFinite(bMs) && aMs !== bMs) {
    return aMs - bMs;
  }
  if (Number.isFinite(aMs) && !Number.isFinite(bMs)) return 1;
  if (!Number.isFinite(aMs) && Number.isFinite(bMs)) return -1;
  if (a.updatedAt !== b.updatedAt) {
    return a.updatedAt.localeCompare(b.updatedAt);
  }
  return b.threadId.localeCompare(a.threadId);
}

function pickMostRecent(states: ThreadAwarenessState[]): ThreadAwarenessState {
  let best = states[0];
  for (let i = 1; i < states.length; i += 1) {
    const candidate = states[i];
    if (compareStatesRecency(candidate, best) > 0) {
      best = candidate;
    }
  }
  return best;
}

function sanitizeInlineText(raw: string): string {
  return raw.replace(/[\u0000-\u001f\u007f]+/g, ' ').replace(/\s+/g, ' ').trim();
}

function truncateText(raw: string, maxLength: number, fallback: string): string {
  const cleaned = sanitizeInlineText(raw);
  if (cleaned.length === 0) return fallback;
  if (cleaned.length <= maxLength) return cleaned;
  return cleaned.slice(0, Math.max(1, maxLength - 1)).trimEnd() + '…';
}

function formatSubject(state: ThreadAwarenessState): string {
  const project = sanitizeInlineText(state.projectTitle);
  const thread = sanitizeInlineText(state.threadTitle);
  if (project.length > 0 && thread.length > 0 && project !== thread) {
    return project + ' · ' + thread;
  }
  if (thread.length > 0) return thread;
  if (project.length > 0) return project;
  return '当前会话';
}

function formatShortLabel(state: ThreadAwarenessState): string {
  const thread = sanitizeInlineText(state.threadTitle);
  if (thread.length > 0) return truncateText(thread, MAX_CAPSULE_CONTENT_LENGTH, '当前会话');
  const project = sanitizeInlineText(state.projectTitle);
  if (project.length > 0) return truncateText(project, MAX_CAPSULE_CONTENT_LENGTH, '当前会话');
  return '当前会话';
}

function computeElapsedMs(updatedAt: string, nowMs: number): number {
  const updatedMs = parseTimestampMs(updatedAt);
  if (!Number.isFinite(updatedMs) || !Number.isFinite(nowMs)) return 0;
  const delta = Math.floor(nowMs - updatedMs);
  if (delta <= 0) return 0;
  return delta > MAX_TIMER_ELAPSED_MS ? MAX_TIMER_ELAPSED_MS : delta;
}

function clampProgress(value: number): number {
  if (!Number.isFinite(value)) return 0;
  const rounded = Math.round(value);
  if (rounded < 0) return 0;
  if (rounded > 100) return 100;
  return rounded;
}

function buildFingerprint(
  stage: LiveViewStage,
  active: boolean,
  shouldStop: boolean,
  title: string,
  body: string,
  capsuleTitle: string,
  capsuleContent: string,
  capsuleColor: string,
  progress: number,
  useTimerCapsule: boolean,
  activeCount: number,
  pendingCount: number,
  target: LiveViewTarget | undefined
): string {
  const targetPart = target !== undefined
    ? target.localId + '|' + target.environmentId + '|' + target.threadId + '|' + target.kind
    : '';
  return [
    stage,
    active ? '1' : '0',
    shouldStop ? '1' : '0',
    title,
    body,
    capsuleTitle,
    capsuleContent,
    capsuleColor,
    String(progress),
    useTimerCapsule ? '1' : '0',
    String(activeCount),
    String(pendingCount),
    targetPart
  ].join('\u001f');
}

function makeProjection(
  stage: LiveViewStage,
  active: boolean,
  shouldStop: boolean,
  title: string,
  body: string,
  capsuleTitle: string,
  capsuleContent: string,
  capsuleColor: string,
  progress: number,
  useTimerCapsule: boolean,
  timerElapsedMs: number,
  keepTimeSec: number,
  activeCount: number,
  pendingCount: number,
  target: LiveViewTarget | undefined
): LiveViewProjection {
  const safeTitle = truncateText(title, 120, 'T3 Code');
  const safeBody = truncateText(body, MAX_BODY_LENGTH, 'T3 Code 智能体状态更新');
  const safeCapsuleTitle = truncateText(capsuleTitle, MAX_CAPSULE_TITLE_LENGTH, 'T3 Code');
  const safeCapsuleContent = truncateText(capsuleContent, MAX_CAPSULE_CONTENT_LENGTH, '状态更新');
  const safeProgress = clampProgress(progress);
  const safeElapsed = Number.isFinite(timerElapsedMs) && timerElapsedMs > 0
    ? Math.floor(timerElapsedMs)
    : 0;
  const safeKeepTime = Number.isFinite(keepTimeSec) && keepTimeSec > 0
    ? Math.min(3600, Math.floor(keepTimeSec))
    : 0;

  return {
    active,
    shouldStop,
    liveViewId: T3_LIVE_VIEW_ID,
    stage,
    title: safeTitle,
    body: safeBody,
    capsuleTitle: safeCapsuleTitle,
    capsuleContent: safeCapsuleContent,
    capsuleColor,
    progress: safeProgress,
    useTimerCapsule,
    timerElapsedMs: safeElapsed,
    keepTimeSec: safeKeepTime,
    activeCount,
    pendingCount,
    target,
    fingerprint: buildFingerprint(
      stage,
      active,
      shouldStop,
      safeTitle,
      safeBody,
      safeCapsuleTitle,
      safeCapsuleContent,
      capsuleColor,
      safeProgress,
      useTimerCapsule,
      activeCount,
      pendingCount,
      target
    )
  };
}

export function deriveLiveViewProjection(
  states: ThreadAwarenessState[],
  previousStage: LiveViewStage,
  nowMs: number = Date.now()
): LiveViewProjection {
  const approvals: ThreadAwarenessState[] = [];
  const inputs: ThreadAwarenessState[] = [];
  const running: ThreadAwarenessState[] = [];
  const completed: ThreadAwarenessState[] = [];
  const failed: ThreadAwarenessState[] = [];

  for (let i = 0; i < states.length; i += 1) {
    const state = states[i];
    if (state.phase === 'waiting_for_approval') {
      approvals.push(state);
    } else if (state.phase === 'waiting_for_input') {
      inputs.push(state);
    } else if (state.phase === 'running' || state.phase === 'starting') {
      running.push(state);
    } else if (state.phase === 'completed') {
      completed.push(state);
    } else if (state.phase === 'failed') {
      failed.push(state);
    }
  }

  const pendingCount = approvals.length + inputs.length;
  const activeCount = pendingCount + running.length;

  if (approvals.length > 0) {
    const primary = pickMostRecent(approvals);
    const subject = formatSubject(primary);
    const body = pendingCount > 1
      ? subject + ' 等 ' + String(pendingCount) + ' 项等待审批，点击处理'
      : subject + ' 等待审批，点击查看会话';
    const capsuleContent = pendingCount > 1
      ? String(pendingCount) + ' 项待处理'
      : formatShortLabel(primary);
    const target: LiveViewTarget = {
      localId: '',
      environmentId: primary.environmentId,
      threadId: primary.threadId,
      kind: 'approval'
    };
    return makeProjection(
      'waiting_for_approval',
      true,
      false,
      'T3 Code · 等待审批',
      body,
      '待审批',
      capsuleContent,
      LIVE_VIEW_COLOR_WAITING,
      65,
      false,
      computeElapsedMs(primary.updatedAt, nowMs),
      0,
      activeCount,
      pendingCount,
      target
    );
  }

  if (inputs.length > 0) {
    const primary = pickMostRecent(inputs);
    const subject = formatSubject(primary);
    const body = pendingCount > 1
      ? subject + ' 等 ' + String(pendingCount) + ' 项等待输入，点击回复'
      : subject + ' 等待你的回复，点击查看会话';
    const capsuleContent = pendingCount > 1
      ? String(pendingCount) + ' 项待回复'
      : formatShortLabel(primary);
    const target: LiveViewTarget = {
      localId: '',
      environmentId: primary.environmentId,
      threadId: primary.threadId,
      kind: 'input'
    };
    return makeProjection(
      'waiting_for_input',
      true,
      false,
      'T3 Code · 等待输入',
      body,
      '待输入',
      capsuleContent,
      LIVE_VIEW_COLOR_WAITING,
      65,
      false,
      computeElapsedMs(primary.updatedAt, nowMs),
      0,
      activeCount,
      pendingCount,
      target
    );
  }

  if (running.length > 0) {
    const primary = pickMostRecent(running);
    const subject = formatSubject(primary);
    const modelSuffix = sanitizeInlineText(primary.modelTitle);
    let body: string;
    if (running.length > 1) {
      body = subject + ' 等 ' + String(running.length) + ' 个任务正在运行';
    } else if (modelSuffix.length > 0) {
      body = subject + ' · ' + modelSuffix;
    } else {
      body = subject + ' 正在执行';
    }
    const capsuleContent = running.length > 1
      ? String(running.length) + ' 个运行中'
      : formatShortLabel(primary);
    const progress = primary.phase === 'starting' ? 20 : 55;
    const target: LiveViewTarget = {
      localId: '',
      environmentId: primary.environmentId,
      threadId: primary.threadId,
      kind: 'running'
    };
    return makeProjection(
      'running',
      true,
      false,
      'T3 Code · 运行中',
      body,
      '运行中',
      capsuleContent,
      LIVE_VIEW_COLOR_RUNNING,
      progress,
      true,
      computeElapsedMs(primary.updatedAt, nowMs),
      0,
      activeCount,
      0,
      target
    );
  }

  const wasActive = isStageActive(previousStage);
  if (wasActive) {
    const latestFailed = failed.length > 0 ? pickMostRecent(failed) : undefined;
    const latestCompleted = completed.length > 0 ? pickMostRecent(completed) : undefined;

    let terminal: ThreadAwarenessState | undefined = undefined;
    if (latestFailed !== undefined && latestCompleted !== undefined) {
      terminal = compareStatesRecency(latestCompleted, latestFailed) > 0
        ? latestCompleted
        : latestFailed;
    } else if (latestFailed !== undefined) {
      terminal = latestFailed;
    } else if (latestCompleted !== undefined) {
      terminal = latestCompleted;
    }

    if (terminal !== undefined && terminal.phase === 'failed') {
      const subject = formatSubject(terminal);
      const target: LiveViewTarget = {
        localId: '',
        environmentId: terminal.environmentId,
        threadId: terminal.threadId,
        kind: 'failed'
      };
      return makeProjection(
        'failed',
        false,
        true,
        'T3 Code · 任务失败',
        subject + ' 执行失败，点击查看详情',
        '任务失败',
        formatShortLabel(terminal),
        LIVE_VIEW_COLOR_FAILED,
        100,
        false,
        0,
        LIVE_VIEW_TERMINAL_KEEP_TIME_SEC,
        0,
        0,
        target
      );
    }

    if (terminal !== undefined && terminal.phase === 'completed') {
      const subject = formatSubject(terminal);
      const target: LiveViewTarget = {
        localId: '',
        environmentId: terminal.environmentId,
        threadId: terminal.threadId,
        kind: 'completed'
      };
      return makeProjection(
        'completed',
        false,
        true,
        'T3 Code · 任务已完成',
        subject + ' 已完成，点击查看结果',
        '已完成',
        formatShortLabel(terminal),
        LIVE_VIEW_COLOR_COMPLETED,
        100,
        false,
        0,
        LIVE_VIEW_TERMINAL_KEEP_TIME_SEC,
        0,
        0,
        target
      );
    }

    return makeProjection(
      'idle',
      false,
      true,
      'T3 Code · 空闲',
      '当前没有运行中的智能体任务',
      'T3 Code',
      '已结束',
      LIVE_VIEW_COLOR_RUNNING,
      0,
      false,
      0,
      0,
      0,
      0,
      undefined
    );
  }

  return makeProjection(
    'idle',
    false,
    false,
    'T3 Code · 空闲',
    '当前没有运行中的智能体任务',
    'T3 Code',
    '空闲',
    LIVE_VIEW_COLOR_RUNNING,
    0,
    false,
    0,
    0,
    0,
    0,
    undefined
  );
}

export function shouldPublishLiveViewUpdate(
  prev: LiveViewProjection | undefined,
  next: LiveViewProjection,
  lastPublishMs: number,
  nowMs: number,
  minIntervalMs: number = DEFAULT_LIVE_VIEW_MIN_INTERVAL_MS
): LiveViewPublishAction {
  const prevActive = prev !== undefined && prev.active;

  if (!prevActive) {
    if (next.active) return 'start';
    return 'none';
  }

  if (next.shouldStop || !next.active) {
    return 'stop';
  }

  if (prev !== undefined && prev.fingerprint === next.fingerprint) {
    return 'none';
  }

  const urgentTransition =
    prev === undefined ||
    isStageWaiting(next.stage) ||
    isStageWaiting(prev.stage) ||
    next.stage !== prev.stage ||
    next.pendingCount > prev.pendingCount;

  if (urgentTransition) {
    return 'update';
  }

  const effectiveInterval = Number.isFinite(minIntervalMs) && minIntervalMs > 0
    ? minIntervalMs
    : 0;
  if (
    effectiveInterval > 0 &&
    lastPublishMs > 0 &&
    nowMs >= lastPublishMs &&
    nowMs - lastPublishMs < effectiveInterval
  ) {
    return 'none';
  }

  return 'update';
}

export function diagnoseLiveViewError(code: number, message?: string): string {
  if (code === 1003500004) {
    return '系统实况窗开关未开启（1003500004），请在系统设置 > 通知和状态栏 > 实况窗中允许显示。';
  }
  if (code === 1003500005) {
    return '应用实况窗权益未开通（1003500005），请在 AGC 开通 Live View Kit 服务并使用含对应权益的签名配置。';
  }
  if (code === 1003500008) {
    return '实况窗更新频率超限（1003500008），已自动限流保护，稍后将同步最新状态。';
  }
  if (code === 1003500009) {
    return '当前实况窗不存在或已被关闭（1003500009），下次活跃任务将自动重新创建。';
  }
  if (code === 1003500010) {
    return '当前实况窗已结束（1003500010），下次活跃任务将重新启动。';
  }
  if (code === 1003500011) {
    return '实况窗版本序号冲突（1003500011），将自动校正序号后重试。';
  }
  if (code === 401) {
    return '实况窗参数校验失败（401），请检查实况窗标题、内容、胶囊图标或进度参数。';
  }
  const cleanMsg = typeof message === 'string' ? sanitizeInlineText(message) : '';
  if (typeof code === 'number' && Number.isFinite(code) && code !== 0) {
    return cleanMsg.length > 0
      ? '实况窗服务异常（代码 ' + String(code) + '）：' + cleanMsg
      : '实况窗服务异常（代码 ' + String(code) + '），已静默降级。';
  }
  return cleanMsg.length > 0 ? '实况窗服务异常：' + cleanMsg : '实况窗服务暂不可用，已静默降级。';
}
