# Local-only LECO stage-report pilot. Never deploy from this script.
param([switch]$Lightweight)
$ErrorActionPreference = 'Stop'
Set-Location (Join-Path $PSScriptRoot '..')
$secure = Read-Host 'Paste the PPM legacy service_role key locally (hidden; never send it in chat)' -AsSecureString
$ptr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure)
try {
  $env:PPM_STAGE_REPORT_SERVICE_ROLE_KEY = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($ptr)
  $env:PPM_STAGE_REPORT_LOCAL_CLICK = '1'
  $env:PPM_STAGE_REPORT_LIGHTWEIGHT = $(if ($Lightweight) { '1' } else { '' })
  $env:PPM_DEV_PORT = '8000'
  $env:PPM_STAGE_REPORT_PREVIEW = ''
  $env:PPM_STAGE_REPORT_FIXTURE = ''
  $env:PPM_OFFLINE_TUTORIAL_PREVIEW = ''
  $env:PPM_BLOG_PREVIEW = ''
  $env:VITE_SATURN_TURNSTILE_SITE_KEY = '0x4AAAAAAGMF-dcu2xEPNvrp'
  npm run dev
  if ($LASTEXITCODE -ne 0) { throw 'Local development server failed.' }
} finally {
  Remove-Item Env:PPM_STAGE_REPORT_SERVICE_ROLE_KEY -ErrorAction SilentlyContinue
  Remove-Item Env:PPM_STAGE_REPORT_LOCAL_CLICK -ErrorAction SilentlyContinue
  Remove-Item Env:PPM_STAGE_REPORT_LIGHTWEIGHT -ErrorAction SilentlyContinue
  [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($ptr)
}
