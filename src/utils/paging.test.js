import { describe, it, expect, vi } from 'vitest'
import { fetchAllPages, listPages } from './paging'

const items = n => Array.from({ length: n }, (_, i) => ({ id: i + 1, name: `Item ${i + 1}` }))

function server(rows) {
  return vi.fn(async (page, limit) => ({
    rows: rows.slice((page - 1) * limit, page * limit),
    total: rows.length,
  }))
}

describe('fetchAllPages', () => {
  it('reads past the first 50 items', async () => {
    const fetchPage = server(items(130))
    const rows = await fetchAllPages(fetchPage, { pageSize: 50 })
    expect(rows).toHaveLength(130)
    expect(rows.at(-1).name).toBe('Item 130')
    expect(fetchPage).toHaveBeenCalledTimes(3)
  })

  it('stops after one call when everything fits', async () => {
    const fetchPage = server(items(12))
    expect(await fetchAllPages(fetchPage, { pageSize: 50 })).toHaveLength(12)
    expect(fetchPage).toHaveBeenCalledTimes(1)
  })

  it('stops on a short page even when the total is wrong', async () => {
    const fetchPage = vi.fn(async page => ({ rows: page === 1 ? items(50) : [], total: 9999 }))
    expect(await fetchAllPages(fetchPage, { pageSize: 50 })).toHaveLength(50)
    expect(fetchPage).toHaveBeenCalledTimes(2)
  })

  it('keeps a row once when pages overlap', async () => {
    const all = items(60)
    const fetchPage = vi.fn(async (page, limit) => ({
      rows: page === 1 ? all.slice(0, 50) : all.slice(49),
      total: 60,
    }))
    const rows = await fetchAllPages(fetchPage, { pageSize: 50 })
    expect(rows.map(r => r.id)).toEqual(all.map(r => r.id))
  })

  it('never asks for more than maxPages', async () => {
    const fetchPage = vi.fn(async (page, limit) => ({ rows: items(limit).map(r => ({ id: `${page}-${r.id}` })), total: Infinity }))
    await fetchAllPages(fetchPage, { pageSize: 10, maxPages: 3 })
    expect(fetchPage).toHaveBeenCalledTimes(3)
  })
})

describe('listPages', () => {
  it('sends the page and limit with the screen filters', async () => {
    const list = vi.fn(async () => ({ data: { data: items(3), total: 3 } }))
    const page = await listPages(list, 'Product', { 'filter.active': 1 })(2, 1000)
    expect(list).toHaveBeenCalledWith('Product', { 'filter.active': 1, limit: 1000, page: 2 })
    expect(page).toEqual({ rows: items(3), total: 3 })
  })
})
