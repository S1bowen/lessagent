import { formProvider, formBindingData } from '@kit.FormKit';
import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { ThreadAwarenessState } from '../protocol/Awareness';
import {
  FormCardSnapshot,
  addStoredFormId,
  deriveFormCardSnapshot,
  emptyFormCardSnapshot,
  formCardSnapshotEquals,
  parseFormCardSnapshot,
  parseStoredFormIds,
  removeStoredFormId,
  serializeFormCardSnapshot
} from '../protocol/FormCardState';

const PREFS_NAME = 't3-form-cards';
const KEY_FORM_IDS = 'formIds';
const KEY_SNAPSHOT = 'snapshot';
const LOG_TAG = 'FormCardSync';
const FORM_NOT_EXIST_ERROR = 16501001;

let boundContext: common.Context | undefined = undefined;
const environmentStates: Map<string, ThreadAwarenessState[]> = new Map();
const connectedEnvironments: Set<string> = new Set();
let lastPushedSnapshot: FormCardSnapshot | undefined = undefined;

function resolveContext(context?: common.Context): common.Context | undefined {
  if (context !== undefined) {
    if (boundContext === undefined) boundContext = context;
    return context;
  }
  return boundContext;
}

async function openFreshStore(context: common.Context): Promise<preferences.Preferences | undefined> {
  try {
    try {
      await preferences.removePreferencesFromCache(context, PREFS_NAME);
    } catch (_) {
      // Cache entry may not exist yet; continue opening store from disk.
    }
    return await preferences.getPreferences(context, PREFS_NAME);
  } catch (err) {
    const code = (err as BusinessError)?.code ?? 0;
    hilog.warn(0x0000, LOG_TAG, 'openFreshStore failed code=%{public}d', code);
    return undefined;
  }
}

function collectAllAwarenessStates(): ThreadAwarenessState[] {
  const combined: ThreadAwarenessState[] = [];
  environmentStates.forEach((states: ThreadAwarenessState[]) => {
    for (let i = 0; i < states.length; i += 1) {
      combined.push(states[i]);
    }
  });
  return combined;
}

export function createFormCardBindingData(
  snapshot: FormCardSnapshot,
  isWideLayout?: boolean
): formBindingData.FormBindingData {
  const payload: Record<string, Object> = {
    'appName': snapshot.appName,
    'connectedEnvs': snapshot.connectedEnvs,
    'runningCount': snapshot.runningCount,
    'pendingCount': snapshot.pendingCount,
    'headline': snapshot.headline,
    'subtitle': snapshot.subtitle,
    'statusTone': snapshot.statusTone,
    'primaryThreadTitle': snapshot.primaryThreadTitle,
    'updatedAtLabel': snapshot.updatedAtLabel
  };
  if (isWideLayout !== undefined) {
    payload['isWideLayout'] = isWideLayout;
  }
  return formBindingData.createFormBindingData(payload);
}

export function readPersistedFormCardSnapshotSync(context?: common.Context): FormCardSnapshot {
  const ctx = resolveContext(context);
  if (ctx === undefined) return emptyFormCardSnapshot();
  try {
    try {
      preferences.removePreferencesFromCacheSync(ctx, { name: PREFS_NAME });
    } catch (_) {
      // Ignore if not cached yet.
    }
    const store = preferences.getPreferencesSync(ctx, { name: PREFS_NAME });
    const raw = store.getSync(KEY_SNAPSHOT, '');
    return parseFormCardSnapshot(typeof raw === 'string' ? raw : '');
  } catch (_) {
    return emptyFormCardSnapshot();
  }
}

export async function prepareFormCardSync(context: common.Context): Promise<FormCardSnapshot> {
  boundContext = context;
  const snapshot = await readPersistedFormCardSnapshot(context);
  if (lastPushedSnapshot === undefined) {
    lastPushedSnapshot = snapshot;
  }
  return snapshot;
}

export async function registerFormCardId(context: common.Context, formId: string): Promise<string[]> {
  const ctx = resolveContext(context);
  if (ctx === undefined) return [];
  try {
    const store = await openFreshStore(ctx);
    if (store === undefined) return [];
    const raw = await store.get(KEY_FORM_IDS, '[]');
    const existing = parseStoredFormIds(typeof raw === 'string' ? raw : '[]');
    const next = addStoredFormId(existing, formId);
    await store.put(KEY_FORM_IDS, JSON.stringify(next));
    await store.flush();
    return next;
  } catch (err) {
    const code = (err as BusinessError)?.code ?? 0;
    hilog.warn(0x0000, LOG_TAG, 'registerFormCardId failed code=%{public}d', code);
    return [];
  }
}

export async function unregisterFormCardId(context: common.Context, formId: string): Promise<string[]> {
  const ctx = resolveContext(context);
  if (ctx === undefined) return [];
  try {
    const store = await openFreshStore(ctx);
    if (store === undefined) return [];
    const raw = await store.get(KEY_FORM_IDS, '[]');
    const existing = parseStoredFormIds(typeof raw === 'string' ? raw : '[]');
    const next = removeStoredFormId(existing, formId);
    await store.put(KEY_FORM_IDS, JSON.stringify(next));
    await store.flush();
    return next;
  } catch (err) {
    const code = (err as BusinessError)?.code ?? 0;
    hilog.warn(0x0000, LOG_TAG, 'unregisterFormCardId failed code=%{public}d', code);
    return [];
  }
}

export async function readPersistedFormCardSnapshot(context?: common.Context): Promise<FormCardSnapshot> {
  const ctx = resolveContext(context);
  if (ctx === undefined) return emptyFormCardSnapshot();
  try {
    const store = await openFreshStore(ctx);
    if (store === undefined) return emptyFormCardSnapshot();
    const raw = await store.get(KEY_SNAPSHOT, '');
    return parseFormCardSnapshot(typeof raw === 'string' ? raw : '');
  } catch (err) {
    const code = (err as BusinessError)?.code ?? 0;
    hilog.warn(0x0000, LOG_TAG, 'readPersistedFormCardSnapshot failed code=%{public}d', code);
    return emptyFormCardSnapshot();
  }
}

export async function pushSnapshotToAllForms(
  snapshot: FormCardSnapshot,
  context?: common.Context
): Promise<number> {
  const ctx = resolveContext(context);
  if (ctx === undefined) return 0;

  let formIds: string[] = [];
  try {
    const store = await openFreshStore(ctx);
    if (store === undefined) return 0;
    await store.put(KEY_SNAPSHOT, serializeFormCardSnapshot(snapshot));
    await store.flush();
    const rawIds = await store.get(KEY_FORM_IDS, '[]');
    formIds = parseStoredFormIds(typeof rawIds === 'string' ? rawIds : '[]');
    lastPushedSnapshot = snapshot;
  } catch (err) {
    const code = (err as BusinessError)?.code ?? 0;
    hilog.warn(0x0000, LOG_TAG, 'persist snapshot failed code=%{public}d', code);
    return 0;
  }

  if (formIds.length === 0) return 0;

  const bindingData = createFormCardBindingData(snapshot);
  const staleIds: string[] = [];
  let updated = 0;

  for (let i = 0; i < formIds.length; i += 1) {
    const formId = formIds[i];
    try {
      await formProvider.updateForm(formId, bindingData);
      updated += 1;
    } catch (err) {
      const code = (err as BusinessError)?.code ?? 0;
      if (code === FORM_NOT_EXIST_ERROR) {
        staleIds.push(formId);
      } else {
        hilog.warn(0x0000, LOG_TAG, 'updateForm failed formId=%{public}s code=%{public}d', formId, code);
      }
    }
  }

  if (staleIds.length > 0) {
    try {
      const store = await openFreshStore(ctx);
      if (store === undefined) return updated;
      const rawIds = await store.get(KEY_FORM_IDS, '[]');
      let remaining = parseStoredFormIds(typeof rawIds === 'string' ? rawIds : '[]');
      for (let i = 0; i < staleIds.length; i += 1) {
        remaining = removeStoredFormId(remaining, staleIds[i]);
      }
      await store.put(KEY_FORM_IDS, JSON.stringify(remaining));
      await store.flush();
    } catch (err) {
      const code = (err as BusinessError)?.code ?? 0;
      hilog.warn(0x0000, LOG_TAG, 'prune stale formIds failed code=%{public}d', code);
    }
  }

  return updated;
}

export async function syncFormCardEnvironmentStates(
  localId: string,
  states: ThreadAwarenessState[],
  connected: boolean,
  context?: common.Context
): Promise<FormCardSnapshot> {
  const key = localId.trim();
  if (key !== '') {
    if (connected) {
      connectedEnvironments.add(key);
    } else {
      connectedEnvironments.delete(key);
    }
    if (states.length > 0) {
      environmentStates.set(key, states.slice());
    } else {
      environmentStates.delete(key);
    }
  }

  const next = deriveFormCardSnapshot(collectAllAwarenessStates(), connectedEnvironments.size);
  if (lastPushedSnapshot !== undefined && formCardSnapshotEquals(lastPushedSnapshot, next)) {
    return next;
  }
  await pushSnapshotToAllForms(next, context);
  return next;
}

export async function removeFormCardEnvironment(
  localId: string,
  context?: common.Context
): Promise<FormCardSnapshot> {
  const key = localId.trim();
  if (key !== '') {
    environmentStates.delete(key);
    connectedEnvironments.delete(key);
  }

  const next = deriveFormCardSnapshot(collectAllAwarenessStates(), connectedEnvironments.size);
  if (lastPushedSnapshot !== undefined && formCardSnapshotEquals(lastPushedSnapshot, next)) {
    return next;
  }
  await pushSnapshotToAllForms(next, context);
  return next;
}
