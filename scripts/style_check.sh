#!/usr/bin/env bash
# Reports where the tree disagrees with CODE_STYLE.md. A report, not a gate:
# each line is a question ("is this one job?"), and the answer may be "yes".
set -euo pipefail
cd "$(dirname "$0")/.."

section() { printf '\n== %s ==\n' "$1"; }
over() { # over <lines> <path...>
  local limit=$1; shift
  find "$@" -name '*.dart' ! -name '*.g.dart' ! -path '*/src/rust/*' \
    -exec awk -v l="$limit" '/budget and one job/{n=1} END{if(NR>l)printf "%5d %s%s\n",NR,FILENAME,(n?"  (noted)":"")}' {} \; | sort -rn
}

section "widgets over 200 lines"
over 200 lib/presentation
section "cubit parts over 250 lines"
find lib/logic/cubits -name '*.dart' ! -name '*_cubit.dart' ! -name '*_state.dart' ! -name '*.g.dart' \
  -exec awk '/budget and one job/{n=1} END{if(NR>250)printf "%5d %s%s\n",NR,FILENAME,(n?"  (noted)":"")}' {} \; | sort -rn
section "cubit hubs over 400 lines"
find lib/logic/cubits -name '*_cubit.dart' -exec awk '/budget and one job/{n=1} END{if(NR>400)printf "%5d %s%s\n",NR,FILENAME,(n?"  (noted)":"")}' {} \; | sort -rn
section "repositories over 350 lines"
over 350 lib/data/repositories
section "models / helpers over 200 lines"
over 200 lib/data/classes lib/data/enums lib/logic/services

section "colour literals outside presentation/theme"
grep -rn 'Color(0x' lib --include=*.dart | grep -v 'lib/presentation/theme/' || true
section "fontSize outside app_text.dart"
grep -rn 'fontSize:' lib/presentation --include=*.dart | grep -v -e 'theme/app_text.dart' -e 'common/emoji_text.dart' || true
section "literal radii"
grep -rnE 'BorderRadius\.circular\([0-9]' lib/presentation --include=*.dart || true
section "CircularProgressIndicator (use LoadingDots)"
# A ring that shows how much is done (DownloadRing) is not a wait, and says so.
grep -rl 'CircularProgressIndicator' lib --include=*.dart | xargs -r grep -L 'not a spinner' || true
section "dart:io in widgets"
grep -rln "import 'dart:io'" lib/presentation --include=*.dart || true
section "ListView(children:) (use .builder)"
grep -rn 'ListView($' lib --include=*.dart || true
section "ThemeState as a constructor parameter"
grep -rn 'final ThemeState ' lib/presentation --include=*.dart || true
section "literal animation duration in widgets (use AppMotion)"
# Only what animates: a timer's wait or a poll is not motion, and stays a
# named constant in its file.
grep -rnE '(^|[^A-Za-z])(reverseD|d)uration: (const )?Duration\(' lib/presentation --include=*.dart | grep -v 'theme/' || true
section "bare print"
grep -rnE '^\s*print\(' lib --include=*.dart || true
