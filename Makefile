deps:
	forge install OpenZeppelin/openzeppelin-contracts --no-commit
	forge install foundry-rs/forge-std --no-commit

build:
	forge build

test:
	forge test -vv

snapshot:
	forge snapshot

deploy-sepolia:
	forge script script/DeployTEAL.s.sol:DeployTEAL --rpc-url $$SEPOLIA_RPC_URL --broadcast --verify -vvvv

deploy-local:
	forge script script/DeployTEAL.s.sol:DeployTEAL --rpc-url http://127.0.0.1:8545 --broadcast -vvvv
