import { describe, it, expect } from 'vitest'
import { useConfirm } from './useConfirm'

describe('useConfirm()', () => {
  it('opens with the given text and resolves true on confirm', async () => {
    const { confirm, answer, state } = useConfirm()
    const p = confirm({ title: 'Delete this entry?', confirmLabel: 'Delete', danger: true })
    expect(state.open).toBe(true)
    expect(state.title).toBe('Delete this entry?')
    expect(state.confirmLabel).toBe('Delete')
    expect(state.danger).toBe(true)
    answer(true)
    await expect(p).resolves.toBe(true)
    expect(state.open).toBe(false)
  })

  it('resolves false on cancel and uses defaults', async () => {
    const { confirm, answer, state } = useConfirm()
    const p = confirm()
    expect(state.title).toBe('Are you sure?')
    expect(state.cancelLabel).toBe('Cancel')
    answer(false)
    await expect(p).resolves.toBe(false)
  })

  it('cancels an unanswered question when a new one opens', async () => {
    const { confirm, answer } = useConfirm()
    const first = confirm({ title: 'First' })
    const second = confirm({ title: 'Second' })
    await expect(first).resolves.toBe(false)
    answer(true)
    await expect(second).resolves.toBe(true)
  })
})
