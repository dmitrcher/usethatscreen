#!/bin/zsh
# Measures a running stream of UTS Native Touch under several settings.
#
#   bench.sh usb|wifi OUT SECONDS "mode fps frames [rate]" ...
#
# mode: automatic, lowLatency, standard or standardCapped; fps: 0 (as the client asks), 60, 90, 120;
# frames: frames in flight; rate: 2 (default) or 1, the frame rate the standard encoder is told to expect.
# Keeps the Mac awake: an idle Mac slows screen capture down. Changes the app's settings for that link while it runs, then restores them.
set -eu
here=${0:a:h}; link=$1 out=${2:a} seconds=$3; shift 3
domain=com.usethatscreen.host.nativetouch
app=$(ps -axo pid,comm | awk '/UTS Native Touch.app\/Contents\/MacOS/{print $1; exit}')
[[ -n $app ]] || { echo "UTS Native Touch is not running" >&2; exit 1 }
work=$(mktemp -d); page=$work/scrollpage
swiftc -O -target arm64-apple-macos26.0 $here/ScrollPage.swift -o $page

typeset -A saved
keys=(rateControl maxFps framesInFlight doubleRate)
for k in $keys; do saved[$k]=$(defaults read $domain $link.$k 2>/dev/null || true); done
restore() {
  for k in $keys; do
    if [[ -z $saved[$k] ]]; then defaults delete $domain $link.$k 2>/dev/null || true
    elif [[ $k == doubleRate ]]; then defaults write $domain $link.$k -bool $([[ $saved[$k] == 1 ]] && echo YES || echo NO)
    elif [[ $k == rateControl ]]; then defaults write $domain $link.$k $saved[$k]
    else defaults write $domain $link.$k -int $saved[$k]; fi
  done
  kill -USR1 $app 2>/dev/null || true
  rm -r $work
}
trap restore EXIT
caffeinate -di -w $$ &

for config in "$@"; do
  set -- ${=config}
  defaults write $domain $link.rateControl $1
  defaults write $domain $link.maxFps -int $2
  defaults write $domain $link.framesInFlight -int $3
  defaults write $domain $link.doubleRate -bool $([[ ${4:-2} == 1 ]] && echo NO || echo YES)
  kill -USR1 $app; sleep 2.5
  from=$(date "+%Y-%m-%d %H:%M:%S"); note=$($page $seconds); to=$(date "+%Y-%m-%d %H:%M:%S")
  echo "## $config | $note" >> $out
  # The first line still covers the switch between settings.
  /usr/bin/log show --start "$from" --end "$to" --info --style compact --predicate "subsystem == \"$domain\"" |
    grep -oE "METER.*" | sed 1d >> $out || true
done
python3 $here/summarize.py $out
