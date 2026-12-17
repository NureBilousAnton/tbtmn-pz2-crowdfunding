// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script} from "forge-std/Script.sol";
import {CreatorRegistry} from "../src/CreatorRegistry.sol";
import {Crowdfunding} from "../src/Crowdfunding.sol";

/// The crowdfunding scenario from two accounts on a deployed system.
/// Env: DEPLOYER_PRIVATE_KEY (admin and creator), CONTRIBUTOR_PRIVATE_KEY.
contract Demo is Script {
    CreatorRegistry internal registry;
    Crowdfunding internal crowdfunding;
    uint256 internal creatorKey;
    uint256 internal contributorKey;

    function setUp() public {
        string memory json = vm.readFile(string.concat("web/deployments/", vm.toString(block.chainid), ".json"));
        registry = CreatorRegistry(vm.parseJsonAddress(json, ".registry"));
        crowdfunding = Crowdfunding(payable(vm.parseJsonAddress(json, ".crowdfunding")));
        creatorKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        contributorKey = vm.envUint("CONTRIBUTOR_PRIVATE_KEY");
    }

    /// Approves the creator, starts three campaigns and contributes to two of them
    function start() external {
        vm.startBroadcast(creatorKey);
        registry.approveCreator(vm.addr(creatorKey), unicode"Демо-автор");
        uint256 reached = crowdfunding.createCampaign(unicode"Демо: ціль досягнута", 0.002 ether, 3 minutes);
        uint256 missed = crowdfunding.createCampaign(unicode"Демо: ціль не досягнута", 1 ether, 3 minutes);
        crowdfunding.createCampaign(unicode"Відкрита кампанія", 0.01 ether, 90 days);
        vm.stopBroadcast();

        vm.startBroadcast(contributorKey);
        crowdfunding.contribute{value: 0.002 ether}(reached);
        crowdfunding.contribute{value: 0.001 ether}(missed);
        vm.stopBroadcast();
    }

    /// After the deadline: the creator withdraws, the contributor claims the reward and refunds
    function finish() external {
        uint256 reached = crowdfunding.campaignCount() - 3;
        uint256 missed = reached + 1;

        vm.broadcast(creatorKey);
        crowdfunding.withdraw(reached);

        vm.startBroadcast(contributorKey);
        crowdfunding.claimReward(reached);
        crowdfunding.refund(missed);
        vm.stopBroadcast();
    }
}
