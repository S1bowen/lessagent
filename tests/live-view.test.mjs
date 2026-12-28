import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import {
  DEFAULT_LIVE_VIEW_MIN_INTERVAL_MS,
  LIVE_VIEW_COLOR_COMPLETED,
  LIVE_VIEW_COLOR_FAILED,
  LIVE_VIEW_COLOR_RUNNING,
  LIVE_VIEW_COLOR_WAITING,
  LIVE_VIEW_TERMINAL_KEEP_TIME_SEC,
  T3_LIVE_VIEW_ID,
  deriveLiveViewProjection,
  diagnoseLiveViewError,
  shouldPublishLiveViewUpdate
} from '../entry/src/main/ets/protocol/LiveView.ts';

const ROOT = path.resolve(import.meta.dirname, '..');
const SETTINGS_CARD_PATH = path.join(ROOT, 'entry/src/main/ets/components/LiveViewSettingsCard.ets');
const CONTROLLER_PATH = path.join(ROOT, 'entry/src/main/ets/services/LiveViewController.ets');

const FORBIDDEN_CAPSULE_COLORS = new Set(['#FF000000', '#FFFFFFFF', '#FFF1F3F5']);
const ARGB_HEX_RE = /^#[0-9A-F]{8}$/i;

function makeState(overrides = {}) {
  return {
    environmentId: 'env-local',
    threadId: 'thread-1',
    projectTitle: 't3code-harmony',
    threadTitle: '实现实况窗',
    phase: 'running',
    alertKind: null,
    headline: 'Agent is working',
    detail: '',
    modelTitle: 'claude-sonnet',
    updatedAt: '2026-12-28T01:00:00.000Z',
    requestId: '',
    latestRunId: 'run-1',
    dedupeKey: 'env-local|thread-1|running|run-1',
    notifyId: 1001,
    ...overrides
  };
}

function assertValidProjectionInvariants(projection) {
  assert.equal(projection.liveViewId, T3_LIVE_VIEW_ID);
  assert.match(projection.capsuleColor, ARGB_HEX_RE);
  assert.equal(
    FORBIDDEN_CAPSULE_COLORS.has(projection.capsuleColor.toUpperCase()),
    false,
    `capsuleColor ${projection.capsuleColor} must not use discouraged SDK values`
  );
  assert.ok(projection.title.trim().length > 0 && projection.title.length < 1024);
  assert.ok(projection.body.trim().length > 0 && projection.body.length < 128);
  assert.ok(projection.capsuleTitle.trim().length > 0 && projection.capsuleTitle.length < 128);
  assert.ok(projection.capsuleContent.trim().length > 0 && projection.capsuleContent.length < 128);
  assert.ok(projection.progress >= 0 && projection.progress <= 100);
  assert.ok(projection.timerElapsedMs >= 0);
  assert.ok(projection.keepTimeSec >= 0 && projection.keepTimeSec <= 3600);
  assert.ok(projection.fingerprint.length > 0);
}

test('deriveLiveViewProjection stays idle when empty or only historical terminal states exist from idle', () => {
  const nowMs = Date.parse('2026-12-28T01:05:00.000Z');
  const empty = deriveLiveViewProjection([], 'idle', nowMs);
  assertValidProjectionInvariants(empty);
  assert.equal(empty.stage, 'idle');
  assert.equal(empty.active, false);
  assert.equal(empty.shouldStop, false);
  assert.equal(empty.keepTimeSec, 0);
  assert.equal(empty.activeCount, 0);
  assert.equal(empty.pendingCount, 0);
  assert.equal(empty.target, undefined);

  const historical = deriveLiveViewProjection(
    [
      makeState({ phase: 'completed', alertKind: 'completed' }),
      makeState({ threadId: 'thread-2', phase: 'failed', alertKind: 'failed' })
    ],
    'idle',
    nowMs
  );
  assertValidProjectionInvariants(historical);
  assert.equal(historical.stage, 'idle');
  assert.equal(historical.active, false);
  assert.equal(historical.shouldStop, false);
});

test('deriveLiveViewProjection projects starting and running tasks with timer capsule and elapsed ms', () => {
  const startMs = Date.parse('2026-12-28T01:00:00.000Z');
  const nowMs = Date.parse('2026-12-28T01:02:15.000Z');

  const starting = deriveLiveViewProjection(
    [makeState({ phase: 'starting', updatedAt: new Date(startMs).toISOString() })],
    'idle',
    nowMs
  );
  assertValidProjectionInvariants(starting);
  assert.equal(starting.stage, 'running');
  assert.equal(starting.active, true);
  assert.equal(starting.shouldStop, false);
  assert.equal(starting.title, 'T3 Code · 运行中');
  assert.equal(starting.capsuleColor, LIVE_VIEW_COLOR_RUNNING);
  assert.equal(starting.useTimerCapsule, true);
  assert.equal(starting.timerElapsedMs, 135000);
  assert.equal(starting.keepTimeSec, 0);
  assert.equal(starting.progress, 20);
  assert.equal(starting.activeCount, 1);
  assert.equal(starting.pendingCount, 0);
  assert.deepEqual(starting.target, {
    localId: '',
    environmentId: 'env-local',
    threadId: 'thread-1',
    kind: 'running'
  });

  const running = deriveLiveViewProjection(
    [
      makeState({ threadId: 't-old', phase: 'running', updatedAt: '2026-12-28T01:00:00.000Z' }),
      makeState({ threadId: 't-new', phase: 'running', threadTitle: '修复构建', updatedAt: '2026-12-28T01:01:30.000Z' })
    ],
    'running',
    nowMs
  );
  assertValidProjectionInvariants(running);
  assert.equal(running.stage, 'running');
  assert.equal(running.progress, 55);
  assert.equal(running.activeCount, 2);
  assert.equal(running.timerElapsedMs, 45000);
  assert.equal(running.target?.threadId, 't-new');
  assert.match(running.body, /2 个任务/);
});

test('deriveLiveViewProjection enforces strict priority: waiting_for_approval > waiting_for_input > running', () => {
  const nowMs = Date.parse('2026-12-28T01:05:00.000Z');
  const runningState = makeState({ threadId: 't-run', phase: 'running', updatedAt: '2026-12-28T01:04:50.000Z' });
  const inputState = makeState({ threadId: 't-in', phase: 'waiting_for_input', alertKind: 'input', updatedAt: '2026-12-28T01:04:00.000Z' });
  const approvalState = makeState({ threadId: 't-app', phase: 'waiting_for_approval', alertKind: 'approval', updatedAt: '2026-12-28T01:03:00.000Z' });

  const allThree = deriveLiveViewProjection([runningState, inputState, approvalState], 'running', nowMs);
  assertValidProjectionInvariants(allThree);
  assert.equal(allThree.stage, 'waiting_for_approval');
  assert.equal(allThree.title, 'T3 Code · 等待审批');
  assert.equal(allThree.capsuleColor, LIVE_VIEW_COLOR_WAITING);
  assert.equal(allThree.useTimerCapsule, false);
  assert.equal(allThree.active, true);
  assert.equal(allThree.shouldStop, false);
  assert.equal(allThree.activeCount, 3);
  assert.equal(allThree.pendingCount, 2);
  assert.equal(allThree.target?.threadId, 't-app');
  assert.equal(allThree.target?.kind, 'approval');

  const inputOverRunning = deriveLiveViewProjection([runningState, inputState], 'running', nowMs);
  assertValidProjectionInvariants(inputOverRunning);
  assert.equal(inputOverRunning.stage, 'waiting_for_input');
  assert.equal(inputOverRunning.title, 'T3 Code · 等待输入');
  assert.equal(inputOverRunning.capsuleColor, LIVE_VIEW_COLOR_WAITING);
  assert.equal(inputOverRunning.useTimerCapsule, false);
  assert.equal(inputOverRunning.activeCount, 2);
  assert.equal(inputOverRunning.pendingCount, 1);
  assert.equal(inputOverRunning.target?.threadId, 't-in');
  assert.equal(inputOverRunning.target?.kind, 'input');
});

test('deriveLiveViewProjection transitions active stage to completed, failed, or idle stop cleanly', () => {
  const nowMs = Date.parse('2026-12-28T01:10:00.000Z');

  const done = deriveLiveViewProjection(
    [makeState({ phase: 'completed', alertKind: 'completed', updatedAt: '2026-12-28T01:09:50.000Z' })],
    'running',
    nowMs
  );
  assertValidProjectionInvariants(done);
  assert.equal(done.stage, 'completed');
  assert.equal(done.active, false);
  assert.equal(done.shouldStop, true);
  assert.equal(done.title, 'T3 Code · 任务已完成');
  assert.equal(done.capsuleColor, LIVE_VIEW_COLOR_COMPLETED);
  assert.equal(done.progress, 100);
  assert.equal(done.keepTimeSec, LIVE_VIEW_TERMINAL_KEEP_TIME_SEC);
  assert.equal(done.target?.kind, 'completed');

  const failed = deriveLiveViewProjection(
    [makeState({ phase: 'failed', alertKind: 'failed', updatedAt: '2026-12-28T01:09:55.000Z' })],
    'waiting_for_approval',
    nowMs
  );
  assertValidProjectionInvariants(failed);
  assert.equal(failed.stage, 'failed');
  assert.equal(failed.active, false);
  assert.equal(failed.shouldStop, true);
  assert.equal(failed.title, 'T3 Code · 任务失败');
  assert.equal(failed.capsuleColor, LIVE_VIEW_COLOR_FAILED);
  assert.equal(failed.progress, 100);
  assert.equal(failed.keepTimeSec, LIVE_VIEW_TERMINAL_KEEP_TIME_SEC);
  assert.equal(failed.target?.kind, 'failed');

  const failedVsCompleted = deriveLiveViewProjection(
    [
      makeState({ threadId: 't-old-fail', phase: 'failed', alertKind: 'failed', updatedAt: '2026-12-28T00:10:00.000Z' }),
      makeState({ threadId: 't-just-done', phase: 'completed', alertKind: 'completed', updatedAt: '2026-12-28T01:09:59.000Z' })
    ],
    'running',
    nowMs
  );
  assert.equal(failedVsCompleted.stage, 'completed');
  assert.equal(failedVsCompleted.target?.threadId, 't-just-done');

  const disappeared = deriveLiveViewProjection([], 'running', nowMs);
  assertValidProjectionInvariants(disappeared);
  assert.equal(disappeared.stage, 'idle');
  assert.equal(disappeared.active, false);
  assert.equal(disappeared.shouldStop, true);
  assert.equal(disappeared.keepTimeSec, 0);
});

test('deriveLiveViewProjection keeps fingerprint stable across timer ticks and truncates long titles safely', () => {
  const longState = makeState({
    projectTitle: 'P'.repeat(200),
    threadTitle: 'T'.repeat(200),
    modelTitle: 'M'.repeat(200)
  });
  const p1 = deriveLiveViewProjection([longState], 'idle', Date.parse('2026-12-28T01:01:00.000Z'));
  const p2 = deriveLiveViewProjection([longState], 'running', Date.parse('2026-12-28T01:03:00.000Z'));
  assertValidProjectionInvariants(p1);
  assertValidProjectionInvariants(p2);
  assert.equal(p1.fingerprint, p2.fingerprint);
  assert.notEqual(p1.timerElapsedMs, p2.timerElapsedMs);
});

test('shouldPublishLiveViewUpdate rate-limits routine updates while never throttling start, urgent waits, or stop', () => {
  const t0 = 100000;
  const idle = deriveLiveViewProjection([], 'idle', t0);
  const runA = deriveLiveViewProjection([makeState({ threadTitle: '任务 A' })], 'idle', t0);
  const runASameLater = deriveLiveViewProjection([makeState({ threadTitle: '任务 A' })], 'running', t0 + 500);
  const runB = deriveLiveViewProjection([makeState({ threadTitle: '任务 B' })], 'running', t0 + 500);
  const waitApproval = deriveLiveViewProjection([makeState({ phase: 'waiting_for_approval', alertKind: 'approval' })], 'running', t0 + 200);
  const waitInput = deriveLiveViewProjection([makeState({ phase: 'waiting_for_input', alertKind: 'input' })], 'running', t0 + 200);
  const completed = deriveLiveViewProjection([makeState({ phase: 'completed', alertKind: 'completed' })], 'running', t0 + 200);

  assert.equal(shouldPublishLiveViewUpdate(undefined, idle, 0, t0), 'none');
  assert.equal(shouldPublishLiveViewUpdate(undefined, runA, 0, t0), 'start');
  assert.equal(shouldPublishLiveViewUpdate(idle, runA, 0, t0), 'start');

  // Unchanged fingerprint -> none
  assert.equal(shouldPublishLiveViewUpdate(runA, runASameLater, t0, t0 + 5000), 'none');

  // Routine update inside minIntervalMs -> throttled to 'none'
  assert.equal(
    shouldPublishLiveViewUpdate(runA, runB, t0, t0 + DEFAULT_LIVE_VIEW_MIN_INTERVAL_MS - 100),
    'none'
  );
  // Routine update after minIntervalMs -> 'update'
  assert.equal(
    shouldPublishLiveViewUpdate(runA, runB, t0, t0 + DEFAULT_LIVE_VIEW_MIN_INTERVAL_MS),
    'update'
  );

  // Urgent transitions NEVER throttled even 10ms after last publish
  assert.equal(shouldPublishLiveViewUpdate(runA, waitApproval, t0, t0 + 10), 'update');
  assert.equal(shouldPublishLiveViewUpdate(runA, waitInput, t0, t0 + 10), 'update');
  assert.equal(shouldPublishLiveViewUpdate(waitApproval, runA, t0, t0 + 10), 'update');
  assert.equal(shouldPublishLiveViewUpdate(runA, completed, t0, t0 + 10), 'stop');

  // Already stopped -> no duplicate stop
  assert.equal(shouldPublishLiveViewUpdate(completed, idle, t0, t0 + 20), 'none');
});

test('diagnoseLiveViewError maps all documented Live View Kit error codes to Chinese guidance', () => {
  assert.match(diagnoseLiveViewError(1003500004), /1003500004/);
  assert.match(diagnoseLiveViewError(1003500004), /实况窗/);
  assert.match(diagnoseLiveViewError(1003500005), /1003500005/);
  assert.match(diagnoseLiveViewError(1003500005), /权益/);
  assert.match(diagnoseLiveViewError(1003500008), /1003500008/);
  assert.match(diagnoseLiveViewError(1003500008), /频率|限流/);
  assert.match(diagnoseLiveViewError(1003500009), /1003500009/);
  assert.match(diagnoseLiveViewError(1003500010), /1003500010/);
  assert.match(diagnoseLiveViewError(401), /401/);
  assert.match(diagnoseLiveViewError(401), /参数/);
  assert.match(diagnoseLiveViewError(1003500099, 'custom err'), /1003500099/);
  assert.match(diagnoseLiveViewError(1003500099, 'custom err'), /custom err/);
});

test('LiveViewSettingsCard.ets obeys strict ArkTS and theme-tokens constraints', () => {
  const src = fs.readFileSync(SETTINGS_CARD_PATH, 'utf8');
  assert.match(src, /@Component[\s\S]*export struct LiveViewSettingsCard/);
  for (const dep of ['./ui/GroupCard', './ui/FormRow', './ui/StatusBadge', './ui/AppButton', '../common/Theme']) {
    assert.ok(src.includes(dep), `LiveViewSettingsCard.ets must import ${dep}`);
  }
  assert.equal(
    /\.fontColor\((?:[^()\n]|\([^()\n]*\))*app\.color\.primary\b/.test(src),
    false,
    'LiveViewSettingsCard.ets must not use app.color.primary as fontColor'
  );
  assert.equal(
    /\.backgroundColor\((?:[^()\n]|\([^()\n]*\))*app\.color\.danger\b/.test(src),
    false,
    'LiveViewSettingsCard.ets must not use app.color.danger as solid background'
  );
  for (const legacy of ['canvas', 'surface', 'selected', 'composer', 'on_primary']) {
    assert.equal(
      new RegExp(`app\\.color\\.${legacy}\\b`).test(src),
      false,
      `LiveViewSettingsCard.ets must not reference legacy token ${legacy}`
    );
  }
  assert.equal(/\b(?:as|:)\s*(?:any|unknown)\b/.test(src), false, 'LiveViewSettingsCard.ets must avoid any/unknown');
});

test('LiveViewController.ets exports full lifecycle API, AppStorage keys, and strict ArkTS LiveViewKit types', () => {
  const src = fs.readFileSync(CONTROLLER_PATH, 'utf8');
  for (const kit of [
    '@kit.LiveViewKit',
    '@kit.AbilityKit',
    '@kit.ArkData',
    '@kit.BasicServicesKit',
    '@kit.PerformanceAnalysisKit'
  ]) {
    assert.ok(src.includes(kit), `LiveViewController.ets must import ${kit}`);
  }
  for (const fnName of [
    'prepareLiveView',
    'isLiveViewUserEnabled',
    'setLiveViewUserEnabled',
    'refreshSystemLiveViewEnabled',
    'updateLiveViewForEnvironment',
    'removeLiveViewEnvironment',
    'stopActiveLiveView',
    'disposeLiveView'
  ]) {
    assert.ok(
      new RegExp(`export\\s+(?:async\\s+)?function\\s+${fnName}\\b`).test(src),
      `LiveViewController.ets must export ${fnName}`
    );
  }
  for (const key of [
    't3LiveViewEnabled',
    't3LiveViewSystemEnabled',
    't3LiveViewStatus',
    't3LiveViewStage',
    't3LiveViewError',
    't3LiveViewTitle',
    't3LiveViewBody'
  ]) {
    assert.ok(src.includes(`'${key}'`), `LiveViewController.ets must publish AppStorage key ${key}`);
  }
  assert.ok(src.includes("'t3code_liveview_capsule.png'"), 'Must reference capsule icon filename');
  assert.ok(src.includes('liveViewManager.LayoutType.LAYOUT_TYPE_PROGRESS'));
  assert.ok(src.includes('liveViewManager.CapsuleType.CAPSULE_TYPE_TEXT'));
  assert.ok(src.includes('liveViewManager.CapsuleType.CAPSULE_TYPE_TIMER'));
  assert.ok(src.includes('NOTIFICATION_ACTION'));
  assert.equal(/\b(?:as|:)\s*(?:any|unknown)\b/.test(src), false, 'LiveViewController.ets must avoid any/unknown');
});
