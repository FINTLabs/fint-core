# Client-api routing

Which backend Traefik sends a client request to. Update this table in the same PR every time the rules change, here
or in fint-infra-tools.

- **client-api** is core 2 in this repo, routed by `kustomize/`
- **core 1** is the `fint-consumer-*` in the `default` namespace, routed by `api/core/` and `beta/core/` in fint-infra-tools
- **none** means no route matches, so Traefik answers 404

| Path | api | beta | alpha |
|---|---|---|---|
| `/utdanning/vurdering/karakterverdi`, `elevfravar`, `fravarsregistrering` | client-api | client-api | client-api |
| `/utdanning/larling`, `/utdanning/ot` | client-api | client-api | client-api |
| `/utdanning/kodeverk/otenhet`, `otstatus` | client-api | client-api | client-api |
| rest of `/utdanning` | client-api for V4, otherwise core 1 | client-api | client-api |
| `/felles` except `/felles/kodeverk` | client-api | client-api | client-api |
| `/felles/kodeverk` | core 1 | core 1 | client-api |
| `/okonomi`, `/ressurs`, `/personvern` | client-api | client-api | client-api |
| `/administrasjon` | client-api for rogfk, telemark, trondelag and vestfold, otherwise core 1 | client-api for rogfk, telemark, trondelag and vestfold, otherwise core 1 | client-api |
| `/arkiv`, `/profilbilde` | core 1 | core 1 | client-api |
| `/{domain}/{package}/provider` | never the client-api | never the client-api | never the client-api |

Every county runs its own client-api in api and beta, and the table shows the rules for a county. V4 means
`x-fint-model-version-override` or `x-fint-model-version` is `v4` in any case, with the override winning. Alpha only
routes novari.no to the client-api.

novari.no is a test org with its own client-api in api and beta. It takes every path for novari.no and its sub-orgs,
apart from `/felles/kodeverk` and the provider paths.

An org that no client-api takes stays on core 1 for every path.

## Differences between api and beta

The rules are the same in api and beta, apart from these.

- **Utdanning.** Core 1 serves utdanning in api, so only a V4 request goes to the client-api there. Beta has no core 1
  for utdanning, so every utdanning request of a county goes to the client-api.
- **Orgs of the novari-no client-api.** In api it takes novari.no. In beta it also takes fintlabs.no and sdworx.com,
  because the novari-no adapter gateway takes their adapters there.
- **Arkiv on the novari-no client-api.** In api it takes `/arkiv`. In beta `/arkiv` stays on core 1, because
  fintlabs.no reads arkiv from core 1 there.
