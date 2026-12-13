# Local Master host for AW_futaHotKey — http://127.0.0.1:19747/
param(
  [string]$Root = $PSScriptRoot,
  [int]$Port = 19747,
  [string]$ConfigPath = ""
)
$ErrorActionPreference = 'Stop'
if ([string]::IsNullOrWhiteSpace($ConfigPath)) {
  $ConfigPath = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'AW_futaHotKey\config.ini'
}
$cfgDir = Split-Path -Parent $ConfigPath
if (-not (Test-Path -LiteralPath $cfgDir)) { New-Item -ItemType Directory -Force -Path $cfgDir | Out-Null }
$reloadFlag = Join-Path $cfgDir 'reload.flag'

function Write-ReloadFlag {
  try {
    [IO.File]::WriteAllText($reloadFlag, [DateTime]::UtcNow.ToString('o'), [Text.Encoding]::UTF8)
  } catch {}
}

$prefix = "http://127.0.0.1:$Port/"
try {
  $c = [Net.Sockets.TcpClient]::new()
  $c.Connect('127.0.0.1', $Port)
  $c.Close()
  exit 0
} catch {}

$listener = [System.Net.HttpListener]::new()
$listener.Prefixes.Add($prefix)
try { $listener.Start() } catch { exit 1 }

$mime = @{
  '.html'='text/html; charset=utf-8'
  '.htm'='text/html; charset=utf-8'
  '.js'='text/javascript; charset=utf-8'
  '.css'='text/css; charset=utf-8'
  '.png'='image/png'
  '.ico'='image/x-icon'
  '.ttf'='font/ttf'
  '.ini'='text/plain; charset=utf-8'
  '.json'='application/json; charset=utf-8'
  '.svg'='image/svg+xml'
}

function Get-SafePath([string]$urlPath) {
  $rel = [Uri]::UnescapeDataString(($urlPath -split '\?')[0]).TrimStart('/')
  if ([string]::IsNullOrWhiteSpace($rel)) { $rel = 'AW_futaHotKey-Master.html' }
  if ($rel -eq 'config.ini' -or $rel -eq 'config.ini/') { return $ConfigPath }
  $rel = $rel -replace '/', '\'
  if ($rel.Contains('..')) { return $null }
  $full = [IO.Path]::GetFullPath((Join-Path $Root $rel))
  $rootFull = [IO.Path]::GetFullPath($Root).TrimEnd('\') + '\'
  if (-not $full.StartsWith($rootFull, [StringComparison]::OrdinalIgnoreCase) -and $full -ne $rootFull.TrimEnd('\')) {
    return $null
  }
  return $full
}

function Send-Text([System.Net.HttpListenerResponse]$res, [int]$code, [string]$text, [string]$ctype = 'text/plain; charset=utf-8') {
  $bytes = [Text.Encoding]::UTF8.GetBytes($text)
  $res.StatusCode = $code
  $res.ContentType = $ctype
  $res.Headers.Add('Cache-Control', 'no-store')
  $res.OutputStream.Write($bytes, 0, $bytes.Length)
  $res.Close()
}

while ($listener.IsListening) {
  $ctx = $listener.GetContext()
  $req = $ctx.Request
  $res = $ctx.Response
  try {
    $path = $req.Url.AbsolutePath
    # Force AHK to reload Documents config (theme/colors) immediately
    if (($req.HttpMethod -eq 'POST' -or $req.HttpMethod -eq 'GET') -and ($path -eq '/reload' -or $path -eq '/reload/')) {
      Write-ReloadFlag
      Send-Text $res 200 'RELOAD'
      continue
    }
    if ($req.HttpMethod -eq 'PUT' -and ($path -eq '/config.ini' -or $path -eq '/config.ini/')) {
      $sr = [IO.StreamReader]::new($req.InputStream, [Text.Encoding]::UTF8)
      $body = $sr.ReadToEnd()
      $sr.Close()
      $utf8bom = New-Object System.Text.UTF8Encoding $true
      [IO.File]::WriteAllText($ConfigPath, $body, $utf8bom)
      Write-ReloadFlag
      Send-Text $res 200 'OK'
      continue
    }
    if ($req.HttpMethod -ne 'GET' -and $req.HttpMethod -ne 'HEAD') {
      $res.StatusCode = 405
      $res.Close()
      continue
    }
    $full = Get-SafePath $path
    if (-not $full -or -not (Test-Path -LiteralPath $full)) {
      Send-Text $res 404 'not found'
      continue
    }
    $ext = [IO.Path]::GetExtension($full).ToLowerInvariant()
    $res.ContentType = $(if ($mime.ContainsKey($ext)) { $mime[$ext] } else { 'application/octet-stream' })
    $res.Headers.Add('Cache-Control', 'no-store')
    if ($req.HttpMethod -eq 'HEAD') { $res.Close(); continue }
    $data = [IO.File]::ReadAllBytes($full)
    $res.ContentLength64 = $data.LongLength
    $res.OutputStream.Write($data, 0, $data.Length)
    $res.Close()
  } catch {
    try { $res.StatusCode = 500; $res.Close() } catch {}
  }
}
