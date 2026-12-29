export function stableCampIds(ids: readonly string[]): string[] {
  return [...new Set(ids)].sort()
}
export function keepCampSelection(current: string[], valid: readonly string[]): string[] {
  const next = current.filter(id => valid.includes(id))
  return next.length === current.length ? current : next
}
export function campPreviewKey(args: Record<string, unknown>, revision: number): string {
  return JSON.stringify([args, revision])
}
export function createCampPreviewQueue() {
  let tail: Promise<unknown> = Promise.resolve()
  return function enqueue<T>(isCurrent: () => boolean, task: () => Promise<T>): Promise<T | undefined> {
    const next = tail.then(() => isCurrent() ? task() : undefined)
    tail = next.catch(() => undefined)
    return next
  }
}
export async function settleCampPreview<A,B>(a: PromiseLike<A>, b: PromiseLike<B>): Promise<[A,B]> {
  const [first, second] = await Promise.allSettled([a,b])
  if (first.status === 'rejected') throw first.reason
  if (second.status === 'rejected') throw second.reason
  return [first.value,second.value]
}
