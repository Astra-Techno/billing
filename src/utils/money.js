// Rounding used for every rupee/paise figure on invoices and quotes.
//
// It must give exactly the same result as App\Core\Money::round() in the API,
// so the total shown while typing is the total that gets saved. Both first
// clean binary noise by keeping 15 significant digits (2.5 * 0.09 is stored as
// 0.22499999999999998), then round half away from zero.
export function roundTo(n, places = 0) {
  const value = Number(n) || 0
  const factor = 10 ** places
  const scaled = Number((Math.abs(value) * factor).toPrecision(15))
  const r = Math.floor(scaled + 0.5)
  const result = (value < 0 ? -r : r) / factor
  return result === 0 ? 0 : result
}

export function round2(n) {
  return roundTo(n, 2)
}
