# mitosis-protocol

Solidity/Foundry + TypeScript monorepo for the Mitosis DeFi protocol — programmable liquidity across multiple chains. Contracts use Solidity 0.8.28 (Cancun EVM), UUPS proxies, ERC7201 namespaced storage, and OpenZeppelin v5.

## Build

Requires: Git, Node.js 20, Yarn 4, Foundry (`forge`), Solc.

```bash
# Install Foundry
curl -L https://foundry.paradigm.xyz | bash && foundryup

# Clone (with submodules)
git clone https://github.com/mitosis-org/protocol --recursive
cd protocol

# Install JS tooling
yarn install

# Install Solidity dependencies via soldeer
forge soldeer install

# Build contracts
forge build
```

## Test

```bash
forge test                # run all tests
forge test -vvv           # verbose output
forge test --gas-report   # include gas analysis
forge coverage            # coverage report (lcov)
yarn coverage             # filtered lcov + HTML (opens browser on non-CI)
```

## Lint

```bash
yarn lint                 # format + sort imports (auto-fix)
yarn lint:check           # same checks without writing (CI mode)
```

`lint:check` runs three checks:
1. `forge fmt --check` — Solidity formatting
2. `mito-tools format-json --check` — JSON formatting in `script/`, `src/`, `test/`, `addresses/`
3. `mito-tools sort-imports --check` — import ordering in all `.sol` files

## Documentation

```bash
forge doc --build --serve   # build and serve NatSpec docs locally
```

## CI Checks (must pass before PR)

`.github/workflows/test.yml` runs on push/PR to `main`:

1. `yarn lint:check` — lint pass
2. `forge build` — clean compile
3. `forge test -vvv` — all tests pass
4. `yarn coverage` — coverage report uploaded to Codecov

`.github/workflows/branch.yml` — on push to `main`, syncs a `⭐️` "refined" branch with version placeholders (`{{git_tag}}`, `{{git_commit}}`) filled in from the latest tag.

## Project Layout

```
src/
  hub/                   Hub-chain contracts (Mitosis chain)
    core/                AssetManager, HubAsset, HubAssetFactory
    consensus-layer/     ConsensusGovernanceEntrypoint, ConsensusValidatorEntrypoint
    cross-chain/         CrossChainRegistry
    governance/          MITOGovernance, MITOGovernanceVP, BranchGovernanceEntrypoint
    validator/           ValidatorStaking, ValidatorManager, ValidatorRewardDistributor,
                         EpochFeeder, ValidatorContributionFeed
    vlf/                 VLFVault, VLFVaultFactory, VLFVaultBasic, VLFVaultCapped
    reward/              MerkleRewardDistributor, Treasury
    GovMITO.sol          Governance token
    GovMITOEmission.sol  Emission schedule
    WMITO.sol            Wrapped MITO
    ReclaimQueue.sol     Asset reclaim queue
  branch/                Branch-chain contracts (external chains)
    governance/          GovernanceEntrypoint
    strategy/            VLFStrategyExecutor, VLFStrategyExecutorFactory
    MitosisVault.sol     User deposit vault
    MitosisVaultEntrypoint.sol
    MitosisVaultDepositProxy.sol
    MitosisVaultVLF.sol
  interfaces/            Interface definitions mirroring src/ structure
  lib/                   Shared utilities
    Pausable.sol         Role-based pausable
    Versioned.sol        Git tag/commit introspection (filled at release)
    ERC7201Utils.sol     Namespaced storage slot helper
    LibQueue.sol         Offset queue for unstake/reclaim
    LibCheckpoint.sol    Checkpoint helpers
    LibSecp256k1.sol     Secp256k1 signature utils
    StdError.sol         Common revert errors
    Timelock.sol         Timelock base
    proxy/               Proxy utility contracts
  message/               Cross-chain message types (Hyperlane)
    Message.sol
    hyperlane/           Hyperlane ISM + hook adapters
  external/              Vendored/external contracts (excluded from lint + docs)

script/                  Forge deployment scripts
  DeployConsensusEntrypoints.s.sol
  branch/                Branch-chain deploy scripts
  hub/                   Hub-chain deploy scripts
  integration/           (test) integration scripts
  lib/                   Shared script utilities

test/                    Forge tests
  branch/                Branch tests
  hub/                   Hub tests
  integration/           Integration tests
  lib/                   Test utilities
  mock/                  Mock contracts
  testdata/              JSON fixtures (read/write via fs_permissions)
  util/                  Test helper contracts

tools/                   Shell scripts
  coverage.sh            lcov-filtered coverage report
  deploy-consensus-entrypoints.sh
  gen-bindings-for-chain.sh
  publish.sh

audits/                  Audit reports

foundry.toml             Foundry config (profiles, fmt, soldeer, remappings)
soldeer.lock             Soldeer lockfile
package.json             Yarn scripts + JS dependencies
```

## Key Contracts

| Contract | Chain | Purpose |
| --- | --- | --- |
| `AssetManager` | Hub | Central liquidity manager — tracks deposits, VLF vaults, and HubAssets |
| `HubAsset` / `HubAssetFactory` | Hub | ERC20 representations of cross-chain assets on hub |
| `ValidatorStaking` | Hub | MITO staking for validators — stake, unstake, redelegate, cooldowns |
| `ValidatorManager` | Hub | Validator registration and active set management |
| `VLFVaultFactory` / `VLFVaultBasic` / `VLFVaultCapped` | Hub | VLF (Variable Liquidity Factor) vault system for liquidity strategy allocation |
| `MITOGovernance` | Hub | On-chain governor (Bravo counting) backed by GovMITO |
| `GovMITO` / `GovMITOEmission` | Hub | Governance token and emission schedule |
| `MerkleRewardDistributor` | Hub | Merkle-based reward distribution to stakers |
| `Treasury` | Hub | Protocol treasury with controlled withdrawals |
| `CrossChainRegistry` | Hub | Registry mapping chain IDs to branch contracts |
| `ConsensusValidatorEntrypoint` | Hub | Entry for cross-chain validator ops from consensus layer |
| `MitosisVault` | Branch | User deposit vault on external chains |
| `VLFStrategyExecutor` | Branch | Executes VLF strategies on branch chains |
| `GovernanceEntrypoint` | Branch | Receives governance instructions from hub |

## Architecture

Two-chain model: a **Hub** (Mitosis chain) and multiple **Branch** chains (e.g., Ethereum mainnet, L2s).

```
Branch Chain                           Hub Chain
──────────                             ─────────
MitosisVault (user deposits)
  │ Hyperlane message
  ▼
CrossChainRegistry ──────────────► AssetManager
                                     │
                                     ├─► HubAsset (ERC20 representation)
                                     ├─► VLFVaultFactory → VLFVault (strategy)
                                     └─► Treasury
ValidatorStaking / ValidatorManager ──► ConsensusValidatorEntrypoint
MITOGovernance ──────────────────────► GovernanceEntrypoint (branch)
```

Cross-chain messaging uses [Hyperlane](https://hyperlane.xyz) ISM + hooks (`src/message/`).

## Code Style

- **Solidity 0.8.28**, EVM version `cancun`
- **UUPS proxy** pattern for all upgradeable contracts (except extraordinary cases like beacon proxy)
- **ERC7201 namespaced storage**: each upgradeable contract has a paired `*StorageV1.sol` with a `_NAMESPACE` string slot
- Separate interface files for every contract under `src/interfaces/`
- Follow **Coinbase Solidity style guide**
- **SafeERC20** (OZ) or **SafeTransferLib** (Solady) for all token transfers — never raw `.transfer()`
- **ReentrancyGuardTransient** only when necessary
- Line length: 120 chars; tab width: 2; single quotes; bracket spacing — enforced by `forge fmt`
- Import order enforced by `mito-tools sort-imports`
- Files kept under 200–300 lines; refactor proactively

### Remappings (foundry.toml)

| Alias | Package |
| --- | --- |
| `@oz` | OpenZeppelin contracts 5.1.0 |
| `@ozu` | OpenZeppelin contracts-upgradeable 5.1.0 |
| `@solady` | Solady 0.1.12 src |
| `@solmate` | Solmate 6.8.0 src |
| `@std` | forge-std 1.9.6 src |
| `@murky` | Murky (Mitosis fork) 0.0.1 |
| `@hpl` | Hyperlane core contracts |
| `@elliptic-curve-solidity` | elliptic-curve-solidity 0.2.5 |

## Optimizer

`optimizer = true`, `optimizer_runs = 99999` — optimized for call frequency (deployed contracts called often).

## Versioning

`src/lib/Versioned.sol` contains `{{git_tag}}` and `{{git_commit}}` placeholders. The `⭐️` branch CI job substitutes real values on every push to `main` via `sed`. Do not edit `Versioned.sol` directly.

## Deployment

```bash
# Deploy consensus entrypoints
bash tools/deploy-consensus-entrypoints.sh

# Generate TypeScript bindings for a chain
bash tools/gen-bindings-for-chain.sh <chain-id>
```

Deployment scripts live in `script/` and follow the Foundry `*.s.sol` pattern. Run via `forge script`.
