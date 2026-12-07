// Exact campaign marker; not a DNS referrer or evidence of a verified click.
export function facebookOrganicReferrer(search, referrerHost, routeSearch = '') {
  const matches = value => {
    const q = new URLSearchParams(value)
    return q.get('utm_source')?.toLowerCase() === 'facebook' &&
      q.get('utm_medium')?.toLowerCase() === 'social' &&
      q.get('utm_campaign')?.toLowerCase() === 'organic'
  }
  return matches(search) || matches(routeSearch) ? 'utm.facebook.social.organic' : referrerHost
}
