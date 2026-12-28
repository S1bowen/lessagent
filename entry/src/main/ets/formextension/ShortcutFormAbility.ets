import { Want } from '@kit.AbilityKit';
import { FormExtensionAbility, formBindingData, formInfo, formProvider } from '@kit.FormKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { BusinessError } from '@kit.BasicServicesKit';
import {
  createFormCardBindingData,
  readPersistedFormCardSnapshot,
  readPersistedFormCardSnapshotSync,
  registerFormCardId,
  unregisterFormCardId
} from '../services/FormCardSync';

const LOG_TAG = 'ShortcutFormAbility';

function extractFormId(want: Want): string {
  const raw: Object | undefined = want.parameters?.[formInfo.FormParam.IDENTITY_KEY];
  if (typeof raw === 'string') return raw.trim();
  if (typeof raw === 'number' && Number.isFinite(raw)) return String(raw);
  return '';
}

function extractIsWideLayout(want: Want): boolean {
  const raw: Object | undefined = want.parameters?.[formInfo.FormParam.DIMENSION_KEY];
  if (typeof raw === 'number') {
    return raw === formInfo.FormDimension.Dimension_2_4;
  }
  if (typeof raw === 'string') {
    return raw === String(formInfo.FormDimension.Dimension_2_4) || raw === '2*4';
  }
  return false;
}

export default class ShortcutFormAbility extends FormExtensionAbility {
  private pushPersistedSnapshot(formId: string, isWideLayout?: boolean): void {
    const normalized = formId.trim();
    if (!normalized) return;
    void registerFormCardId(this.context, normalized)
      .then(async () => {
        const snapshot = await readPersistedFormCardSnapshot(this.context);
        await formProvider.updateForm(normalized, createFormCardBindingData(snapshot, isWideLayout));
      })
      .catch((err: BusinessError) => {
        const code = err?.code ?? 0;
        hilog.warn(0x0000, LOG_TAG, 'pushPersistedSnapshot failed formId=%{public}s code=%{public}d', normalized, code);
      });
  }

  onAddForm(want: Want): formBindingData.FormBindingData {
    const formId = extractFormId(want);
    const isWideLayout = extractIsWideLayout(want);
    const initialSnapshot = readPersistedFormCardSnapshotSync(this.context);
    if (formId) {
      this.pushPersistedSnapshot(formId, isWideLayout);
    }
    return createFormCardBindingData(initialSnapshot, isWideLayout);
  }

  onCastToNormalForm(formId: string): void {
    this.pushPersistedSnapshot(formId);
  }

  onUpdateForm(formId: string, _wantParams?: Record<string, Object>): void {
    this.pushPersistedSnapshot(formId);
  }

  onRemoveForm(formId: string): void {
    const normalized = formId.trim();
    if (!normalized) return;
    void unregisterFormCardId(this.context, normalized).catch((err: BusinessError) => {
      const code = err?.code ?? 0;
      hilog.warn(0x0000, LOG_TAG, 'onRemoveForm failed formId=%{public}s code=%{public}d', normalized, code);
    });
  }
}
