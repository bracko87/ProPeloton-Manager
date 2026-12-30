import React from 'react'
import { Link } from 'react-router-dom'
import { useTranslation } from 'react-i18next'

interface RiderComparePanelProps {
  leftRiderId: string | null
  clubId?: string | null
  initialRightRiderId?: string | null
  scoutingSafe?: boolean
}

export default function RiderComparePanel({leftRiderId,initialRightRiderId}: RiderComparePanelProps): JSX.Element {
  const {t}=useTranslation('riderProfile')
  const params=new URLSearchParams()
  if(leftRiderId) params.set('left',leftRiderId)
  if(initialRightRiderId) params.set('right',initialRightRiderId)
  return <section className="rounded-xl border border-slate-200 bg-white p-5">
    <h2 className="text-lg font-semibold">{t('tabs.compare')}</h2>
    <p className="my-3 text-sm text-slate-600">{t('compare.selectUpToFour',{defaultValue:'Select up to four eligible riders.'})}</p>
    <Link className="inline-flex rounded-lg bg-slate-900 px-4 py-2 text-sm font-semibold text-white" to={'/dashboard/compare-riders?'+params.toString()}>{t('compare.title',{defaultValue:'Compare riders'})}</Link>
  </section>
}
