<script setup>
import { nextTick, ref, watch } from 'vue'
import { useConfirm } from '../composables/useConfirm'

const { state, answer } = useConfirm()
const confirmBtn = ref(null)
const cancelBtn = ref(null)
let lastFocus = null

watch(() => state.open, async (open) => {
  if (open) {
    lastFocus = document.activeElement
    await nextTick()
    // Danger actions start on Cancel so Enter doesn't delete by accident
    ;(state.danger ? cancelBtn.value : confirmBtn.value)?.focus()
  } else if (lastFocus && typeof lastFocus.focus === 'function') {
    lastFocus.focus()
  }
})

function onKey(e) {
  if (e.key === 'Escape') { e.preventDefault(); answer(false) }
}
</script>

<template>
  <Teleport to="body">
    <Transition name="confirm-fade">
      <div v-if="state.open" class="fixed inset-0 z-[10000] flex items-end lg:items-center justify-center bg-black/40"
        @click.self="answer(false)" @keydown="onKey">
        <div role="alertdialog" aria-modal="true" aria-labelledby="confirm-sheet-title"
          :aria-describedby="state.message ? 'confirm-sheet-message' : undefined"
          class="confirm-panel w-full lg:max-w-sm bg-white rounded-t-2xl lg:rounded-2xl shadow-xl px-5 pt-3 pb-[calc(1.25rem+env(safe-area-inset-bottom))] lg:p-6">
          <div class="lg:hidden w-10 h-1 rounded-full bg-gray-300 mx-auto mb-4" aria-hidden="true"></div>
          <h2 id="confirm-sheet-title" class="text-lg font-semibold text-gray-900">{{ state.title }}</h2>
          <p v-if="state.message" id="confirm-sheet-message" class="text-[15px] text-gray-600 mt-2 leading-relaxed">{{ state.message }}</p>
          <div class="mt-5 flex flex-col-reverse lg:flex-row lg:justify-end gap-2">
            <button ref="cancelBtn" type="button" @click="answer(false)"
              class="min-h-[48px] lg:min-h-[40px] px-4 rounded-xl border border-gray-300 bg-white text-[15px] font-semibold text-gray-700 hover:bg-gray-50">
              {{ state.cancelLabel }}
            </button>
            <button ref="confirmBtn" type="button" @click="answer(true)"
              class="min-h-[48px] lg:min-h-[40px] px-4 rounded-xl text-[15px] font-semibold text-white"
              :class="state.danger ? 'bg-red-600 hover:bg-red-700' : 'bg-primary-600 hover:bg-primary-700'">
              {{ state.confirmLabel }}
            </button>
          </div>
        </div>
      </div>
    </Transition>
  </Teleport>
</template>

<style scoped>
.confirm-fade-enter-active, .confirm-fade-leave-active { transition: opacity .15s ease; }
.confirm-fade-enter-from, .confirm-fade-leave-to { opacity: 0; }
.confirm-fade-enter-active .confirm-panel { transition: transform .2s ease; }
.confirm-fade-enter-from .confirm-panel { transform: translateY(24px); }
</style>
