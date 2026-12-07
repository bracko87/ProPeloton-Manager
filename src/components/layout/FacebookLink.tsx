import React from 'react'
import { useTranslation } from 'react-i18next'
import { PPM_FACEBOOK_URL, facebookLabel } from '../../lib/facebookCommunity'
export default function FacebookLink({className='', compact=false}: {className?:string;compact?:boolean}): JSX.Element {
 const {i18n}=useTranslation()
 const label=facebookLabel(i18n.resolvedLanguage || i18n.language)
 return <a href={PPM_FACEBOOK_URL} target="_blank" rel="noopener noreferrer" aria-label={label} title={label} className={`inline-flex items-center justify-center gap-2 text-center ${className}`}><svg aria-hidden="true" className="h-4 w-4 shrink-0" viewBox="0 0 24 24" fill="currentColor"><path d="M13.5 22v-8h2.7l.4-3h-3.1V9.1c0-.9.3-1.5 1.6-1.5h1.7V4.9c-.8-.1-1.6-.2-2.5-.2-2.5 0-4.2 1.5-4.2 4.2V11H7.4v3h2.7v8h3.4z"/></svg>{compact?'Facebook':label}</a>
}
