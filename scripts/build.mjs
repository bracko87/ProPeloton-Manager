import * as esbuild from 'esbuild'
import { access, cp, readFile, writeFile } from 'node:fs/promises'
import { rimraf } from 'rimraf'
import stylePlugin from 'esbuild-style-plugin'
import autoprefixer from 'autoprefixer'
import tailwindcss from 'tailwindcss'

const args = process.argv.slice(2)
const isProd = args[0] === '--production'
// Local configuration only; explicit shell variables retain precedence.
if (!isProd) {
  try {
    process.loadEnvFile('.env')
  } catch (error) {
    if (error.code !== 'ENOENT') throw error
  }
}
const offlineTutorialPreview = !isProd && process.env.PPM_OFFLINE_TUTORIAL_PREVIEW === '1'
const stageReportLocalClick = !isProd && process.env.PPM_STAGE_REPORT_LOCAL_CLICK === '1'
const stageReportPreview = !isProd && process.env.PPM_STAGE_REPORT_PREVIEW === '1'
const blogPreview = !isProd && process.env.PPM_BLOG_PREVIEW === '1'
const PUBLIC_PAGE_ROUTES = [
  'about',
  'how-to-play',
  'game-guide',
  'contact',
  'privacy-policy',
  'terms',
  'support',
  'demo',
]

async function publishPublicSite() {
  // These real standalone public HTML pages are linked from the homepage and
  // advertised in the sitemap. They must exist in dist in both dev and prod;
  // without this copy, clean URLs such as /how-to-play/ return an HTTP 404.
  await cp('public', 'dist', { recursive: true, force: true })
  // Serve the bundled favicon locally rather than an unavailable storage URL.
  await cp('favicon.png', 'dist/favicon.png', { force: true })

  await Promise.all(
    PUBLIC_PAGE_ROUTES.map(route => access(`dist/${route}/index.html`)),
  )
  await Promise.all([
    access('dist/static-site.css'),
    access('dist/favicon.png'),
    access('dist/robots.txt'),
    access('dist/sitemap.xml'),
  ])
}

const cacheBustedIndexPlugin = {
  name: 'cache-busted-index',
  setup(build) {
    build.onEnd(async (result) => {
      if (result.errors.length > 0 || blogPreview || stageReportPreview) return

      const indexPath = 'dist/index.html'
      const buildVersion = String(Date.now())

      try {
        const html = await readFile(indexPath, 'utf8')
        const stamped = html.replaceAll(
          '__PPM_BUILD_VERSION__',
          buildVersion,
        )
        // Keep the esbuild live-reload endpoint in local development only.
        // Crawlers should never discover /esbuild from production HTML.
        const productionHtml = isProd
          ? stamped.replace(/<script data-dev-reload>[\s\S]*?<\/script>\s*/g, '')
          : stamped
        await writeFile(indexPath, productionHtml, 'utf8')
      } catch (error) {
        console.error('Failed to stamp cache-busting build version:', error)
        throw error
      }
    })
  },
}

await rimraf('dist')

/**
 * @type {esbuild.BuildOptions}
 */
const esbuildOpts = {
  color: true,
  entryPoints: stageReportPreview ? { 'stage-report-preview': 'src/stageReportPreview.tsx' } : blogPreview ? { 'blog-preview': 'src/blogPreview.tsx' } : offlineTutorialPreview
    ? { 'offline-tutorial-preview': 'src/offlineTutorialPreview.tsx' }
    : ['src/main.tsx', 'index.html'],
  outdir: 'dist',
  entryNames: '[name]',
  write: true,
  bundle: true,
  format: 'iife',
  sourcemap: isProd ? false : 'linked',
  minify: isProd,
  treeShaking: true,
  // Compile-time guard: internal shadow-result injection never reaches public builds.
  // The game uses esbuild IIFE bundles, not Vite. Supply only these explicit
  // public build variables; never serialize process.env or any secret key.
  define: {
    __PPM_PUBLIC_PRODUCTION__: String(isProd),
    __PPM_STAGE_REPORT_LOCAL_CLICK__: String(stageReportLocalClick),
    __PPM_STAGE_REPORT_LIGHTWEIGHT__: String(stageReportLocalClick && process.env.PPM_STAGE_REPORT_LIGHTWEIGHT === '1'),
    'import.meta.env': JSON.stringify({
      VITE_SUPABASE_URL: !isProd ? process.env.VITE_SUPABASE_URL?.trim() || '' : '',
      VITE_SUPABASE_ANON_KEY: !isProd ? process.env.VITE_SUPABASE_ANON_KEY?.trim() || '' : '',
      VITE_SATURN_TEST_ACCOUNTS_ENABLED: process.env.VITE_SATURN_TEST_ACCOUNTS_ENABLED === 'true' ? 'true' : 'false',
      VITE_SATURN_PUBLIC_SIGNUP_ENABLED: process.env.VITE_SATURN_PUBLIC_SIGNUP_ENABLED === 'true' ? 'true' : 'false',
      VITE_SATURN_TURNSTILE_SITE_KEY: process.env.VITE_SATURN_TURNSTILE_SITE_KEY?.trim() || '',
      DEV: !isProd,
      PROD: isProd,
      MODE: isProd ? 'production' : 'development',
      BASE_URL: '/',
    }),
  },
  jsx: 'automatic',
  loader: {
    '.html': 'copy',
    '.png': 'file',
    // The owner-supplied RPM logo is checked into desktop/assets as Base64
    // text so it can also appear on the public desktop-download section.
    '.b64': 'text',
  },
  plugins: [
    cacheBustedIndexPlugin,
    stylePlugin({
      postcss: {
        plugins: [tailwindcss, autoprefixer],
      },
    }),
  ],
}

if (isProd) {
  await esbuild.build(esbuildOpts)
  await publishPublicSite()
} else {
  const ctx = await esbuild.context(esbuildOpts)
  await ctx.watch()
  if (stageReportPreview) await cp('stage-report-preview.html', 'dist/stage-report-preview.html', { force: true })
  else if (blogPreview) await cp('blog-preview.html', 'dist/blog-preview.html', { force: true })
  else if (offlineTutorialPreview) await cp('offline-tutorial-preview.html', 'dist/offline-tutorial-preview.html', { force: true })
  else await publishPublicSite()
  // A separate localhost port makes simultaneous worktree previews unambiguous.
  const requestedPort = process.env.PPM_DEV_PORT?.trim()
  const devPort = requestedPort ? Number(requestedPort) : undefined
  if (devPort !== undefined && (!Number.isInteger(devPort) || devPort < 1024 || devPort > 65535)) {
    await ctx.dispose()
    throw new Error('PPM_DEV_PORT must be an integer between 1024 and 65535.')
  }
  const serveOptions = (offlineTutorialPreview || blogPreview || stageReportPreview || stageReportLocalClick)
    ? { ...(devPort === undefined ? {} : { port: devPort }), host: '127.0.0.1', servedir: 'dist' }
    : (devPort === undefined ? {} : { port: devPort })
  const { hosts, port } = await ctx.serve(serveOptions)
  if (stageReportLocalClick) {
    try {
      const {startLocalStageReportWorker} = await import('./stage-report-local-worker.mjs')
      await startLocalStageReportWorker(port)
    } catch (error) {
      await ctx.dispose()
      throw error
    }
  }
  console.log(`Running on:`)
  hosts.forEach((host) => {
    console.log(`http://${host}:${port}`)
  })
}
