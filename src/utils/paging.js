/**
 * Reads every page of a list, for work that needs all the rows at once
 * (export, barcode labels) when the screen only shows them page by page.
 *
 * fetchPage(page, limit) must resolve to { rows, total }. Stops when the
 * total is reached, a page comes back short, or maxPages is hit. Rows that
 * arrive twice (a row added while paging shifts the next page) are kept once.
 */
export async function fetchAllPages(fetchPage, { pageSize = 1000, maxPages = 100 } = {}) {
  const rows = []
  const seen = new Set()
  for (let page = 1; page <= maxPages; page++) {
    const { rows: batch = [], total = 0 } = (await fetchPage(page, pageSize)) || {}
    for (const row of batch) {
      const key = row?.id ?? null
      if (key !== null) {
        if (seen.has(key)) continue
        seen.add(key)
      }
      rows.push(row)
    }
    if (batch.length < pageSize || rows.length >= total) break
  }
  return rows
}

/** Adapts list(name, params) from src/api into a fetchPage for fetchAllPages. */
export function listPages(listFn, name, params = {}) {
  return async (page, limit) => {
    const res = await listFn(name, { ...params, limit, page })
    const rows = res?.data?.data || []
    return { rows, total: Number(res?.data?.total ?? rows.length) }
  }
}
