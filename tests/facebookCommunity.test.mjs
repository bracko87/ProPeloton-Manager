import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { facebookOrganicReferrer } from '../src/lib/facebookAttribution.mjs'
const read=p=>readFileSync(new URL('../'+p,import.meta.url),'utf8')
test('Facebook organic source and ordinary referrals',()=>{
 const campaign='?utm_source=facebook&utm_medium=social&utm_campaign=organic'
 assert.equal(facebookOrganicReferrer('',null,campaign),'utm.facebook.social.organic')
 assert.equal(facebookOrganicReferrer('?utm_source=facebook',null,'?utm_medium=social&utm_campaign=organic'),null)
 assert.equal(facebookOrganicReferrer('', 'm.facebook.com','?utm_source=facebook&utm_medium=paid&utm_campaign=organic'),'m.facebook.com')
 assert.equal(facebookOrganicReferrer(campaign,null),'utm.facebook.social.organic')
 assert.equal(facebookOrganicReferrer(campaign,'l.facebook.com'),'utm.facebook.social.organic')
 assert.equal(facebookOrganicReferrer('', 'm.facebook.com'),'m.facebook.com')
 assert.equal(facebookOrganicReferrer('?utm_source=facebook&utm_medium=paid&utm_campaign=organic',null),null)
 assert.equal(facebookOrganicReferrer('?utm_source=facebook',null),null)
})
test('official destination and integration surfaces',()=>{
 const copy=read('src/lib/facebookCommunity.ts')
 assert.ok(copy.includes('https://www.facebook.com/ProPelotonManager'))
 for(const locale of ['en','de','sr-Latn','hr','es','it','fr','ru']) assert.ok(copy.includes('"'+locale+'"'))
 assert.ok(read('src/pages/Home.tsx').includes('facebook: PPM_FACEBOOK_URL'))
 for(const p of ['src/components/home/HomeDiscord.tsx','src/components/layout/Footer.tsx','src/pages/Forum.tsx','src/pages/dashboard/Manual.tsx']) assert.ok(read(p).includes('<FacebookLink'))
 assert.ok(read('public/game-guide/index.html').includes('https://www.facebook.com/ProPelotonManager'))
 assert.ok(read('public/static-analytics.js').includes('utm.facebook.social.organic'))
 assert.ok(read('src/components/analytics/SiteAnalyticsTracker.tsx').includes('facebookOrganicReferrer(window.location.search, externalReferrerHost(), location.search)'))
})
