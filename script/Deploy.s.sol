// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script} from "forge-std/Script.sol";
import {CreatorRegistry} from "../src/CreatorRegistry.sol";
import {Crowdfunding} from "../src/Crowdfunding.sol";
import {RewardToken} from "../src/RewardToken.sol";

/// Deploys the registry, the token and the crowdfunding contract, then links them.
/// The broadcaster becomes the admin. Optional env: REWARD_RATE (default 100), MODERATOR.
/// Addresses are written to web/deployments/<chain id>.json for the web page.
contract Deploy is Script {
    function run() external returns (CreatorRegistry registry, RewardToken token, Crowdfunding crowdfunding) {
        uint256 rate = vm.envOr("REWARD_RATE", uint256(100));
        uint256 startBlock = block.number;

        vm.startBroadcast();
        (, address admin,) = vm.readCallers();
        address moderator = vm.envOr("MODERATOR", admin);

        registry = new CreatorRegistry(admin);
        token = new RewardToken(admin);
        crowdfunding = new Crowdfunding(registry, token, rate, admin);

        token.grantRole(token.MINTER_ROLE(), address(crowdfunding));
        if (moderator != admin) registry.grantRole(registry.MODERATOR_ROLE(), moderator);
        vm.stopBroadcast();

        string memory json = "deployment";
        vm.serializeUint(json, "chainId", block.chainid);
        vm.serializeUint(json, "startBlock", startBlock);
        vm.serializeAddress(json, "registry", address(registry));
        vm.serializeAddress(json, "token", address(token));
        string memory out = vm.serializeAddress(json, "crowdfunding", address(crowdfunding));
        vm.writeJson(out, string.concat("web/deployments/", vm.toString(block.chainid), ".json"));
    }
}
