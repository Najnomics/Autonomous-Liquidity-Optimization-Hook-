# CONTRIBUTING

## Prerequisites
- Foundry stable
- Node.js 20+
- pnpm 9+

## Setup
```bash
./scripts/bootstrap.sh
./scripts/verify-deps.sh
```

## Development Flow
1. Create a focused branch.
2. Add tests with code changes.
3. Run local checks:
```bash
cd contracts && forge build && forge test
cd reactive && forge build && forge test
cd frontend && pnpm install && pnpm build
```
4. Open PR with summary, risk notes, and test evidence.

## Coding Standards
- Prefer deterministic logic over offchain dependencies.
- Keep hooks lightweight and avoid heavy strategy computation in hook code.
- Preserve callback auth/replay protections.

## Commit Convention
Use conventional prefixes:
- `feat:` `fix:` `test:` `docs:` `chore:` `refactor:` `ci:`
