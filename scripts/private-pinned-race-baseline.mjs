// Private local-only reproduction of the pinned direct production worker.
import { build } from 'esbuild'
import { execFileSync } from 'node:child_process'
import { readFileSync } from 'node:fs'
import { posix } from 'node:path'
const safe = process.argv.includes('--safe-resume-core')
const worker = safe ? '10aa4634882d0c8619a65c03595b960bde1c3996' : 'f86091cd650f33c1cacb8e62eb8953bafd4f9f27'
const dependency = '92de26698126e646f6ecc4ae74455bfc831e66c2'
const allowed = new Set([worker, dependency])
const snapshot = process.env.PPM_PRIVATE_RACE_SNAPSHOT
if (!snapshot) throw new Error('Set PPM_PRIVATE_RACE_SNAPSHOT to a private local JSON file')
const entry = worker + ':src/universal-race-engine/' + (safe ? 'runRaceEngineReplayCpuOptimizedPointCrossingV1.ts' : 'runRaceEngineDirectWorkerPointCrossingV1.ts')
const loaded = new Set()
const bundle = await build({
  stdin: { contents: 'export { runRaceEngine } from "pinned-entry";', resolveDir: process.cwd(), loader: 'ts' },
  bundle: true, write: false, platform: 'node', format: 'esm',
  plugins: [{ name: 'immutable-git-source', setup(b) {
    b.onResolve({filter: /.*/}, args => {
      if (args.path === 'pinned-entry') return {path: entry, namespace: 'pinned'}
      if (args.namespace !== 'pinned') return
      const remote = /^https:\/\/raw\.githubusercontent\.com\/bracko87\/ProPeloton-Manager\/([a-f0-9]{40})\/(.+)$/.exec(args.path)
      let rev, file
      if (remote) [, rev, file] = remote
      else if (args.path.startsWith('./') || args.path.startsWith('../')) {
        const colon = args.importer.indexOf(':')
        rev = args.importer.slice(0, colon)
        file = posix.normalize(posix.join(posix.dirname(args.importer.slice(colon + 1)), args.path))
      } else throw new Error('Unexpected dependency: ' + args.path)
      if (!allowed.has(rev) || !file.startsWith('src/universal-race-engine/') || !file.endsWith('.ts')) throw new Error('Unapproved source: ' + rev + ':' + file)
      return {path: rev + ':' + file, namespace: 'pinned'}
    })
    b.onLoad({filter: /.*/, namespace: 'pinned'}, args => {
      const contents = execFileSync('git', ['show', args.path], {encoding:'utf8', maxBuffer: 32*1024*1024})
      loaded.add(args.path)
      return {contents, loader:'ts'}
    })
  }}]
})
console.log('PINNED_SOURCES', JSON.stringify([...loaded].sort()))
const input = JSON.parse(readFileSync(snapshot, 'utf8'))
if (input.stage?.terrainType !== 'mountain' || input.stage?.finishType !== 'flat_finish') throw new Error('Unexpected stage type')
const module = await import('data:text/javascript;base64,' + Buffer.from(bundle.outputFiles[0].text).toString('base64'))
let result
try { result = module.runRaceEngine(input) } catch (error) {
  console.error('PRIVATE_RACE_ERROR', error instanceof Error ? error.message : String(error))
  process.exit(1)
}
if (!result.replaySynchronization.synchronized) throw new Error('Replay not synchronized')
const finish = result.finishResolution.classification
console.log('PRIVATE_RACE_SUMMARY ' + JSON.stringify({riders:input.riders.length, leadingGroup:finish.filter(r=>r.status==='finished' && r.gapSeconds===0).length, classification:finish.map(r=>({riderId:r.riderId,rank:r.rank,gapSeconds:r.gapSeconds,status:r.status}))}))
