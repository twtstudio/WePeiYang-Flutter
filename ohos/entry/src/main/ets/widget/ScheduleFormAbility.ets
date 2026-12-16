import { Want } from '@kit.AbilityKit';
import { formBindingData, FormExtensionAbility, formInfo } from '@kit.FormKit';
import {
  refreshScheduleForm, registerScheduleForm, scheduleBinding, scheduleNextRefresh, unregisterScheduleForm,
} from './ScheduleFormData';

export default class ScheduleFormAbility extends FormExtensionAbility {
  onAddForm(want: Want): formBindingData.FormBindingData {
    const dir = this.context.getApplicationContext().filesDir;
    const params = want.parameters;
    const extra = params?.['ohos.extra.form'] as Record<string, Object> | undefined;
    const rawId = params?.[formInfo.FormParam.IDENTITY_KEY] ?? extra?.['formId'];
    const size = params?.[formInfo.FormParam.DIMENSION_KEY];
    const dimension = this.dimensionFor(typeof size === 'number' ? size : undefined);
    if (typeof rawId === 'string' && rawId) {
      registerScheduleForm(dir, rawId, dimension);
      scheduleNextRefresh(dir, rawId);
    }
    return scheduleBinding(dir, dimension);
  }

  onUpdateForm(formId: string): void {
    refreshScheduleForm(this.context.getApplicationContext().filesDir, formId).catch(() => {});
  }

  onSizeChanged(formId: string, newDimension: formInfo.FormDimension, _newRect: formInfo.Rect): void {
    const dir = this.context.getApplicationContext().filesDir;
    registerScheduleForm(dir, formId, this.dimensionFor(newDimension));
    this.onUpdateForm(formId);
  }

  private dimensionFor(size: number | undefined): string {
    return size === formInfo.FormDimension.Dimension_4_4 ? '4*4' : '2*2';
  }

  onCastToNormalForm(formId: string): void {
    this.onUpdateForm(formId);
  }

  onRemoveForm(formId: string): void {
    unregisterScheduleForm(this.context.getApplicationContext().filesDir, formId);
  }
}
