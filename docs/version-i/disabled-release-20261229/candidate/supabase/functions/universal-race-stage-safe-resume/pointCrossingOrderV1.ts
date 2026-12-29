/**
 * Point scoring must use the physical group snapshot at the marker, never
 * end-of-phase membership. All groups cross in their road order; tactical
 * and skill scores only break ties among riders in the same crossing group.
 */
export interface PointCrossingGroupV1 {
  readonly groupCode: string
  readonly physicalPosition: string
  readonly groupOrder: number
  readonly gapSeconds: number
  readonly riderIds: readonly string[]
}

export type PointCrossingRacePositionV1 =
  | 'front_escape' | 'front_group' | 'main_peloton'
  | 'chasing_group' | 'dropped_group' | 'late_group'

export interface PointCrossingPositionV1 {
  readonly crossingGroupOrder: number
  readonly racePosition: PointCrossingRacePositionV1
}

export function buildPointCrossingPositionsV1(
  groups: readonly PointCrossingGroupV1[],
): ReadonlyMap<string, PointCrossingPositionV1> {
  const positions = new Map<string, PointCrossingPositionV1>()
  const ordered = groups.filter(group => group.riderIds.length > 0).slice()
    .sort((a, b) => a.gapSeconds - b.gapSeconds || a.groupOrder - b.groupOrder)
  ordered.forEach((group, crossingGroupOrder) => {
    const racePosition: PointCrossingRacePositionV1 =
      group.physicalPosition === 'ahead_of_peloton'
        ? group.groupCode === 'breakaway' ? 'front_escape' : 'front_group'
        : group.physicalPosition === 'peloton' ? 'main_peloton'
          : group.groupCode === 'chasing_group' ? 'chasing_group'
            : group.groupCode === 'time_limit_group' ? 'late_group' : 'dropped_group'
    for (const riderId of group.riderIds) {
      if (positions.has(riderId)) {
        throw new Error(`Duplicate rider in point crossing snapshot: ${riderId}`)
      }
      positions.set(riderId, { crossingGroupOrder, racePosition })
    }
  })
  return positions
}
