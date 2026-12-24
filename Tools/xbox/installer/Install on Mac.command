#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
#
# Installs the unofficial Slippi for Xbox app from a Mac.
# It only talks to the Xbox you name, and to GitHub if the app is not in the "files" folder.
#
# To run it without questions, set XBOX_ADDRESS, XBOX_USER and XBOX_PASSWORD, and optionally
# MELEE_DISC (a path, or "skip") and SLIPPI_LOGIN (a path, or "skip").

APP_NAME="Unofficial.DolphinSlippiXbox"
APP_FILE="DolphinSlippiXbox.msix"
APP_URL="https://github.com/chensational/dolphin-uwp/releases/latest/download/$APP_FILE"
MELEE_MD5="0e63d4223b01d9aba596259dc155a174"

HERE="$(cd "$(dirname "$0")" && pwd)"
TEMP="$(mktemp -d)" || exit 1
trap 'rm -rf "$TEMP"' EXIT
ASK=1
[ -n "$XBOX_ADDRESS" ] && ASK=0

say() { printf '%s\n' "$*"; }
step() { printf '\n\033[1m%s\033[0m\n' "$*"; }
finish() {
  if [ "$ASK" = 1 ]; then
    printf '\nPress Return to close. '
    read -r _
  fi
  exit "$1"
}
stop() {
  printf '\n\033[31m%s\033[0m\n' "$1"
  shift
  for line in "$@"; do say "$line"; done
  finish 1
}
yes_no() { # question; Return means yes
  [ "$ASK" = 0 ] && return 0
  local answer
  read -r -p "$1 [Y/n] " answer
  case "$answer" in [nN]*) return 1 ;; esac
  return 0
}

# Reads a value out of JSON: json 'expression using d' file
json() {
  osascript -l JavaScript - "$1" "$2" 2>/dev/null <<'JS'
function run(argv) {
  ObjC.import("Foundation");
  const text = $.NSString.stringWithContentsOfFileEncodingError(argv[1], $.NSUTF8StringEncoding, null).js;
  const value = new Function("d", "return " + argv[0])(JSON.parse(text));
  return value === undefined || value === null ? "" : String(value);
}
JS
}
encode() { printf '%s' "$1" | base64 | tr -d '\n' | sed 's/+/%2B/g; s,/,%2F,g; s/=/%3D/g'; }
quote() { printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g'; }

# Sends a request to the Xbox. Prints the HTTP status; the answer goes to $TEMP/answer.
# The sign-in goes through a pipe, so it never shows up in the list of running programs.
# -k is needed because every Xbox makes its own certificate. -q and --noproxy ignore curl settings and
# proxies on this Mac, because the Xbox is on the local network.
request() { # address [curl options]
  local address="$1" token new status
  shift
  token="$(cat "$TEMP/token" 2>/dev/null)"
  : >"$TEMP/answer"
  status="$(/usr/bin/curl -q -k --noproxy '*' --connect-timeout 10 \
    -K <(printf 'user = "%s:%s"\n' "$(quote "$XBOX_USER")" "$(quote "$XBOX_PASSWORD")") \
    ${token:+-H "Cookie: CSRF-Token=$token" -H "X-CSRF-Token: $token"} \
    -D "$TEMP/headers" -o "$TEMP/answer" -w '%{http_code}' "$@" "https://$XBOX_ADDRESS$address")"
  # The Xbox gives out a token that has to come back with every change.
  new="$(tr -d '\r' <"$TEMP/headers" | sed -nE 's/^[Ss]et-[Cc]ookie: *CSRF-Token=([^;]*).*/\1/p' | tail -1)"
  [ -n "$new" ] && printf '%s' "$new" >"$TEMP/token"
  printf '%s' "$status"
}
xbox() { # method, address, [curl options]
  local method="$1" address="$2"
  shift 2
  request "$address" -s -X "$method" "$@"
}
upload() { # file, name on the Xbox, address
  request "$3" --progress-bar -H "Expect:" \
    -F "$2=@\"$(quote "$1")\";filename=\"$2\";type=application/octet-stream"
}
find_app() { # prints the full name and the launch name of the installed app
  xbox GET /api/app/packagemanager/packages >/dev/null
  json "(d.InstalledPackages || []).filter(p => p.PackageFullName.startsWith('${APP_NAME}_')).map(p => p.PackageFullName + ' ' + p.PackageRelativeId)[0]" "$TEMP/answer"
}
make_folder() { # folder type and app, parent, name
  xbox POST "/api/filesystem/apps/folder?knownfolderid=$1&path=$2&newfoldername=$3" -H 'Content-Length: 0' >/dev/null
}

clear 2>/dev/null
say "Slippi for Xbox - unofficial test build"
say "======================================="
say "This puts Slippi on an Xbox in Developer Mode. You need:"
say "  - the Xbox switched on, showing Dev Home, on the same network as this Mac"
say "  - your own copy of Melee (NTSC 1.02) as an .iso file"
say "  - a Slippi account, logged in once with the Slippi Launcher on this Mac"

step "Step 1 of 4: Connect to your Xbox"
if [ "$ASK" = 1 ]; then
  say "On the Xbox, open Dev Home and select Remote Access Settings."
  say "Turn on Xbox Device Portal and set a username and password there."
  say "Dev Home then shows an address, such as https://192.168.1.50:11443"
fi
while :; do
  if [ "$ASK" = 1 ]; then
    say
    read -r -p "Address: " XBOX_ADDRESS || finish 1
    read -r -p "Username: " XBOX_USER
    read -r -s -p "Password (nothing shows while you type): " XBOX_PASSWORD
    say
  fi
  XBOX_ADDRESS="$(printf '%s' "$XBOX_ADDRESS" | sed -E 's,^[[:space:]]*(https?://)?,,; s,[/[:space:]].*$,,')"
  case "$XBOX_ADDRESS" in *:*) ;; *) XBOX_ADDRESS="$XBOX_ADDRESS:11443" ;; esac
  rm -f "$TEMP/token"
  status="$(xbox GET /api/os/info)"
  if [ "$status" = 200 ]; then
    platform="$(json d.Platform "$TEMP/answer")"
    case "$platform" in *Xbox*) say "Connected to your $platform." && break ;; esac
    problem="That address answered, but it isn't an Xbox."
  elif [ "$status" = 401 ] || [ "$status" = 403 ]; then
    problem="The Xbox didn't accept that username and password. They are the ones set in Dev Home, not your Microsoft account."
  else
    problem="Couldn't reach an Xbox at $XBOX_ADDRESS. Check the address, and that both devices are on the same network. If macOS asks to let Terminal find devices on your local network, allow it."
  fi
  [ "$ASK" = 0 ] && stop "$problem"
  say
  say "$problem"
  say "Try again, or close this window to stop."
done

step "Step 2 of 4: Install the app"
package="$HERE/files/$APP_FILE"
if [ ! -f "$package" ]; then
  say "Downloading the app from GitHub..."
  package="$TEMP/$APP_FILE"
  /usr/bin/curl -fL --progress-bar -o "$package" "$APP_URL" ||
    stop "The download didn't work." "Check your internet connection. If it still fails, there may be no release yet."
fi
unzip -p "$package" AppxManifest.xml >"$TEMP/manifest.xml" 2>/dev/null
version="$(tr '\n' ' ' <"$TEMP/manifest.xml" | sed -nE 's/.*<Identity[^>]* Version="([0-9.]+)".*/\1/p')"
[ -n "$version" ] || stop "The app file is damaged." "Download the installer again."

app="$(find_app)"
case "$app" in
  "${APP_NAME}_${version}_"*) say "Version $version is already installed." ;;
  *)
    say "Sending version $version..."
    status="$(upload "$package" "$APP_FILE" "/api/app/packagemanager/package?package=$APP_FILE")"
    case "$status" in
      200 | 202) ;;
      *) stop "The Xbox refused the app (error $status)." "Restart the Xbox and run this again." ;;
    esac
    say "Installing..."
    for _ in $(seq 90); do
      sleep 2
      status="$(xbox GET /api/app/packagemanager/state)"
      [ "$status" = 204 ] || break
    done
    if [ "$status" != 200 ] || [ "$(json d.Success "$TEMP/answer")" != true ]; then
      reason="$(json 'd.Reason || d.CodeText' "$TEMP/answer")"
      stop "The Xbox couldn't install the app." "It said: ${reason:-nothing (error $status)}" \
        "Close Dolphin Slippi on the Xbox if it is open, then run this again."
    fi
    app="$(find_app)"
    [ -n "$app" ] || stop "The app was sent, but the Xbox doesn't list it." "Restart the Xbox and run this again."
    say "Installed."
    ;;
esac
full_name="${app%% *}"
launch_name="${app#* }"

step "Step 3 of 4: Copy your Slippi login"
login="$SLIPPI_LOGIN"
if [ -z "$login" ]; then
  slippi="$HOME/Library/Application Support/com.project-slippi.dolphin"
  for file in "$slippi/netplay/User/Slippi/user.json" "$slippi/netplay-beta/User/Slippi/user.json" \
    "$slippi/Slippi/user.json"; do
    [ -f "$file" ] && { [ -z "$login" ] || [ "$file" -nt "$login" ]; } && login="$file"
  done
fi
if [ "$login" = skip ]; then
  say "Skipped."
elif [ ! -f "$login" ]; then
  say "No Slippi login found on this Mac, so online play won't work yet."
  say "Log in with the Slippi Launcher (https://slippi.gg), then run this again."
elif yes_no "Copy the Slippi login from this Mac to your Xbox?"; then
  folder="LocalAppData&packagefullname=$full_name"
  make_folder "$folder" "%5CLocalState" User
  make_folder "$folder" "%5CLocalState%5CUser" Slippi
  status="$(upload "$login" user.json "/api/filesystem/apps/file?knownfolderid=$folder&path=%5CLocalState%5CUser%5CSlippi" 2>/dev/null)"
  if [ "$status" = 200 ]; then
    say "Copied."
  else
    say "That didn't work (error $status). Open Dolphin Slippi once on the Xbox, then run this again."
  fi
else
  say "Skipped. Online play needs it, and you can run this again at any time."
fi

step "Step 4 of 4: Copy Melee"
games="knownfolderid=DevelopmentFiles&path=%5CGames%5Cgc"
xbox GET "/api/filesystem/apps/files?$games" >/dev/null
present="$(json "(d.Items || []).map(i => i.Name).filter(n => /\\.(iso|gcm|rvz|ciso|gcz)\$/i.test(n)).join(', ')" "$TEMP/answer")"
disc="$MELEE_DISC"
if [ -z "$disc" ] && [ -n "$present" ]; then
  say "Your Xbox already has: $present"
  if [ "$ASK" = 1 ]; then
    read -r -p "Copy another disc image? [y/N] " answer
    case "$answer" in [yY]*) ;; *) disc=skip ;; esac
  else
    disc=skip
  fi
fi
if [ -z "$disc" ] && [ "$ASK" = 1 ]; then
  say "Choose your Melee .iso file in the window that opens."
  disc="$(osascript -e 'tell me to activate' \
    -e 'POSIX path of (choose file with prompt "Choose your Melee disc image (.iso)")' 2>/dev/null)"
fi
if [ -z "$disc" ] || [ "$disc" = skip ]; then
  say "Skipped."
elif [ ! -f "$disc" ]; then
  say "Can't find $disc, so nothing was copied."
else
  say "Checking the file..."
  copy=1
  if [ "$(md5 -q "$disc")" != "$MELEE_MD5" ]; then
    say "This isn't an unmodified copy of Melee NTSC 1.02. Slippi may not start with it."
    if [ "$ASK" = 1 ]; then
      read -r -p "Copy it anyway? [y/N] " answer
      case "$answer" in [yY]*) ;; *) copy=0 ;; esac
    fi
  fi
  if [ "$copy" = 1 ]; then
    say "Copying. This can take several minutes, so leave this window open."
    make_folder DevelopmentFiles "" Games
    make_folder DevelopmentFiles "%5CGames" gc
    status="$(upload "$disc" Melee.iso "/api/filesystem/apps/file?$games")"
    [ "$status" = 200 ] ||
      stop "Melee couldn't be copied (error $status)." "Check that the Xbox is still on and has 2 GB free, then run this again."
    say "Copied."
  fi
fi

step "Done"
if [ "$ASK" = 1 ] && yes_no "Open Dolphin Slippi on the Xbox now?"; then
  status="$(xbox POST "/api/taskmanager/app?appid=$(encode "$launch_name")&package=$(encode "$full_name")" -H 'Content-Length: 0')"
  [ "$status" = 200 ] || say "It didn't open. Start it from Dev Home on the Xbox."
fi
say "To play, open Dolphin Slippi in Dev Home and choose Melee."
say "Online play is untested, so only play Direct matches with a friend who knows that."
finish 0
