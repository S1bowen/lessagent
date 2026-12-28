import test from 'node:test';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import {
  emptyFormCardSnapshot,
  deriveFormCardSnapshot,
  formCardSnapshotEquals,
  serializeFormCardSnapshot,
  parseFormCardSnapshot,
  parseStoredFormIds,
  addStoredFormId,
  removeStoredFormId
} from '../entry/src/main/ets/protocol/FormCardState.ts';

const root = new URL('../', import.meta.url);
const read = path => readFile(new URL(path, root), 'utf8');

function makeAwarenessState(overrides = {}) {
  return {
    environmentId: 'env-1',
    threadId: 'thread-1',
    projectTitle: 't3code',
    threadTitle: 'Fix widget layout',
    phase: 'running',
    alertKind: null,
    headline: 'Agent is working',
    detail: '',
    modelTitle: 'claude',
    updatedAt: '2026-12-28T09:00:00.000Z',
    requestId: '',
    latestRunId: 'run-1',
    dedupeKey: 'env-1|thread-1|running|run-1',
    notifyId: 1,
    ...overrides
  };
}

test('emptyFormCardSnapshot returns deterministic offline defaults', () => {
  const empty = emptyFormCardSnapshot();
  assert.deepEqual(empty, {
    appName: 'T3 Code',
    connectedEnvs: 0,
    runningCount: 0,
    pendingCount: 0,
    headline: '等待连接',
    subtitle: '打开 T3 Code 连接环境',
    statusTone: 'offline',
    primaryThreadTitle: '',
    updatedAtLabel: ''
  });
});

test('deriveFormCardSnapshot distinguishes offline, idle, running, and warning states', () => {
  const ts = new Date(2026, 11, 28, 9, 5, 0).getTime();

  const offline = deriveFormCardSnapshot([], 0, ts);
  assert.equal(offline.statusTone, 'offline');
  assert.equal(offline.connectedEnvs, 0);
  assert.equal(offline.runningCount, 0);
  assert.equal(offline.pendingCount, 0);
  assert.equal(offline.headline, '等待连接');
  assert.equal(offline.primaryThreadTitle, '');
  assert.equal(offline.updatedAtLabel, '09:05');

  const idle = deriveFormCardSnapshot([], 2, ts);
  assert.equal(idle.statusTone, 'idle');
  assert.equal(idle.connectedEnvs, 2);
  assert.equal(idle.runningCount, 0);
  assert.equal(idle.pendingCount, 0);
  assert.equal(idle.headline, '全部空闲');
  assert.match(idle.subtitle, /2 个环境/);

  const running = deriveFormCardSnapshot([
    makeAwarenessState({ threadId: 't1', phase: 'starting', threadTitle: 'Boot dev server', updatedAt: '2026-12-28T08:50:00.000Z' }),
    makeAwarenessState({ threadId: 't2', phase: 'running', threadTitle: 'Refactor FormCardSync', updatedAt: '2026-12-28T09:02:00.000Z' }),
    makeAwarenessState({ threadId: 't3', phase: 'completed', threadTitle: 'Old done thread', updatedAt: '2026-12-28T09:04:00.000Z' })
  ], 1, ts);
  assert.equal(running.statusTone, 'running');
  assert.equal(running.connectedEnvs, 1);
  assert.equal(running.runningCount, 2);
  assert.equal(running.pendingCount, 0);
  assert.equal(running.headline, '2 个运行中');
  assert.equal(running.primaryThreadTitle, 'Refactor FormCardSync');

  const warning = deriveFormCardSnapshot([
    makeAwarenessState({ threadId: 't1', phase: 'running', threadTitle: 'Build app', updatedAt: '2026-12-28T09:04:00.000Z' }),
    makeAwarenessState({ threadId: 't2', phase: 'waiting_for_input', threadTitle: 'Choose deploy target', updatedAt: '2026-12-28T09:03:00.000Z' }),
    makeAwarenessState({ threadId: 't3', phase: 'waiting_for_approval', threadTitle: 'Approve git push', updatedAt: '2026-12-28T09:01:00.000Z' })
  ], 3, ts);
  assert.equal(warning.statusTone, 'warning');
  assert.equal(warning.connectedEnvs, 3);
  assert.equal(warning.runningCount, 1);
  assert.equal(warning.pendingCount, 2);
  assert.equal(warning.headline, '2 个待处理');
  assert.match(warning.subtitle, /1 个运行中/);
  assert.equal(warning.primaryThreadTitle, 'Approve git push');
});

test('deriveFormCardSnapshot falls back to projectTitle, truncates long titles, and clamps invalid numbers', () => {
  const longTitle = 'A'.repeat(120);
  const clipped = deriveFormCardSnapshot([
    makeAwarenessState({ threadTitle: longTitle, phase: 'running' })
  ], -3.7, 0);
  assert.equal(clipped.connectedEnvs, 0);
  assert.equal(clipped.updatedAtLabel, '');
  assert.equal(clipped.primaryThreadTitle.length, 80);
  assert.ok(clipped.primaryThreadTitle.endsWith('…'));

  const projectFallback = deriveFormCardSnapshot([
    makeAwarenessState({ threadTitle: '   ', projectTitle: '  t3-harmony  ', phase: 'completed' })
  ], 2.9, Number.NaN);
  assert.equal(projectFallback.connectedEnvs, 2);
  assert.equal(projectFallback.statusTone, 'idle');
  assert.equal(projectFallback.primaryThreadTitle, 't3-harmony');
  assert.equal(projectFallback.updatedAtLabel, '');
});

test('formCardSnapshotEquals checks every field', () => {
  const base = deriveFormCardSnapshot([
    makeAwarenessState({ phase: 'running', threadTitle: 'Alpha' })
  ], 1, new Date(2026, 11, 28, 10, 15, 0).getTime());
  assert.equal(formCardSnapshotEquals(base, { ...base }), true);

  const mutations = [
    { appName: 'Other' },
    { connectedEnvs: 2 },
    { runningCount: 2 },
    { pendingCount: 1 },
    { headline: 'Changed' },
    { subtitle: 'Changed' },
    { statusTone: 'warning' },
    { primaryThreadTitle: 'Beta' },
    { updatedAtLabel: '10:16' }
  ];
  for (const patch of mutations) {
    assert.equal(formCardSnapshotEquals(base, { ...base, ...patch }), false);
  }
});

test('serializeFormCardSnapshot and parseFormCardSnapshot round-trip and reject malformed inputs', () => {
  const snapshot = deriveFormCardSnapshot([
    makeAwarenessState({ phase: 'waiting_for_approval', threadTitle: 'Approve release' }),
    makeAwarenessState({ threadId: 't2', phase: 'running', threadTitle: 'Run tests' })
  ], 2, new Date(2026, 11, 28, 14, 30, 0).getTime());

  const json = serializeFormCardSnapshot(snapshot);
  const parsed = parseFormCardSnapshot(json);
  assert.equal(formCardSnapshotEquals(snapshot, parsed), true);

  const empty = emptyFormCardSnapshot();
  for (const invalid of ['', '   ', '{', '[]', 'null', '42', '"hello"', '{"a":1}'.repeat(2000)]) {
    assert.deepEqual(parseFormCardSnapshot(invalid), empty);
  }

  const sanitized = parseFormCardSnapshot(JSON.stringify({
    appName: '  ',
    connectedEnvs: -5,
    runningCount: 3.9,
    pendingCount: 'bad',
    headline: 'Live',
    subtitle: '',
    statusTone: 'bogus',
    primaryThreadTitle: '  Sync worker  ',
    updatedAtLabel: ' 14:30 '
  }));
  assert.equal(sanitized.appName, 'T3 Code');
  assert.equal(sanitized.connectedEnvs, 0);
  assert.equal(sanitized.runningCount, 3);
  assert.equal(sanitized.pendingCount, 0);
  assert.equal(sanitized.headline, 'Live');
  assert.equal(sanitized.subtitle, empty.subtitle);
  assert.equal(sanitized.statusTone, 'offline');
  assert.equal(sanitized.primaryThreadTitle, 'Sync worker');
  assert.equal(sanitized.updatedAtLabel, '14:30');
});

test('stored formId helpers parse, deduplicate, bound, add, and remove without mutating inputs', () => {
  assert.deepEqual(parseStoredFormIds(''), []);
  assert.deepEqual(parseStoredFormIds('{'), []);
  assert.deepEqual(parseStoredFormIds('{}'), []);
  assert.deepEqual(
    parseStoredFormIds(JSON.stringify([' 101 ', '102', '101', '', 42, null, 'x'.repeat(200), '103'])),
    ['101', '102', '103']
  );

  const initial = ['101', '102'];
  const afterAdd = addStoredFormId(initial, ' 103 ');
  assert.deepEqual(initial, ['101', '102']);
  assert.deepEqual(afterAdd, ['101', '102', '103']);

  const deduped = addStoredFormId(afterAdd, '101');
  assert.deepEqual(deduped, ['102', '103', '101']);

  assert.deepEqual(addStoredFormId(deduped, '   '), deduped);

  let many = [];
  for (let i = 1; i <= 40; i += 1) {
    many = addStoredFormId(many, 'form-' + i);
  }
  assert.equal(many.length, 32);
  assert.equal(many[0], 'form-9');
  assert.equal(many[31], 'form-40');

  const removed = removeStoredFormId(afterAdd, ' 102 ');
  assert.deepEqual(afterAdd, ['101', '102', '103']);
  assert.deepEqual(removed, ['101', '103']);
  assert.deepEqual(removeStoredFormId(removed, 'missing'), ['101', '103']);
});

test('dynamic form config, FormCardSync, ShortcutFormAbility, and ShortcutCard follow strict ArkTS contract', async () => {
  const formConfig = JSON.parse(await read('entry/src/main/resources/base/profile/form_config.json'));
  assert.equal(formConfig.forms.length, 1);
  const [form] = formConfig.forms;
  assert.equal(form.name, 'T3CodeShortcuts');
  assert.equal(form.isDynamic, true);
  assert.equal(form.updateEnabled, true);
  assert.equal(form.updateDuration, 1);
  assert.equal(form.defaultDimension, '2*2');
  assert.deepEqual(form.supportDimensions, ['2*2', '2*4']);

  const files = [
    'entry/src/main/ets/protocol/FormCardState.ts',
    'entry/src/main/ets/services/FormCardSync.ets',
    'entry/src/main/ets/formextension/ShortcutFormAbility.ets',
    'entry/src/main/ets/formextension/ShortcutCard.ets'
  ];
  for (const rel of files) {
    const src = await read(rel);
    assert.doesNotMatch(src, /:\s*(?:any|unknown)\b|\bas\s+(?:any|unknown)\b/, `${rel} must not use any or unknown`);
  }

  const syncSrc = await read('entry/src/main/ets/services/FormCardSync.ets');
  assert.match(syncSrc, /'t3-form-cards'/);
  for (const fn of [
    'prepareFormCardSync',
    'registerFormCardId',
    'unregisterFormCardId',
    'readPersistedFormCardSnapshot',
    'syncFormCardEnvironmentStates',
    'removeFormCardEnvironment',
    'pushSnapshotToAllForms'
  ]) {
    assert.match(syncSrc, new RegExp(`export\\s+(?:async\\s+)?function\\s+${fn}\\b`));
  }
});
