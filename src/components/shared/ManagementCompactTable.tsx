import React, { useEffect, useState } from 'react'
import { useTranslation } from 'react-i18next'

export type ManagementView = 'compact' | 'detailed'

export function ManagementViewToggle({ value, onChange }: { value: ManagementView; onChange: (value: ManagementView) => void }) {
  const { t } = useTranslation('common')
  return (
    <div className="inline-flex shrink-0 rounded-lg border border-slate-200 bg-white p-1 text-xs font-medium">
      {(['compact', 'detailed'] as const).map(mode => (
        <button key={mode} type="button" aria-pressed={value === mode} onClick={() => onChange(mode)}
          className={`rounded-md px-3 py-1.5 transition ${value === mode ? 'bg-yellow-400 text-slate-950' : 'text-slate-600 hover:bg-slate-100'}`}>
          {t('compactManagement.' + mode)}
        </button>
      ))}
    </div>
  )
}

export type ManagementTableRow = { id: string; cells: React.ReactNode[]; selected?: boolean }

export function ManagementCompactTable({ columns, rows, pageSize = 50 }: { columns: string[]; rows: ManagementTableRow[]; pageSize?: number }) {
  const { t } = useTranslation('common')
  const [page, setPage] = useState(1)
  const pages = Math.max(1, Math.ceil(rows.length / pageSize))
  const safePage = Math.min(page, pages)
  useEffect(() => { setPage(1) }, [rows.length])
  return (
    <div className="rounded-lg border border-slate-200 bg-white">
      <div className="overflow-x-auto">
        <table className="w-full border-collapse text-left text-xs leading-5 text-slate-700">
          <thead className="bg-slate-50 text-slate-600">
            <tr>{columns.map((column, i) => <th key={i} scope="col" className="whitespace-nowrap border-b border-slate-200 px-3 py-2 font-semibold">{column}</th>)}</tr>
          </thead>
          <tbody className="divide-y divide-slate-100">
            {rows.slice((safePage - 1) * pageSize, safePage * pageSize).map(row => (
              <tr key={row.id} className={row.selected ? 'bg-yellow-50' : 'hover:bg-slate-50'}>
                {row.cells.map((cell, i) => <td key={i} className="px-3 py-2 align-middle">{cell}</td>)}
              </tr>
            ))}
            {!rows.length && <tr><td colSpan={columns.length} className="px-3 py-4 text-slate-500">{t('compactManagement.empty')}</td></tr>}
          </tbody>
        </table>
      </div>
      {pages > 1 && <div className="flex items-center justify-between border-t border-slate-200 px-3 py-2 text-xs">
        <button type="button" disabled={safePage === 1} onClick={() => setPage(safePage - 1)} className="rounded border px-2 py-1 disabled:opacity-40">{t('compactManagement.previous')}</button>
        <span>{safePage} / {pages}</span>
        <button type="button" disabled={safePage === pages} onClick={() => setPage(safePage + 1)} className="rounded border px-2 py-1 disabled:opacity-40">{t('compactManagement.next')}</button>
      </div>}
    </div>
  )
}
