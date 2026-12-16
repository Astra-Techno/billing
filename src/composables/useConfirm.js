import { reactive } from 'vue'

// One confirm sheet for the whole app (rendered by ConfirmSheet.vue in App.vue).
// Replaces window.confirm(), which looks like a browser error on phones and
// can't be styled or translated.
const state = reactive({
  open: false,
  title: '',
  message: '',
  confirmLabel: 'OK',
  cancelLabel: 'Cancel',
  danger: false,
})
let resolver = null

export function useConfirm() {
  /**
   * Ask the user to confirm. Resolves true on confirm, false on cancel.
   * confirm({ title, message, confirmLabel, cancelLabel, danger })
   */
  function confirm(opts = {}) {
    if (resolver) resolver(false) // a new question replaces an unanswered one
    Object.assign(state, {
      title: opts.title || 'Are you sure?',
      message: opts.message || '',
      confirmLabel: opts.confirmLabel || 'OK',
      cancelLabel: opts.cancelLabel || 'Cancel',
      danger: !!opts.danger,
      open: true,
    })
    return new Promise(resolve => { resolver = resolve })
  }

  function answer(value) {
    state.open = false
    const r = resolver
    resolver = null
    if (r) r(value)
  }

  return { confirm, answer, state }
}
