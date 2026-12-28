import test from 'node:test';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import {
  computeSubagentOverview,
  filterSubagentNodes,
  subagentFilterCount,
  subagentStageSummary
} from '../entry/src/main/ets/protocol/SubagentUi.ts';

function makeNode(overrides = {}) {
  return {
    id: 'n-1',
    title: 'Worker',
    status: 'running',
    displayStatus: 'running',
    parked: false,
    origin: 'app_owned',
    driver: 'codex',
    childThreadId: 'thr-1',
    remoteThreadId: '',
    remoteEnvironmentId: '',
    remoteLabel: '',
    detail: '',
    canStop: false,
    pendingKind: '',
    runId: 'run-1',
    startedAt: '',
    completedAt: '',
    updatedAt: '',
    isWorkflow: false,
    parentAgentId: '',
    creationSource: 'tool',
    creationSourceLabel: '工具调用',
    depth: 0,
    cappedDepth: 0,
    directChildCount: 0,
    totalDescendantCount: 0,
    activeDescendantCount: 0,
    children: [],
    ...overrides
  };
}

test('computeSubagentOverview computes accurate counts and clamped progressRatio', () => {
  assert.deepEqual(computeSubagentOverview([]), {
    total: 0,
    running: 0,
    waiting: 0,
    attention: 0,
    completed: 0,
    failed: 0,
    progressRatio: 0
  });

  const nodes = [
    makeNode({ id: 'a', displayStatus: 'running', status: 'running' }),
    makeNode({ id: 'b', displayStatus: 'pending', status: 'pending', pendingKind: 'approval' }),
    makeNode({ id: 'c', displayStatus: 'waiting', status: 'idle', parked: true }),
    makeNode({ id: 'd', displayStatus: 'completed', status: 'completed' }),
    makeNode({ id: 'e', displayStatus: 'failed', status: 'failed' }),
    makeNode({ id: 'f', displayStatus: 'cancelled', status: 'cancelled' }),
    makeNode({ id: 'g', displayStatus: 'interrupted', status: 'interrupted', pendingKind: 'user_input' }),
    makeNode({ id: 'h', displayStatus: 'idle', status: 'idle' })
  ];

  const stats = computeSubagentOverview(nodes);
  assert.deepEqual(stats, {
    total: 8,
    running: 2,
    waiting: 1,
    attention: 2,
    completed: 1,
    failed: 3,
    progressRatio: 0.5
  });

  const allDone = computeSubagentOverview([
    makeNode({ id: 'd1', displayStatus: 'completed', status: 'completed' }),
    makeNode({ id: 'd2', displayStatus: 'completed', status: 'completed' })
  ]);
  assert.equal(allDone.progressRatio, 1);
});

test('subagentFilterCount counts nodes per SubagentFilterKind', () => {
  const nodes = [
    makeNode({ id: 'a', displayStatus: 'running' }),
    makeNode({ id: 'b', displayStatus: 'waiting', parked: true, pendingKind: 'approval' }),
    makeNode({ id: 'c', displayStatus: 'completed' }),
    makeNode({ id: 'd', displayStatus: 'failed' }),
    makeNode({ id: 'e', displayStatus: 'idle' })
  ];

  assert.equal(subagentFilterCount(nodes, 'all'), 5);
  assert.equal(subagentFilterCount(nodes, 'active'), 2);
  assert.equal(subagentFilterCount(nodes, 'attention'), 1);
  assert.equal(subagentFilterCount(nodes, 'done'), 2);
});

test('filterSubagentNodes filters by status, collapses nested descendants, and preserves visible attention children', () => {
  const root = makeNode({
    id: 'root',
    displayStatus: 'running',
    totalDescendantCount: 2,
    activeDescendantCount: 1
  });
  const child = makeNode({
    id: 'child',
    parentAgentId: 'root',
    depth: 1,
    cappedDepth: 1,
    displayStatus: 'waiting',
    pendingKind: 'user_input',
    totalDescendantCount: 1
  });
  const grandchild = makeNode({
    id: 'grandchild',
    parentAgentId: 'child',
    depth: 2,
    cappedDepth: 2,
    displayStatus: 'completed'
  });
  const sibling = makeNode({
    id: 'sibling',
    displayStatus: 'failed'
  });

  const flat = [root, child, grandchild, sibling];

  assert.deepEqual(
    filterSubagentNodes(flat, 'all', []).map((n) => n.id),
    ['root', 'child', 'grandchild', 'sibling']
  );

  // Collapsing root hides both child and grandchild in 'all'
  assert.deepEqual(
    filterSubagentNodes(flat, 'all', ['root']).map((n) => n.id),
    ['root', 'sibling']
  );

  // Collapsing only child hides grandchild while keeping root & child
  assert.deepEqual(
    filterSubagentNodes(flat, 'all', ['child']).map((n) => n.id),
    ['root', 'child', 'sibling']
  );

  // In 'active' filter, both root and child are active, so collapsing root hides child
  assert.deepEqual(
    filterSubagentNodes(flat, 'active', []).map((n) => n.id),
    ['root', 'child']
  );
  assert.deepEqual(
    filterSubagentNodes(flat, 'active', ['root']).map((n) => n.id),
    ['root']
  );

  // In 'attention' filter, root does NOT match, so collapsing root must NOT hide matching child
  assert.deepEqual(
    filterSubagentNodes(flat, 'attention', ['root']).map((n) => n.id),
    ['child']
  );

  // In 'done' filter, grandchild and sibling are visible even if root is collapsed
  assert.deepEqual(
    filterSubagentNodes(flat, 'done', ['root']).map((n) => n.id),
    ['grandchild', 'sibling']
  );

  // Cycle safety
  const cyclic = [
    makeNode({ id: 'x', parentAgentId: 'y' }),
    makeNode({ id: 'y', parentAgentId: 'x' })
  ];
  assert.deepEqual(
    filterSubagentNodes(cyclic, 'all', ['z']).map((n) => n.id),
    ['x', 'y']
  );
});

test('subagentStageSummary formats concise single-line metadata cleanly', () => {
  assert.equal(
    subagentStageSummary(makeNode({
      creationSourceLabel: '工作流',
      remoteEnvironmentId: 'env-1',
      remoteLabel: 'Build Mac',
      parked: true,
      status: 'idle',
      displayStatus: 'waiting',
      totalDescendantCount: 3,
      activeDescendantCount: 2
    })),
    '工作流 · 远端 Build Mac · 驻留待唤醒 · 子任务 2/3 进行中'
  );

  assert.equal(
    subagentStageSummary(makeNode({
      creationSourceLabel: '委派',
      remoteEnvironmentId: 'env-fallback',
      remoteLabel: '',
      totalDescendantCount: 2,
      activeDescendantCount: 0
    })),
    '委派 · 远端 env-fallback · 2 个子任务'
  );

  assert.equal(
    subagentStageSummary(makeNode({
      creationSourceLabel: '',
      remoteEnvironmentId: '',
      driver: 'claudeAgent'
    })),
    'claudeAgent'
  );

  assert.equal(
    subagentStageSummary(makeNode({
      creationSourceLabel: '',
      remoteEnvironmentId: '',
      driver: ''
    })),
    ''
  );
});

test('ThreadAgentsPanel.ets uses HarmonyOS-native hierarchy without ASCII tree hack and obeys theme token rules', async () => {
  const source = await readFile(
    new URL('../entry/src/main/ets/components/ThreadAgentsPanel.ets', import.meta.url),
    'utf8'
  );

  // Zero ASCII tree hack
  assert.equal(source.includes('└'), false, 'ThreadAgentsPanel.ets must not use ASCII └ tree hack');

  // Strict ArkTS & Circle rules
  assert.doesNotMatch(source, /Circle\s*\(\s*\)\s*\.\s*(fill|stroke)/);
  assert.doesNotMatch(source, /\bprivate\s+@Builder\b/);
  assert.doesNotMatch(source, /:\s*(any|unknown)\b/);

  // Theme token safety rules (mirroring theme-tokens.test.mjs)
  assert.equal(
    /\.fontColor\((?:[^()\n]|\([^()\n]*\))*app\.color\.primary\b/.test(source),
    false,
    'ThreadAgentsPanel.ets must use app.color.primary_text instead of app.color.primary in fontColor'
  );
  assert.equal(
    /\.backgroundColor\((?:[^()\n]|\([^()\n]*\))*app\.color\.danger\b/.test(source),
    false,
    'ThreadAgentsPanel.ets must not use app.color.danger directly in backgroundColor'
  );

  // HarmonyOS-native UI features
  assert.match(source, /ProgressType\.Linear/);
  assert.match(source, /animateTo\(\{\s*duration:\s*180,\s*curve:\s*Curve\.EaseOut\s*\}/);
  assert.match(source, /LoadingProgress\(\)/);
  assert.match(source, /\.stateStyles\(/);
  assert.match(source, /app\.media\.ui_chevron_right/);
  assert.match(source, /app\.media\.ui_chevron_down/);
  assert.match(source, /computeSubagentOverview/);
  assert.match(source, /filterSubagentNodes/);
  assert.match(source, /subagentFilterCount/);
  assert.match(source, /subagentStageSummary/);
  assert.ok(source.includes("'全部'"));
  assert.ok(source.includes("'进行中'"));
  assert.ok(source.includes("'待处理'"));
  assert.ok(source.includes("'已结束'"));

  // Preserve compatibility structure for phase5 harnesses
  const structIdx = source.indexOf('export struct ThreadAgentsPanel {');
  const resolvedIdx = source.indexOf('private resolvedTree(): SubagentTreeResult');
  const firstBuilderIdx = source.indexOf('\n  @Builder');
  assert.ok(structIdx > 0 && resolvedIdx > structIdx && firstBuilderIdx > resolvedIdx);
});

test('FloatingStatusCapsule.ets polishes subagents segment and obeys theme token rules', async () => {
  const source = await readFile(
    new URL('../entry/src/main/ets/components/FloatingStatusCapsule.ets', import.meta.url),
    'utf8'
  );

  // Preserve props and callbacks
  assert.match(source, /@Prop @Watch\('syncTimer'\) model: FloatingCapsuleModel/);
  assert.match(source, /@Prop showScrollToEnd: boolean/);
  assert.match(source, /onOpenAgents:\s*\(\)\s*=>\s*void/);
  assert.match(source, /onOpenBrowserPreview:\s*\(\)\s*=>\s*void/);

  // Polished subagent live indicator & pressed state
  assert.match(source, /this\.model\.agents\.liveCount > 0/);
  assert.match(source, /app\.media\.ui_subagents/);
  assert.match(source, /app\.color\.primary_text/);
  assert.match(source, /app\.color\.info_bg/);

  // Theme token safety
  assert.equal(
    /\.fontColor\((?:[^()\n]|\([^()\n]*\))*app\.color\.primary\b/.test(source),
    false,
    'FloatingStatusCapsule.ets must not use app.color.primary in fontColor'
  );
  assert.equal(
    /\.backgroundColor\((?:[^()\n]|\([^()\n]*\))*app\.color\.danger\b/.test(source),
    false,
    'FloatingStatusCapsule.ets must not use app.color.danger directly in backgroundColor'
  );
  assert.doesNotMatch(source, /:\s*(any|unknown)\b/);
});
