# TEAL Connexe Architecture

```text
                 ┌────────────────────────┐
                 │ Governance / Safe / DAO │
                 └───────────┬────────────┘
                             │ roles
                             ▼
┌────────────────────────────────────────────────┐
│ TEALArchitectureRegistry                       │
│ TOKEN | ESCROW | EXCHANGE | TREASURY | DAO     │
│ ART_ENGINE | RAG_GATEWAY | ROUTER              │
└───────────┬───────────────────┬────────────────┘
            │                   │
            ▼                   ▼
┌──────────────────────┐   ┌──────────────────────┐
│ TEALEscrow           │   │ TEALExchange          │
│ P2P escrow           │   │ custody P2P orders    │
│ ERC20/native assets  │   │ ERC20/native assets   │
└───────────┬──────────┘   └──────────┬───────────┘
            │                         │
            ▼                         ▼
        ┌────────────────────────────────┐
        │ TEALToken                       │
        │ fixed supply | whitelist | OG   │
        │ transfer gate | no mint sale    │
        └────────────────────────────────┘
```

## Roles

`TEALToken`

- `DEFAULT_ADMIN_ROLE`: role administration.
- `GOVERNANCE_ROLE`: pause/unpause, transfer gate, module exemptions.
- `WHITELIST_MANAGER_ROLE`: set whitelist/OG tiers.
- `PAUSER_ROLE`: emergency pause.
- `TRANSFER_AGENT_ROLE`: escrow/exchange/router modules bypass the transfer gate.

`TEALEscrow` and `TEALExchange`

- `DEFAULT_ADMIN_ROLE`: role administration.
- `PAUSER_ROLE`: emergency pause.

`TEALArchitectureRegistry`

- `DEFAULT_ADMIN_ROLE`: role administration.
- `GOVERNANCE_ROLE`: module and text config updates.

## Tiers

- `NONE`: not listed.
- `WHITELIST`: can participate when whitelist gates are enabled.
- `OG`: included in whitelist and passes OG-only gates.

## No-sale invariant

- `TEALToken` mints once in the constructor.
- No external or role-gated mint function exists.
- Escrow/exchange reject orders where `maker == treasury` and `sell/offer token == TEAL`.
- Secondary P2P trades are possible if participants are allowed by the tier rules.

## Production hardening checklist

- Deploy admin and treasury as multisigs.
- Add timelock/governor before mainnet.
- Confirm transfer-gate behavior with DEX/router integrations before listing.
- Run invariant tests for fixed supply and treasury sale blocking.
- Use a deployment runbook and independent audit.
