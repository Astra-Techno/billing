import { describe, it, expect } from 'vitest'
import { roundTo, round2 } from './money'
import cases from '../../api/tests/fixtures/rounding-cases.json'

// The same cases are checked against App\Core\Money by PHPUnit, so the
// totals shown while typing match the totals the API saves.
describe('roundTo() matches the API rounding', () => {
  for (const c of cases) {
    it(c.why, () => {
      expect(roundTo(c.value, c.places)).toBe(c.expected)
    })
  }
})

describe('round2()', () => {
  it('rounds 2.50 x 9% CGST to 0.23', () => {
    expect(round2(2.5 * 9 / 100)).toBe(0.23)
  })
})
