/**
 * Fast purchase for one Stage Plan. Only uses the existing authorized supply
 * purchase endpoint; never saves or changes a plan, nor consumes inventory.
 */
export const STAGE_STOCK_KEYS = [
  'bidons_water_bottles', 'energy_gels', 'nutrition_packs',
  'race_jersey_complete', 'rain_jackets',
] as const
export type StageStockKey = typeof STAGE_STOCK_KEYS[number]
export type StageStockNeeds = Record<StageStockKey, number>
type StockRow = { supply_key: string; quantity_available: number | string }
type CatalogRow = { supply_key: string; catalog_item_id: string | null }
type Order = { key: StageStockKey; quantity: number; catalogItemId: string }
type PurchaseResult = { key: StageStockKey; quantity: number; cost: number }
type Dependencies = {
  teamId: string
  needs: StageStockNeeds
  displayedStock: readonly StockRow[]
  loadAvailability: () => Promise<readonly StockRow[]>
  loadCatalog: () => Promise<{ club_id: string; items: readonly CatalogRow[] }>
  purchase: (params: { clubId: string; catalogItemId: string; quantity: number; idempotencyKey: string }) => Promise<unknown>
  makeIdempotencyKey: () => string
  isCurrent: () => boolean
}

export function getStageStockShortages(needs: StageStockNeeds, stock: readonly StockRow[]): StageStockNeeds {
  return Object.fromEntries(STAGE_STOCK_KEYS.map(key => {
    const need = Number(needs[key])
    const available = Number(stock.find(row => row.supply_key === key)?.quantity_available ?? 0)
    return [key, Number.isSafeInteger(need) && need >= 0 && Number.isSafeInteger(available) && available >= 0
      ? Math.max(0, need - available) : 0]
  })) as StageStockNeeds
}

function validateAvailability(rows: readonly StockRow[], needs: StageStockNeeds) {
  for (const key of STAGE_STOCK_KEYS) {
    const need = needs[key]
    if (!Number.isSafeInteger(need) || need < 0 || need > 10000) throw Error('Invalid stage supply need')
    const matches = rows.filter(r => r.supply_key === key)
    const value = Number(matches[0]?.quantity_available)
    if (matches.length !== 1 || matches[0].quantity_available === null || matches[0].quantity_available === '' ||
        !Number.isSafeInteger(value) || value < 0) throw Error('Live stage supply availability is incomplete')
  }
}

/**
 * The displayed shortages are an upper bound on this click. Re-read stock
 * before each order, so purchases already made elsewhere reduce the quantity.
 * Single-item orders are not an atomic batch: never automatically retry an
 * uncertain result or undo a successful purchase.
 */
export async function purchaseMissingStageSupplies(deps: Dependencies): Promise<{ purchased: PurchaseResult[]; error: 'failed' | 'changed' | null }> {
  const purchased: PurchaseResult[] = []
  const current = () => {
    if (!deps.isCurrent()) throw new Error('stage-context-changed')
  }
  try {
    current()
    if (!deps.teamId) throw Error('No participating club')
    const displayed = getStageStockShortages(deps.needs, deps.displayedStock)
    if (STAGE_STOCK_KEYS.every(key => displayed[key] === 0)) return { purchased, error: null }
    const catalog = await deps.loadCatalog()
    current()
    if (!catalog.club_id || !Array.isArray(catalog.items)) throw Error('Invalid club supply catalog')
    let availability = await deps.loadAvailability()
    current()
    validateAvailability(availability, deps.needs)
    const fresh = getStageStockShortages(deps.needs, availability)
    const orders: Order[] = []
    for (const key of STAGE_STOCK_KEYS) {
      const quantity = Math.min(displayed[key], fresh[key])
      if (quantity === 0) continue
      const matches = catalog.items.filter(item => item.supply_key === key && item.catalog_item_id)
      if (matches.length !== 1 || !matches[0].catalog_item_id) throw Error('Missing active catalog item for '+key)
      orders.push({ key, quantity, catalogItemId: matches[0].catalog_item_id })
    }
    for (let i=0;i<orders.length;i++) {
      const order=orders[i]
      if (i>0) {
        availability=await deps.loadAvailability()
        current()
        validateAvailability(availability,deps.needs)
      }
      const quantity=Math.min(order.quantity,getStageStockShortages(deps.needs,availability)[order.key])
      if (quantity===0) continue
      current()
      const receipt=await deps.purchase({clubId:deps.teamId,catalogItemId:order.catalogItemId,quantity,idempotencyKey:deps.makeIdempotencyKey()})
      const row=receipt as Record<string,unknown> | null
      const cost=Number(row?.total_cost_cash)
      if (!row || row.ok!==true || row.club_id!==catalog.club_id || row.catalog_item_id!==order.catalogItemId ||
          row.supply_key!==order.key || Number(row.quantity)!==quantity || row.total_cost_cash===null ||
          !Number.isSafeInteger(cost) || cost<0) throw Error('Purchase receipt could not be verified')
      purchased.push({key:order.key,quantity,cost})
    }
    return {purchased,error:null}
  } catch (error) {
    return {purchased,error:error instanceof Error && error.message==='stage-context-changed' ? 'changed' : 'failed'}
  }
}
