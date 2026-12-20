import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
const source = readFileSync(new URL('../supabase/functions/stripe-webhook/index.ts', import.meta.url), 'utf8');
const start = source.indexOf('  // Winter Nations: use the immutable checkout snapshot');
const end = source.indexOf('  const systemKey', start);
assert.ok(start >= 0 && end > start, 'production validation block missing');
const validate = new Function('supabaseAdmin','stripe','session','userId','coins','packageCode','currency','amountTotal', 'return (async () => {\n' + source.slice(start,end) + '\n})()');
const campaign = 'winter-nations-2026';
const base = {id:'cs_test',client_reference_id:'u1',mode:'payment',status:'complete',payment_status:'paid',metadata:{campaign_key:campaign,regular_amount_cents:'999',authorized_amount_cents:'799'}};
const auth = {user_id:'u1',campaign_key:campaign,package_code:'pack',coins:270,regular_amount_cents:999,authorized_amount_cents:799,currency:'EUR'};
const item = {quantity:1,amount_total:799,price:{unit_amount:799},currency:'eur'};
function run({session=base,authorization=auth,amount=799,coins=270,user='u1',currency='EUR',items=[item],error=null}={}) {
 const db={from:()=>({select:()=>({eq:()=>({maybeSingle:async()=>({data:authorization,error})})})})};
 const stripe={checkout:{sessions:{listLineItems:async()=>({has_more:false,data:items})}}};
 return validate(db,stripe,session,user,coins,'pack',currency,amount);
}
test('valid promotional payment',()=>run());
test('missing authorization',()=>assert.rejects(run({authorization:null})));
test('wrong amount',()=>assert.rejects(run({amount:798})));
test('wrong player',()=>assert.rejects(run({user:'u2'})));
test('wrong coin quantity',()=>assert.rejects(run({coins:271})));
test('wrong currency',()=>assert.rejects(run({currency:'USD'})));
test('unpaid payment',()=>assert.rejects(run({session:{...base,payment_status:'unpaid'}})));
test('wrong line item',()=>assert.rejects(run({items:[{...item,quantity:2}]})));
test('missing campaign marker on authorized session',()=>assert.rejects(run({session:{...base,metadata:{}}})));
test('database unavailable',()=>assert.rejects(run({error:{message:'offline'}})));
test('regular purchase bypasses promotional validation',()=>run({session:{...base,metadata:{}},authorization:null,amount:999}));
test('previously fulfilled authorization remains valid for idempotent retry',()=>run({authorization:{...auth,fulfilled_at:'2027-01-04T00:00:00Z'}}));
