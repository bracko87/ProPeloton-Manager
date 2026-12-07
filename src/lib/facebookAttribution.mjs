// Exact campaign marker; not a DNS referrer or evidence of a verified click.
export function facebookOrganicReferrer(search, referrerHost) {
 const q = new URLSearchParams(search)
 return q.get('utm_source')?.toLowerCase()==='facebook' && q.get('utm_medium')?.toLowerCase()==='social' && q.get('utm_campaign')?.toLowerCase()==='organic' ? 'utm.facebook.social.organic' : referrerHost
}
