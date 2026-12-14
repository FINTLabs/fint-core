#!/usr/bin/env bash
# For every overlay in targets.txt, and for some orgs with no overlay, send a
# matrix of version-header combinations through the local Traefik and check
# which backend answers against the routing policy below. "core1" stands for
# every backend that is not the client-api, so core 1 and the old core 2 consumers.
# Usage: ./render.sh && docker compose up -d && ./test.sh
set -o pipefail
cd "$(dirname "$0")"
T=http://127.0.0.1:18080

# wait until Traefik has loaded every router from dynamic.yaml
want=$(grep -c 'rule:' dynamic.yaml)
for _ in $(seq 1 60); do
  n=$(curl -s --retry-connrefused "http://127.0.0.1:18081/api/http/routers?per_page=1000" 2>/dev/null | grep -o '"status":"enabled"' | wc -l)
  [ "$n" -ge "$want" ] && break
  sleep 1
done
[ "$n" -ge "$want" ] || { echo "only $n of $want routers enabled"; curl -s "http://127.0.0.1:18081/api/http/routers?per_page=1000"; exit 1; }

fail=0
# check <expected> <host> <path> <org> ["hdr1|hdr2"]
check() {
  local exp=$1 host=$2 path=$3 org=$4 hs=${5:-}
  local args=(-s -H "Host: $host" -H "x-org-id: $org")
  local old=$IFS; IFS='|'; set -- $hs; IFS=$old
  for h in "$@"; do args+=(-H "$h"); done
  local got; got=$(curl "${args[@]}" "$T$path" | sed -n 's/^Name: //p'); got=${got:-none}
  if [ "$got" = "$exp" ]; then printf '  ok    %-36s %-32s %-60s -> %s\n' "$path" "$org" "${hs:-<no version headers>}" "$got"
  else printf '  FAIL  %-36s %-32s %-60s -> %s (expected %s)\n' "$path" "$org" "${hs:-<no version headers>}" "$got" "$exp"; fail=1; fi
}

# Orgs whose administrasjon is on core 2. Their overlays send administrasjon to
# the client-api once enabled, and a disabled one is not checked. Every other
# org must never get administrasjon on the client-api.
ADMIN_ORGS="rogfk.no telemarkfylke.no trondelagfylke.no vestfoldfylke.no"
# Environments where core 1 serves utdanning next to the client-api, so only V4 reaches the client-api there.
UTDANNING_GATED_ENVS="api"
# Test orgs the client-api serves whole, apart from felles kodeverk. The header gate does not apply to them.
WHOLE_ORGS="novari.no"
# Orgs with no overlay that the novari-no client-api also serves whole, as <env>:<org>. They are the extra orgs of
# its adapter gateway.
EXTRA_WHOLE_ORGS="beta:fintlabs.no beta:sdworx.com"
# Orgs with no overlay that are checked in every environment. Core 1 answers every path of such an org, unless
# EXTRA_WHOLE_ORGS names it for that environment.
NO_OVERLAY_ORGS="example.no fintlabs.no sdworx.com"
# Environments where arkiv stays on core 1 for every org, the whole orgs included.
ARKIV_CORE1_ENVS="beta"

V3=("" "x-fint-model-version: V3" "x-fint-model-version-override: V3" "x-fint-model-version-override: v3|x-fint-model-version: V4")
V4=("x-fint-model-version: V4" "x-fint-model-version: v4" "x-fint-model-version-override: V4" "x-fint-model-version-override: V4|x-fint-model-version: V3")

has() { case " $2 " in *" $1 "*) return 0 ;; esac; return 1; }
# always <expected> <path>... gives the same backend whatever the headers
always() { local exp=$1 path hs; shift; for path; do for hs in "${V3[@]}" "${V4[@]}"; do check "$exp" "$host" "$path" "$id" "$hs"; done; done; }
# gated <path>... sends only a V4 request to the client-api
gated() {
  local path hs
  for path; do
    for hs in "${V3[@]}"; do check core1 "$host" "$path" "$id" "$hs"; done
    for hs in "${V4[@]}"; do check client-api "$host" "$path" "$id" "$hs"; done
  done
}

admin=(/administrasjon/personal/ /administrasjon/organisasjon/ /administrasjon/kodeverk/ /administrasjon/fullmakt/)
# policy checks the org $id that the overlay $env/$org serves on $host
policy() {
  echo "== $env/$org ($id @ $host)$([ "$enabled" = 0 ] && echo ', disabled')"
  whole=0; { has "$id" "$WHOLE_ORGS" || has "$env:$id" "$EXTRA_WHOLE_ORGS"; } && whole=1
  # where core 1 serves these utdanning packages as V3, only V4 reaches the client-api. Larling and ot have no core 1.
  gate_utdanning=0; [ $whole = 0 ] && has "$env" "$UTDANNING_GATED_ENVS" && gate_utdanning=1
  if [ $gate_utdanning = 1 ]; then
    gated /utdanning/elev/ /utdanning/kodeverk/ /utdanning/kodeverk/skolear/ /utdanning/timeplan/ /utdanning/utdanningsprogram/ /utdanning/vurdering/ /utdanning/vurdering/elevvurdering/
  else
    always client-api /utdanning/elev/ /utdanning/kodeverk/ /utdanning/timeplan/ /utdanning/utdanningsprogram/ /utdanning/vurdering/
  fi
  always client-api /utdanning/larling/ /utdanning/ot/
  # the kodeverk of ot follow ot, whatever the headers
  always client-api /utdanning/kodeverk/otenhet/ /utdanning/kodeverk/otstatus/
  # these vurdering resources never reach core 1, whatever the headers
  always client-api /utdanning/vurdering/karakterverdi/ /utdanning/vurdering/elevfravar/ /utdanning/vurdering/fravarsregistrering/
  always client-api /okonomi/faktura/ /okonomi/kodeverk/ /okonomi/regnskap/
  always client-api /felles/person/ /ressurs/datautstyr/ /personvern/samtykke/ /personvern/kodeverk/
  always core1 /felles/kodeverk/ /utdanning/elev/provider/ /administrasjon/personal/provider/ /okonomi/faktura/provider/
  if [ $whole = 1 ] || { has "$id" "$ADMIN_ORGS" && [ "$enabled" = 1 ]; }; then
    always client-api "${admin[@]}"
  elif ! has "$id" "$ADMIN_ORGS"; then
    always core1 "${admin[@]}"
  else
    echo "  skip  administrasjon, the overlay is disabled"
  fi
  if [ $whole = 1 ] && ! has "$env" "$ARKIV_CORE1_ENVS"; then always client-api /arkiv/noark/; else always core1 /arkiv/noark/; fi
  if [ $whole = 1 ]; then always client-api /profilbilde/; else always core1 /profilbilde/; fi
  # a sub-org follows its parent. A look-alike org does not.
  check client-api "$host" /utdanning/utdanningsprogram/ "sub.$id" "x-fint-model-version: V4"
  if [ $gate_utdanning = 1 ]; then want=core1; else want=client-api; fi
  check "$want" "$host" /utdanning/utdanningsprogram/ "sub.$id"
  check core1 "$host" /utdanning/utdanningsprogram/ "not$id" "x-fint-model-version: V4"
}

while read -r env org host id enabled; do policy; done < targets.txt

# The orgs with no overlay. No environment has a route that takes every other org.
while read -r env host; do
  for id in $NO_OVERLAY_ORGS; do
    if has "$env:$id" "$EXTRA_WHOLE_ORGS"; then
      org=novari-no enabled=1
      policy
    else
      echo "== $env, no overlay ($id @ $host)"
      always core1 /utdanning/elev/ /utdanning/larling/ /utdanning/vurdering/karakterverdi/ /okonomi/faktura/ /okonomi/regnskap/
      always core1 /felles/person/ /felles/kodeverk/ /ressurs/datautstyr/ /personvern/samtykke/ /arkiv/noark/ /profilbilde/
      always core1 /utdanning/elev/provider/ "${admin[@]}"
      check core1 "$host" /administrasjon/personal/ "sub.$id" "x-fint-model-version: V4"
    fi
  done
done < <(awk '{print $1, $3}' targets.txt | sort -u)

echo
if [ $fail = 0 ]; then echo "ALL OK"; else echo "FAILURES"; exit 1; fi
