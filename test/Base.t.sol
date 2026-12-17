// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {CreatorRegistry} from "../src/CreatorRegistry.sol";
import {Crowdfunding} from "../src/Crowdfunding.sol";
import {RewardToken} from "../src/RewardToken.sol";

abstract contract Base is Test {
    uint256 internal constant RATE = 100;
    uint128 internal constant GOAL = 2 ether;
    uint256 internal constant DURATION = 7 days;

    address internal admin = makeAddr("admin");
    address internal creator = makeAddr("creator");
    address internal alice = makeAddr("alice");
    address internal bob = makeAddr("bob");
    address internal stranger = makeAddr("stranger");

    CreatorRegistry internal registry;
    RewardToken internal token;
    Crowdfunding internal crowdfunding;

    function setUp() public virtual {
        registry = new CreatorRegistry(admin);
        token = new RewardToken(admin);
        crowdfunding = _deployCrowdfunding();

        vm.startPrank(admin);
        token.grantRole(token.MINTER_ROLE(), address(crowdfunding));
        registry.approveCreator(creator, "Creator");
        vm.stopPrank();

        vm.deal(alice, 100 ether);
        vm.deal(bob, 100 ether);
    }

    function _deployCrowdfunding() internal virtual returns (Crowdfunding) {
        return new Crowdfunding(registry, token, RATE, admin);
    }

    function _create() internal returns (uint256 id) {
        vm.prank(creator);
        id = crowdfunding.createCampaign("Campaign", GOAL, DURATION);
    }

    function _contribute(address from, uint256 id, uint256 amount) internal {
        vm.prank(from);
        crowdfunding.contribute{value: amount}(id);
    }

    function _deadline(uint256 id) internal view returns (uint256) {
        return crowdfunding.getCampaign(id).deadline;
    }

    function _successful() internal returns (uint256 id) {
        id = _create();
        _contribute(alice, id, 1.5 ether);
        _contribute(bob, id, 0.5 ether);
        vm.warp(_deadline(id));
    }

    function _failed() internal returns (uint256 id) {
        id = _create();
        _contribute(alice, id, 1 ether);
        _contribute(bob, id, 0.5 ether);
        vm.warp(_deadline(id));
    }
}
