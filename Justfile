anvil_key := "0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80"

list:
    @just --list --unsorted

test:
    forge test

coverage:
    forge coverage --no-match-coverage '(test|script)'

gas:
    forge test --match-contract GasTest --isolate --gas-report

slither:
    uvx --from slither-analyzer slither . --filter-paths 'lib/|test/'

# Copy contract ABIs for the web page
abi:
    forge build
    for name in Crowdfunding CreatorRegistry RewardToken; do jq '.abi' out/$name.sol/$name.json > web/abi/$name.json; done

# Deploy to a running anvil with its first default account
deploy-local: abi
    forge script script/Deploy.s.sol --rpc-url local --broadcast --private-key {{anvil_key}}

# Deploy to Sepolia and verify the sources on Etherscan. Sepolia charges far more gas for
# contract creation than the local simulation assumes, so gas limits come from the node
deploy-sepolia: abi
    forge script script/Deploy.s.sol --rpc-url sepolia --broadcast --skip-simulation --verify --private-key $DEPLOYER_PRIVATE_KEY

serve:
    python3 -m http.server -d web 8000

# Two-account scenario on Sepolia: `just demo start`, then after 3 minutes `just demo finish`
demo step:
    forge script script/Demo.s.sol --sig '{{step}}()' --rpc-url sepolia --broadcast --skip-simulation --slow
