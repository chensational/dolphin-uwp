# SPDX-License-Identifier: GPL-2.0-or-later
#
# Installs the unofficial Slippi for Xbox app from a Windows PC.
# Start it with "Install on Windows.bat". It works with the PowerShell that comes with Windows.
# It only talks to the Xbox you name, and to GitHub if the app is not next to this file.
#
# To run it without questions, set XBOX_ADDRESS, XBOX_USER and XBOX_PASSWORD, and optionally
# MELEE_DISC (a path, or "skip") and SLIPPI_LOGIN (a path, or "skip").

$ErrorActionPreference = 'Stop'
$AppName = 'Unofficial.DolphinSlippiXbox'
$AppFile = 'DolphinSlippiXbox.msix'
$AppUrl = "https://github.com/chensational/dolphin-uwp/releases/latest/download/$AppFile"
$MeleeMd5 = '0E63D4223B01D9ABA596259DC155A174'
$Ask = -not $env:XBOX_ADDRESS

function Step($text) { Write-Host "`n$text" -ForegroundColor Cyan }
function Stop-Install($problem, $advice) {
  Write-Host "`n$problem" -ForegroundColor Red
  if ($advice) { Write-Host $advice }
  exit 1
}
function Confirm-Choice($question, [bool]$default) {
  if (-not $Ask) { return $default }
  $hint = if ($default) { '[Y/n]' } else { '[y/N]' }
  $answer = Read-Host "$question $hint"
  if (-not $answer) { return $default }
  return $answer -match '^\s*y'
}

# Every Xbox makes its own certificate, which Windows can't check. Accept it for the Xbox only.
Add-Type -TypeDefinition @'
using System.Net;
using System.Net.Security;
using System.Security.Cryptography.X509Certificates;
public static class XboxCertificate
{
  public static string Host = "";
  static bool Check(object sender, X509Certificate certificate, X509Chain chain, SslPolicyErrors errors)
  {
    if (errors == SslPolicyErrors.None)
      return true;
    HttpWebRequest request = sender as HttpWebRequest;
    return request != null && request.RequestUri.Authority == Host;
  }
  public static RemoteCertificateValidationCallback Callback { get { return Check; } }
}
'@
[Net.ServicePointManager]::ServerCertificateValidationCallback = [XboxCertificate]::Callback
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$script:Token = ''

# Sends a request to the Xbox and returns its status (0 if there was no answer) and text.
function Send-Xbox($method, $path, $file, $name) {
  $request = [Net.HttpWebRequest]::Create("https://$script:Address$path")
  $request.Method = $method
  $request.Proxy = $null
  $request.Timeout = 30000
  $request.ServicePoint.Expect100Continue = $false
  $request.Headers['Authorization'] = "Basic $script:SignIn"
  if ($script:Token) {
    $request.Headers['Cookie'] = "CSRF-Token=$script:Token"
    $request.Headers['X-CSRF-Token'] = $script:Token
  }
  try {
    if ($file) {
      $boundary = [Guid]::NewGuid().ToString('N')
      $head = [Text.Encoding]::ASCII.GetBytes("--$boundary`r`nContent-Disposition: form-data; " +
        "name=`"$name`"; filename=`"$name`"`r`nContent-Type: application/octet-stream`r`n`r`n")
      $tail = [Text.Encoding]::ASCII.GetBytes("`r`n--$boundary--`r`n")
      $source = [IO.File]::OpenRead($file)
      try {
        $request.ContentType = "multipart/form-data; boundary=$boundary"
        $request.ContentLength = $head.Length + $source.Length + $tail.Length
        $request.AllowWriteStreamBuffering = $false
        $request.Timeout = -1
        $request.ReadWriteTimeout = 300000
        $target = $request.GetRequestStream()
        $target.Write($head, 0, $head.Length)
        $buffer = New-Object byte[] 1048576
        $sent = 0L
        $shown = -1
        while (($count = $source.Read($buffer, 0, $buffer.Length)) -gt 0) {
          $target.Write($buffer, 0, $count)
          $sent += $count
          $percent = [int][Math]::Floor(100 * $sent / $source.Length)
          if ($source.Length -gt 1MB -and $percent -ne $shown) {
            Write-Host -NoNewline ("`r  {0}% " -f $percent)
            $shown = $percent
          }
        }
        if ($shown -ge 0) { Write-Host '' }
        $target.Write($tail, 0, $tail.Length)
        $target.Close()
      } finally { $source.Close() }
    } elseif ($method -ne 'GET') { $request.ContentLength = 0 }
    $response = $request.GetResponse()
  } catch {
    $problem = $_.Exception
    while ($problem -and $problem -isnot [Net.WebException]) { $problem = $problem.InnerException }
    if (-not $problem -or -not $problem.Response) {
      return @{ Status = 0; Text = $_.Exception.Message }
    }
    $response = $problem.Response
  }
  # The Xbox gives out a token that has to come back with every change.
  if ($response.Headers['Set-Cookie'] -match 'CSRF-Token=([^;,\s]+)') { $script:Token = $Matches[1] }
  $reader = New-Object IO.StreamReader($response.GetResponseStream(), [Text.Encoding]::UTF8)
  $text = $reader.ReadToEnd()
  $status = [int]$response.StatusCode
  $response.Close()
  return @{ Status = $status; Text = $text }
}
function Read-Json($answer) {
  try { return $answer.Text | ConvertFrom-Json } catch { return $null }
}
function Find-App {
  $list = Read-Json (Send-Xbox 'GET' '/api/app/packagemanager/packages')
  if (-not $list) { return $null }
  return $list.InstalledPackages | Where-Object { $_.PackageFullName -like "${AppName}_*" } | Select-Object -First 1
}
function New-XboxFolder($folder, $parent, $name) {
  [void](Send-Xbox 'POST' "/api/filesystem/apps/folder?knownfolderid=$folder&path=$parent&newfoldername=$name")
}
function ConvertTo-Base64Url($text) {
  return [Uri]::EscapeDataString([Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($text)))
}

Write-Host 'Slippi for Xbox - unofficial test build'
Write-Host '======================================='
Write-Host 'This puts Slippi on an Xbox in Developer Mode. You need:'
Write-Host '  - the Xbox switched on, showing Dev Home, on the same network as this PC'
Write-Host '  - your own copy of Melee (NTSC 1.02) as an .iso file'
Write-Host '  - a Slippi account, logged in once with the Slippi Launcher on this PC'

Step 'Step 1 of 4: Connect to your Xbox'
if ($Ask) {
  Write-Host 'On the Xbox, open Dev Home and select Remote Access Settings.'
  Write-Host 'Turn on Xbox Device Portal and set a username and password there.'
  Write-Host 'Dev Home then shows an address, such as https://192.168.1.50:11443'
}
while ($true) {
  if ($Ask) {
    Write-Host ''
    $typed = Read-Host 'Address'
    $user = Read-Host 'Username'
    $secret = Read-Host 'Password' -AsSecureString
    $password = (New-Object Net.NetworkCredential('', $secret)).Password
  } else {
    $typed = $env:XBOX_ADDRESS
    $user = $env:XBOX_USER
    $password = $env:XBOX_PASSWORD
  }
  $script:Address = $typed.Trim() -replace '^https?://', '' -replace '[/\s].*$', ''
  if ($Address -notmatch ':') { $script:Address = "${Address}:11443" }
  $script:Token = ''
  $script:SignIn = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes("${user}:$password"))
  $problem = $null
  try {
    [XboxCertificate]::Host = ([Uri]"https://$Address").Authority
    $answer = Send-Xbox 'GET' '/api/os/info'
  } catch { $answer = @{ Status = 0; Text = '' } }
  if ($answer.Status -eq 200) {
    $platform = (Read-Json $answer).Platform
    if ($platform -match 'Xbox') { Write-Host "Connected to your $platform."; break }
    $problem = "That address answered, but it isn't an Xbox."
  } elseif ($answer.Status -in 401, 403) {
    $problem = "The Xbox didn't accept that username and password. They are the ones set in Dev Home, not your Microsoft account."
  } else {
    $problem = "Couldn't reach an Xbox at $Address. Check the address, and that both devices are on the same network."
  }
  if (-not $Ask) { Stop-Install $problem }
  Write-Host "`n$problem" -ForegroundColor Yellow
  Write-Host 'Try again, or close this window to stop.'
}

Step 'Step 2 of 4: Install the app'
$package = Join-Path $PSScriptRoot $AppFile
$downloaded = $null
if (-not (Test-Path -LiteralPath $package)) {
  Write-Host 'Downloading the app from GitHub...'
  $downloaded = Join-Path ([IO.Path]::GetTempPath()) ([Guid]::NewGuid().ToString('N') + '.msix')
  $package = $downloaded
  try { (New-Object Net.WebClient).DownloadFile($AppUrl, $package) } catch {
    Stop-Install "The download didn't work." 'Check your internet connection. If it still fails, there may be no release yet.'
  }
}
try {
  try {
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $zip = [IO.Compression.ZipFile]::OpenRead($package)
    try {
      $reader = New-Object IO.StreamReader($zip.GetEntry('AppxManifest.xml').Open())
      $version = ([xml]$reader.ReadToEnd()).Package.Identity.Version
    } finally { $zip.Dispose() }
  } catch { Stop-Install 'The app file is damaged.' 'Download the installer again.' }

  $app = Find-App
  if ($app -and $app.PackageFullName -like "${AppName}_${version}_*") {
    Write-Host "Version $version is already installed."
  } else {
    Write-Host "Sending version $version..."
    $answer = Send-Xbox 'POST' "/api/app/packagemanager/package?package=$AppFile" $package $AppFile
    if ($answer.Status -notin 200, 202) {
      Stop-Install "The Xbox refused the app (error $($answer.Status))." 'Restart the Xbox and run this again.'
    }
    Write-Host 'Installing...'
    for ($i = 0; $i -lt 90; $i++) {
      Start-Sleep -Seconds 2
      $answer = Send-Xbox 'GET' '/api/app/packagemanager/state'
      if ($answer.Status -ne 204) { break }
    }
    $result = Read-Json $answer
    if ($answer.Status -ne 200 -or -not $result.Success) {
      $reason = if ($result.Reason) { $result.Reason } else { "error $($answer.Status)" }
      Stop-Install "The Xbox couldn't install the app. It said: $reason" 'Close Dolphin Slippi on the Xbox if it is open, then run this again.'
    }
    $app = Find-App
    if (-not $app) { Stop-Install "The app was sent, but the Xbox doesn't list it." 'Restart the Xbox and run this again.' }
    Write-Host 'Installed.'
  }
} finally { if ($downloaded) { Remove-Item -LiteralPath $downloaded -ErrorAction SilentlyContinue } }

Step 'Step 3 of 4: Copy your Slippi login'
$login = $env:SLIPPI_LOGIN
if (-not $login) {
  $login = 'netplay', 'netplay-beta' |
    ForEach-Object { Join-Path $env:APPDATA "Slippi Launcher\$_\User\Slippi\user.json" } |
    Where-Object { Test-Path -LiteralPath $_ } |
    Sort-Object { (Get-Item -LiteralPath $_).LastWriteTime } -Descending | Select-Object -First 1
}
if ($login -eq 'skip') {
  Write-Host 'Skipped.'
} elseif (-not $login -or -not (Test-Path -LiteralPath $login)) {
  Write-Host "No Slippi login found on this PC, so online play won't work yet."
  Write-Host 'Log in with the Slippi Launcher (https://slippi.gg), then run this again.'
} elseif (Confirm-Choice 'Copy the Slippi login from this PC to your Xbox?' $true) {
  $folder = "LocalAppData&packagefullname=$($app.PackageFullName)"
  New-XboxFolder $folder '%5CLocalState' 'User'
  New-XboxFolder $folder '%5CLocalState%5CUser' 'Slippi'
  $answer = Send-Xbox 'POST' "/api/filesystem/apps/file?knownfolderid=$folder&path=%5CLocalState%5CUser%5CSlippi" $login 'user.json'
  if ($answer.Status -eq 200) { Write-Host 'Copied.' } else {
    Write-Host "That didn't work (error $($answer.Status)). Open Dolphin Slippi once on the Xbox, then run this again."
  }
} else { Write-Host 'Skipped. Online play needs it, and you can run this again at any time.' }

Step 'Step 4 of 4: Copy Melee'
$games = 'knownfolderid=DevelopmentFiles&path=%5CGames%5Cgc'
$list = Read-Json (Send-Xbox 'GET' "/api/filesystem/apps/files?$games")
$present = @($list.Items | Where-Object { $_.Name -match '\.(iso|gcm|rvz|ciso|gcz)$' } | ForEach-Object { $_.Name })
$disc = $env:MELEE_DISC
if (-not $disc -and $present.Count) {
  Write-Host "Your Xbox already has: $($present -join ', ')"
  if (-not (Confirm-Choice 'Copy another disc image?' $false)) { $disc = 'skip' }
}
if (-not $disc -and $Ask) {
  Write-Host 'Choose your Melee .iso file in the window that opens.'
  Add-Type -AssemblyName System.Windows.Forms
  $picker = New-Object Windows.Forms.OpenFileDialog
  $picker.Title = 'Choose your Melee disc image (.iso)'
  $picker.Filter = 'Disc images (*.iso;*.gcm)|*.iso;*.gcm|All files (*.*)|*.*'
  $owner = New-Object Windows.Forms.Form -Property @{ TopMost = $true }
  if ($picker.ShowDialog($owner) -eq 'OK') { $disc = $picker.FileName }
  $owner.Dispose()
}
if (-not $disc -or $disc -eq 'skip') {
  Write-Host 'Skipped.'
} elseif (-not (Test-Path -LiteralPath $disc)) {
  Write-Host "Can't find $disc, so nothing was copied."
} else {
  Write-Host 'Checking the file...'
  $copy = $true
  if ((Get-FileHash -LiteralPath $disc -Algorithm MD5).Hash -ne $MeleeMd5) {
    Write-Host "This isn't an unmodified copy of Melee NTSC 1.02. Slippi may not start with it."
    if ($Ask) { $copy = Confirm-Choice 'Copy it anyway?' $false }
  }
  if ($copy) {
    Write-Host 'Copying. This can take several minutes, so leave this window open.'
    New-XboxFolder 'DevelopmentFiles' '' 'Games'
    New-XboxFolder 'DevelopmentFiles' '%5CGames' 'gc'
    $answer = Send-Xbox 'POST' "/api/filesystem/apps/file?$games" $disc 'Melee.iso'
    if ($answer.Status -ne 200) {
      Stop-Install "Melee couldn't be copied (error $($answer.Status))." 'Check that the Xbox is still on and has 2 GB free, then run this again.'
    }
    Write-Host 'Copied.'
  }
}

Step 'Done'
if ($Ask -and (Confirm-Choice 'Open Dolphin Slippi on the Xbox now?' $true)) {
  $answer = Send-Xbox 'POST' ("/api/taskmanager/app?appid=$(ConvertTo-Base64Url $app.PackageRelativeId)" +
    "&package=$(ConvertTo-Base64Url $app.PackageFullName)")
  if ($answer.Status -ne 200) { Write-Host "It didn't open. Start it from Dev Home on the Xbox." }
}
Write-Host 'To play, open Dolphin Slippi in Dev Home and choose Melee.'
Write-Host 'Online play is untested, so only play Direct matches with a friend who knows that.'
exit 0
