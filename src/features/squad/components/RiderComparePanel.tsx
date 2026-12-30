import React from 'react'
import CompareRidersPage from '../../../pages/dashboard/CompareRiders'

interface RiderComparePanelProps {
  leftRiderId: string | null
  clubId?: string | null
  initialRightRiderId?: string | null
  scoutingSafe?: boolean
}

export default function RiderComparePanel({leftRiderId,initialRightRiderId}: RiderComparePanelProps): JSX.Element {
  return <CompareRidersPage embedded initialRiderId={leftRiderId} initialRightRiderId={initialRightRiderId}/>
}
