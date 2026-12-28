// Pure UI view-model helpers for ThreadAgentsPanel.
// Uses `import type` only so ArkTS strict mode (API 20) and Node --experimental-strip-types share one source.

import type { SubagentTreeNode } from './ThreadItems';

export type SubagentFilterKind = 'all' | 'active' | 'attention' | 'done';

export interface SubagentOverviewStats {
  total: number;
  running: number;
  waiting: number;
  attention: number;
  completed: number;
  failed: number;
  progressRatio: number;
}

function isRunningStatus(displayStatus: string): boolean {
  return displayStatus === 'running' || displayStatus === 'pending';
}

function isWaitingStatus(displayStatus: string): boolean {
  return displayStatus === 'waiting';
}

function isActiveStatus(displayStatus: string): boolean {
  return isRunningStatus(displayStatus) || isWaitingStatus(displayStatus);
}

function isFailedOrStoppedStatus(displayStatus: string): boolean {
  return displayStatus === 'failed' || displayStatus === 'cancelled' || displayStatus === 'interrupted';
}

function isDoneStatus(displayStatus: string): boolean {
  return displayStatus === 'completed' || isFailedOrStoppedStatus(displayStatus);
}

function needsAttention(node: SubagentTreeNode): boolean {
  return node.pendingKind.trim().length > 0;
}

function matchesFilter(node: SubagentTreeNode, filter: SubagentFilterKind): boolean {
  if (filter === 'all') return true;
  if (filter === 'active') return isActiveStatus(node.displayStatus);
  if (filter === 'attention') return needsAttention(node);
  return isDoneStatus(node.displayStatus);
}

export function computeSubagentOverview(flat: SubagentTreeNode[]): SubagentOverviewStats {
  const total: number = flat.length;
  let running: number = 0;
  let waiting: number = 0;
  let attention: number = 0;
  let completed: number = 0;
  let failed: number = 0;

  for (let i = 0; i < flat.length; i += 1) {
    const node: SubagentTreeNode = flat[i];
    if (isRunningStatus(node.displayStatus)) {
      running += 1;
    } else if (isWaitingStatus(node.displayStatus)) {
      waiting += 1;
    } else if (node.displayStatus === 'completed') {
      completed += 1;
    } else if (isFailedOrStoppedStatus(node.displayStatus)) {
      failed += 1;
    }
    if (needsAttention(node)) {
      attention += 1;
    }
  }

  const settled: number = completed + failed;
  const rawRatio: number = total > 0 ? settled / total : 0;
  const progressRatio: number = rawRatio < 0 ? 0 : (rawRatio > 1 ? 1 : rawRatio);

  return {
    total,
    running,
    waiting,
    attention,
    completed,
    failed,
    progressRatio
  };
}

export function subagentFilterCount(flat: SubagentTreeNode[], filter: SubagentFilterKind): number {
  if (filter === 'all') return flat.length;
  let count: number = 0;
  for (let i = 0; i < flat.length; i += 1) {
    if (matchesFilter(flat[i], filter)) {
      count += 1;
    }
  }
  return count;
}

function hasCollapsedVisibleAncestor(
  node: SubagentTreeNode,
  parentById: Map<string, string>,
  collapsedSet: Set<string>,
  visibleIds: Set<string>
): boolean {
  let cursor: string = node.parentAgentId;
  const visited: Set<string> = new Set<string>([node.id]);
  while (cursor.length > 0) {
    if (visited.has(cursor)) {
      return false;
    }
    visited.add(cursor);
    if (collapsedSet.has(cursor) && visibleIds.has(cursor)) {
      return true;
    }
    cursor = parentById.get(cursor) || '';
  }
  return false;
}

export function filterSubagentNodes(
  flat: SubagentTreeNode[],
  filter: SubagentFilterKind,
  collapsedParentIds: string[]
): SubagentTreeNode[] {
  if (flat.length === 0) return [];

  const parentById: Map<string, string> = new Map<string, string>();
  const matched: SubagentTreeNode[] = [];
  const visibleIds: Set<string> = new Set<string>();

  for (let i = 0; i < flat.length; i += 1) {
    const node: SubagentTreeNode = flat[i];
    parentById.set(node.id, node.parentAgentId);
    if (matchesFilter(node, filter)) {
      matched.push(node);
      visibleIds.add(node.id);
    }
  }

  if (collapsedParentIds.length === 0) {
    return matched;
  }

  const collapsedSet: Set<string> = new Set<string>(collapsedParentIds);
  const result: SubagentTreeNode[] = [];
  for (let i = 0; i < matched.length; i += 1) {
    const node: SubagentTreeNode = matched[i];
    if (!hasCollapsedVisibleAncestor(node, parentById, collapsedSet, visibleIds)) {
      result.push(node);
    }
  }
  return result;
}

export function subagentStageSummary(node: SubagentTreeNode): string {
  const parts: string[] = [];

  const sourceLabel: string = node.creationSourceLabel.trim();
  if (sourceLabel.length > 0) {
    parts.push(sourceLabel);
  }

  const remoteEnv: string = node.remoteEnvironmentId.trim();
  if (remoteEnv.length > 0) {
    const remoteDisplay: string = node.remoteLabel.trim() || remoteEnv;
    parts.push('远端 ' + remoteDisplay);
  }

  if (node.parked && (node.status === 'idle' || node.displayStatus === 'waiting')) {
    parts.push('驻留待唤醒');
  }

  if (node.totalDescendantCount > 0) {
    if (node.activeDescendantCount > 0) {
      parts.push('子任务 ' + String(node.activeDescendantCount) + '/' + String(node.totalDescendantCount) + ' 进行中');
    } else {
      parts.push(String(node.totalDescendantCount) + ' 个子任务');
    }
  }

  if (parts.length === 0) {
    const driverLabel: string = node.driver.trim();
    if (driverLabel.length > 0) {
      parts.push(driverLabel);
    }
  }

  return parts.join(' · ');
}
