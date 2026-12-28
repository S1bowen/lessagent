// Shared pure-TS dynamic service widget state derivation & persistence codecs.
// Uses `import type` only so ArkTS strict mode (API 20) and Node strip-types share one source.

import type { ThreadAwarenessState } from './Awareness';

export type FormCardStatusTone = 'idle' | 'running' | 'warning' | 'offline';

export interface FormCardSnapshot {
  appName: string;
  connectedEnvs: number;
  runningCount: number;
  pendingCount: number;
  headline: string;
  subtitle: string;
  statusTone: FormCardStatusTone;
  primaryThreadTitle: string;
  updatedAtLabel: string;
}

const DEFAULT_APP_NAME = 'T3 Code';
const MAX_STORED_FORM_IDS = 32;
const MAX_FORM_ID_LENGTH = 128;
const MAX_SNAPSHOT_JSON_LENGTH = 8192;
const MAX_TITLE_LENGTH = 80;
const MAX_TEXT_LENGTH = 120;
const MAX_LABEL_LENGTH = 32;

function normalizeCount(value: number): number {
  if (!Number.isFinite(value) || value <= 0) return 0;
  return Math.floor(value);
}

function clipText(value: string, maxLength: number): string {
  const trimmed = value.trim();
  if (trimmed.length <= maxLength) return trimmed;
  if (maxLength <= 1) return trimmed.slice(0, maxLength);
  return trimmed.slice(0, maxLength - 1) + '…';
}

function pad2(value: number): string {
  return value < 10 ? '0' + String(value) : String(value);
}

function formatUpdatedAtLabel(nowMs: number | undefined): string {
  const targetMs = nowMs === undefined ? Date.now() : nowMs;
  if (!Number.isFinite(targetMs) || targetMs <= 0) return '';
  const date = new Date(targetMs);
  return pad2(date.getHours()) + ':' + pad2(date.getMinutes());
}

function isValidStatusTone(value: string): boolean {
  return value === 'idle' || value === 'running' || value === 'warning' || value === 'offline';
}

function toStatusTone(value: Object | undefined, fallback: FormCardStatusTone): FormCardStatusTone {
  if (typeof value === 'string' && isValidStatusTone(value)) {
    return value as FormCardStatusTone;
  }
  return fallback;
}

function phasePriority(phase: string): number {
  if (phase === 'waiting_for_approval') return 4;
  if (phase === 'waiting_for_input') return 3;
  if (phase === 'running' || phase === 'starting') return 2;
  if (phase === 'failed') return 1;
  return 0;
}

function compareIsoTime(left: string, right: string): number {
  const l = left ? Date.parse(left) : NaN;
  const r = right ? Date.parse(right) : NaN;
  if (Number.isFinite(l) && Number.isFinite(r)) return l - r;
  if (Number.isFinite(l)) return 1;
  if (Number.isFinite(r)) return -1;
  return left.localeCompare(right);
}

function pickPrimaryThreadTitle(states: ThreadAwarenessState[]): string {
  let best: ThreadAwarenessState | null = null;
  let bestPriority = -1;
  for (let i = 0; i < states.length; i += 1) {
    const candidate = states[i];
    const priority = phasePriority(candidate.phase);
    if (best === null || priority > bestPriority) {
      best = candidate;
      bestPriority = priority;
      continue;
    }
    if (priority === bestPriority) {
      const timeCmp = compareIsoTime(candidate.updatedAt, best.updatedAt);
      if (timeCmp > 0 || (timeCmp === 0 && candidate.threadId.localeCompare(best.threadId) > 0)) {
        best = candidate;
      }
    }
  }
  if (best === null) return '';
  const title = best.threadTitle.trim() || best.projectTitle.trim();
  return clipText(title, MAX_TITLE_LENGTH);
}

function normalizeSnapshot(snapshot: FormCardSnapshot): FormCardSnapshot {
  const fallback = emptyFormCardSnapshot();
  const appName = clipText(snapshot.appName, MAX_LABEL_LENGTH) || fallback.appName;
  const connectedEnvs = normalizeCount(snapshot.connectedEnvs);
  const runningCount = normalizeCount(snapshot.runningCount);
  const pendingCount = normalizeCount(snapshot.pendingCount);
  const headline = clipText(snapshot.headline, MAX_TEXT_LENGTH) || fallback.headline;
  const subtitle = clipText(snapshot.subtitle, MAX_TEXT_LENGTH) || fallback.subtitle;
  const statusTone = isValidStatusTone(snapshot.statusTone) ? snapshot.statusTone : fallback.statusTone;
  const primaryThreadTitle = clipText(snapshot.primaryThreadTitle, MAX_TITLE_LENGTH);
  const updatedAtLabel = clipText(snapshot.updatedAtLabel, MAX_LABEL_LENGTH);
  return {
    appName,
    connectedEnvs,
    runningCount,
    pendingCount,
    headline,
    subtitle,
    statusTone,
    primaryThreadTitle,
    updatedAtLabel
  };
}

export function emptyFormCardSnapshot(): FormCardSnapshot {
  return {
    appName: DEFAULT_APP_NAME,
    connectedEnvs: 0,
    runningCount: 0,
    pendingCount: 0,
    headline: '等待连接',
    subtitle: '打开 T3 Code 连接环境',
    statusTone: 'offline',
    primaryThreadTitle: '',
    updatedAtLabel: ''
  };
}

export function deriveFormCardSnapshot(
  states: ThreadAwarenessState[],
  connectedEnvs: number,
  nowMs?: number
): FormCardSnapshot {
  const safeEnvs = normalizeCount(connectedEnvs);
  let runningCount = 0;
  let pendingCount = 0;
  for (let i = 0; i < states.length; i += 1) {
    const phase = states[i].phase;
    if (phase === 'starting' || phase === 'running') {
      runningCount += 1;
    } else if (phase === 'waiting_for_approval' || phase === 'waiting_for_input') {
      pendingCount += 1;
    }
  }

  const primaryThreadTitle = pickPrimaryThreadTitle(states);
  const updatedAtLabel = formatUpdatedAtLabel(nowMs);

  let statusTone: FormCardStatusTone = 'offline';
  let headline = '等待连接';
  let subtitle = '打开 T3 Code 连接环境';

  if (pendingCount > 0) {
    statusTone = 'warning';
    headline = String(pendingCount) + ' 个待处理';
    subtitle = runningCount > 0
      ? String(runningCount) + ' 个运行中 · 需审批或回复'
      : '有任务等待你审批或回复';
  } else if (runningCount > 0) {
    statusTone = 'running';
    headline = String(runningCount) + ' 个运行中';
    subtitle = safeEnvs > 0
      ? String(safeEnvs) + ' 个环境在线 · Agent 执行中'
      : 'Agent 正在执行任务';
  } else if (safeEnvs > 0) {
    statusTone = 'idle';
    headline = '全部空闲';
    subtitle = String(safeEnvs) + ' 个环境已连接 · 随时发起新任务';
  }

  return {
    appName: DEFAULT_APP_NAME,
    connectedEnvs: safeEnvs,
    runningCount,
    pendingCount,
    headline,
    subtitle,
    statusTone,
    primaryThreadTitle,
    updatedAtLabel
  };
}

export function formCardSnapshotEquals(left: FormCardSnapshot, right: FormCardSnapshot): boolean {
  return left.appName === right.appName &&
    left.connectedEnvs === right.connectedEnvs &&
    left.runningCount === right.runningCount &&
    left.pendingCount === right.pendingCount &&
    left.headline === right.headline &&
    left.subtitle === right.subtitle &&
    left.statusTone === right.statusTone &&
    left.primaryThreadTitle === right.primaryThreadTitle &&
    left.updatedAtLabel === right.updatedAtLabel;
}

export function serializeFormCardSnapshot(snapshot: FormCardSnapshot): string {
  const normalized = normalizeSnapshot(snapshot);
  return JSON.stringify({
    appName: normalized.appName,
    connectedEnvs: normalized.connectedEnvs,
    runningCount: normalized.runningCount,
    pendingCount: normalized.pendingCount,
    headline: normalized.headline,
    subtitle: normalized.subtitle,
    statusTone: normalized.statusTone,
    primaryThreadTitle: normalized.primaryThreadTitle,
    updatedAtLabel: normalized.updatedAtLabel
  });
}

export function parseFormCardSnapshot(raw: string): FormCardSnapshot {
  const fallback = emptyFormCardSnapshot();
  if (typeof raw !== 'string') return fallback;
  const trimmed = raw.trim();
  if (!trimmed || trimmed.length > MAX_SNAPSHOT_JSON_LENGTH) return fallback;
  let parsed: Object;
  try {
    parsed = JSON.parse(trimmed) as Object;
  } catch (_) {
    return fallback;
  }
  if (parsed === null || typeof parsed !== 'object' || Array.isArray(parsed)) {
    return fallback;
  }
  const row = parsed as Record<string, Object>;
  const appName = typeof row.appName === 'string' && row.appName.trim() !== ''
    ? clipText(row.appName, MAX_LABEL_LENGTH)
    : fallback.appName;
  const connectedEnvs = typeof row.connectedEnvs === 'number'
    ? normalizeCount(row.connectedEnvs)
    : fallback.connectedEnvs;
  const runningCount = typeof row.runningCount === 'number'
    ? normalizeCount(row.runningCount)
    : fallback.runningCount;
  const pendingCount = typeof row.pendingCount === 'number'
    ? normalizeCount(row.pendingCount)
    : fallback.pendingCount;
  const headline = typeof row.headline === 'string' && row.headline.trim() !== ''
    ? clipText(row.headline, MAX_TEXT_LENGTH)
    : fallback.headline;
  const subtitle = typeof row.subtitle === 'string' && row.subtitle.trim() !== ''
    ? clipText(row.subtitle, MAX_TEXT_LENGTH)
    : fallback.subtitle;
  const statusTone = toStatusTone(row.statusTone, fallback.statusTone);
  const primaryThreadTitle = typeof row.primaryThreadTitle === 'string'
    ? clipText(row.primaryThreadTitle, MAX_TITLE_LENGTH)
    : fallback.primaryThreadTitle;
  const updatedAtLabel = typeof row.updatedAtLabel === 'string'
    ? clipText(row.updatedAtLabel, MAX_LABEL_LENGTH)
    : fallback.updatedAtLabel;

  return {
    appName,
    connectedEnvs,
    runningCount,
    pendingCount,
    headline,
    subtitle,
    statusTone,
    primaryThreadTitle,
    updatedAtLabel
  };
}

function sanitizeFormId(value: Object | undefined): string {
  if (typeof value !== 'string') return '';
  const trimmed = value.trim();
  if (!trimmed || trimmed.length > MAX_FORM_ID_LENGTH) return '';
  return trimmed;
}

function normalizeFormIdList(ids: string[]): string[] {
  const seen = new Set<string>();
  const cleaned: string[] = [];
  for (let i = 0; i < ids.length; i += 1) {
    const id = sanitizeFormId(ids[i]);
    if (!id || seen.has(id)) continue;
    seen.add(id);
    cleaned.push(id);
  }
  if (cleaned.length > MAX_STORED_FORM_IDS) {
    return cleaned.slice(cleaned.length - MAX_STORED_FORM_IDS);
  }
  return cleaned;
}

export function parseStoredFormIds(raw: string): string[] {
  if (typeof raw !== 'string') return [];
  const trimmed = raw.trim();
  if (!trimmed || trimmed.length > MAX_SNAPSHOT_JSON_LENGTH) return [];
  let parsed: Object;
  try {
    parsed = JSON.parse(trimmed) as Object;
  } catch (_) {
    return [];
  }
  if (!Array.isArray(parsed)) return [];
  const items = parsed as Object[];
  const rawIds: string[] = [];
  for (let i = 0; i < items.length; i += 1) {
    const id = sanitizeFormId(items[i]);
    if (id) rawIds.push(id);
  }
  return normalizeFormIdList(rawIds);
}

export function addStoredFormId(ids: string[], formId: string): string[] {
  const cleaned = normalizeFormIdList(ids);
  const target = sanitizeFormId(formId);
  if (!target) return cleaned;
  const next: string[] = [];
  for (let i = 0; i < cleaned.length; i += 1) {
    if (cleaned[i] !== target) next.push(cleaned[i]);
  }
  next.push(target);
  if (next.length > MAX_STORED_FORM_IDS) {
    return next.slice(next.length - MAX_STORED_FORM_IDS);
  }
  return next;
}

export function removeStoredFormId(ids: string[], formId: string): string[] {
  const cleaned = normalizeFormIdList(ids);
  const target = sanitizeFormId(formId);
  if (!target) return cleaned;
  const next: string[] = [];
  for (let i = 0; i < cleaned.length; i += 1) {
    if (cleaned[i] !== target) next.push(cleaned[i]);
  }
  return next;
}
