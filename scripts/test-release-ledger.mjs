import assert from 'node:assert/strict'
import { readFile } from 'node:fs/promises'
import { transform } from 'esbuild'
const source = await readFile(new URL('../src/lib/releaseLedger.ts', import.meta.url), 'utf8')
const { code } = await transform(source, { loader: 'ts', format: 'esm' })
const { versionForUpdateCount, HISTORICAL_VERSION } = await import('data:text/javascript;base64,' + Buffer.from(code).toString('base64'))
for (const [n, expected] of [[0,'1.0.0'],[19,'1.0.19'],[20,'1.1.0'],[39,'1.1.19'],[40,'1.2.0'],[63,'1.3.3'],[64,'1.3.4'],[80,'1.4.0']]) assert.equal(versionForUpdateCount(n), expected)
for (const n of [-1,1.5,NaN,Infinity]) assert.throws(() => versionForUpdateCount(n))
assert.equal(HISTORICAL_VERSION,'1.3.3')
console.log('Release ledger checks passed')
