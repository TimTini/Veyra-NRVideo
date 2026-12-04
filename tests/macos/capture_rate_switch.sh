#!/bin/bash
# Run on the Mac with the source playing and the card free.
set -eu
usage='Usage: bash capture_rate_switch.sh /path/to/Veyra.app "device name" /path/to/results [darwin|ffmpeg]'
if [[ ${1:-} == --help ]]; then echo "$usage"; exit 0; fi
if [[ $# -lt 3 || $# -gt 4 || ! -d "$1" ]]; then echo "$usage" >&2; exit 2; fi
backend=${4:-darwin}
case "$backend" in darwin|ffmpeg) ;; *) echo "$usage" >&2; exit 2 ;; esac
mkdir -p "$3"
run=$(mktemp -d "$(cd "$3" && pwd)/rate-$backend.XXXXXX")
mkdir "$run/profile"
echo "$run"
for rate in 50 60; do
    log="$run/$rate.log"
    open -n -W --env "QT_MEDIA_BACKEND=$backend" --env VEYRA_TEST_EXISTING_CAPTURE_GRANTS=1 \
        --env VEYRA_TEST_CAPTURE_SECONDS=10 --env "VEYRA_TEST_CAPTURE_RATE=$rate" \
        --stdout "$log" --stderr "$log" "$1" --args --check-capture "$2" "1920 × 1080" "$run/profile"
    # Launch Services can succeed even when the app's test exits with an error.
    grep 'Actual mode' "$log"
    grep -q 'Verified capture dialog measured FPS' "$log"
done
