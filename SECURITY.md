# SECURITY

## Scope
Security coverage includes:
- Hook call restrictions and telemetry integrity assumptions
- Reactive decision flow and callback payload construction
- Destination callback authentication and replay/idempotency controls

## Threat Model
### Callback spoofing
- Risk: malicious caller triggers rebalance directly.
- Mitigation: executor requires `msg.sender == callbackProxy` and ReactVM allowlist.

### Replay attacks
- Risk: callback payload replay causes duplicate rebalances.
- Mitigation: strategy nonce monotonicity and replay-safe skip behavior.

### Reentrancy
- Risk: nested call paths around rebalance execution.
- Mitigation: `ReentrancyGuard` on strategy manager and executor.

### Forced thrashing / griefing
- Risk: high-frequency callbacks induce expensive churn.
- Mitigation: cooldown and minimum tick movement checks.

### Short-window manipulation
- Risk: single-swap move distorts signal and causes bad range updates.
- Mitigation: movement gate + deterministic regime thresholds; residual risk remains on thin pools.

## Operational Controls
- Owner-controlled pause for emergency shutdown.
- ReactVM allowlist managed by owner.
- Callback proxy updatable with owner control.

## Residual Risks
- Simplified share accounting does not include full active-LP NAV.
- Deterministic strategy may lag abrupt market transitions.
- Production deployment requires external audits and staged rollout.

## Disclosure
Report vulnerabilities privately to repository maintainers before public disclosure.
